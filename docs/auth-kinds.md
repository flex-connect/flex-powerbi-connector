# Auth kinds: keep OAuth and Aad as separate connectors

**Status:** implemented 2026-12-22. `FlexConnect` offers `UsernamePassword`,
`Windows`, `Key`, and `Aad` (Microsoft Entra ID); `FlexConnectOAuth` offers
`OAuth`, `Key`, and `UsernamePassword`. Both kinds live in
`src/FlexConnect.pq` and use the single profile in `src/OAuthProfile.pqm`.

Originally decided 2026-12-11.

## Question

Can one Power Query custom connector expose both the `OAuth` and `Aad`
authentication kinds, so flex-odbc users can choose a generic OAuth provider or
Microsoft Entra ID from one connector?

## Finding

As of 2026-12-11, Power Query / Microsoft Fabric custom connectors do not
reliably offer both:

- Microsoft's "Handling authentication" reference says an extension can support
  one or more authentication kinds, but it does not document combining `OAuth`
  with `Aad`. `Aad` is described as a specialized OAuth kind for Entra ID, not
  a second option beside `OAuth`.
- A Fabric community report (Oct 2024) says Power BI honors only the first kind
  listed in the `Authentication` record; reordering changes which one appears.
- The certified connectors we are modeling on split them: for example,
  Databricks uses the `Databricks` Kind (Aad) and the `DatabricksMultiCloud`
  Kind (OAuth).
- No public Microsoft roadmap item or announcement for merging the two kinds
  was found.
- Power Platform custom connectors have a separate multi-auth feature
  (`connectionParameterSets`), but it is not the Power Query / Fabric custom
  connector SDK path.

## Why Aad is not just "OAuth for Entra ID"

Microsoft recommends `Aad` for Entra ID because it uses the built-in Entra
client and handles Conditional Access when credentials are configured in the
Power BI service. A custom `OAuth` flow for Entra can fail on service refresh
for Conditional Access tenants. That workaround is not available to `OAuth`-kind
connectors.

## Decision

Keep separate data source Kinds until Microsoft ships multi-kind selection:

| Connector | Kind | Authentication | Profile |
| --- | --- | --- | --- |
| FlexConnect | `FlexConnect` | `UsernamePassword`, `Windows`, `Key`, `Aad` | single profile in `src/OAuthProfile.pqm` |
| FlexConnect (OAuth 2.0) | `FlexConnectOAuth` | `OAuth`, `Key`, `UsernamePassword` | single profile in `src/OAuthProfile.pqm` |

Both kinds live in `src/FlexConnect.pq` and ship in one `FlexConnect.pqx`,
the way the certified Starburst connector ships `StarburstPresto` and
`StarburstAad` in one package. `Aad` is listed first in `FlexConnect` and
`OAuth` first in `FlexConnectOAuth`, because Power BI may honor only the first
kind listed. There is no anonymous kind and no client-certificate
authentication.

## Chosen OAuth design

The connector acquires its own token. `StartLogin` discovers the authorization
and token endpoints from the profile's OpenID configuration and runs the
authorization code flow with PKCE as a public client; `FinishLogin` and
`Refresh` exchange the code and the refresh token. The resulting access token
is passed to flex-odbc as a bearer `AccessToken`, so the sidecar does not need
to advertise OAuth2 provider metadata, and the connector never sends the
sidecar-owned `OAuth2*` provider keys.

Host-driven OAuth2 (the sidecar's `FLEX_ODBC_TRINO_OAUTH2_*` provider metadata
and the host's own token acquisition) is not used.

## Profile and the data source path

End users never type or select provider settings. The developer configures the
single profile in `src/OAuthProfile.pqm` (issuer or discovery URL, public
client ID, scope, Entra tenant and resource, and optional explicit endpoints).

The credential-time functions — `StartLogin`, `Refresh`, and the Aad
`AuthorizationUri` and `Resource` — read that profile directly, so they do not
need anything from the data source path. The data source path therefore
contains only the required `Server` and `Port` parameters. The Advanced options
record is optional; keeping it out of the path also lets Power BI enable the
OAuth Sign in button when the user leaves the connection string blank.

## Revisit when

- Microsoft documents or announces `OAuth` + `Aad` in one connector, or
- the host reliably exposes both kinds in the credential dialog.

If that happens, move the `OAuth` entry into the `FlexConnect` `Authentication`
record and remove the `FlexConnectOAuth` shared function/record. No
connection-layer change is needed: both end in a credential record the connector
maps to `AccessToken`.

## Sources

- [Handling authentication for Power Query connectors](https://learn.microsoft.com/en-us/power-query/handling-authentication) (updated 2026-07-31)
- [Configuring Microsoft Entra for a custom connector](https://learn.microsoft.com/en-us/power-query/configure-microsoft-entra-for-connector)
- [Fabric community: Having both OAuth and AAD authentication in a custom connector](https://community.fabric.microsoft.com/t5/Power-Query/Having-both-OAuth-and-AAD-authentication-in-a-custom-connector/m-p/4211371) (Oct 2024)
- [Power Platform custom connector multi-auth](https://learn.microsoft.com/en-us/connectors/custom-connectors/multi-auth)
- [microsoft/vscode-powerquery-sdk issue #191](https://github.com/microsoft/vscode-powerquery-sdk/issues/191)
- Local evidence: the certified `Databricks.pqx` in the Power BI Desktop `CertifiedExtensions` folder uses `Databricks` / `DatabricksMultiCloud`.
