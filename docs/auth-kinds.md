# Auth kinds: keep OAuth and Aad as separate connectors

**Status:** future note. The current sample-based `FlexConnect` connector supports
only `UsernamePassword` and `Windows`. This decision applies when OAuth/Aad
support is added.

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

Keep two data source Kinds until Microsoft ships multi-kind selection:

| Connector | Kind | Authentication |
| --- | --- | --- |
| FlexConnect (current sample) | `FlexConnect` | `UsernamePassword`, `Windows` |
| FlexConnect OAuth (future) | `FlexConnect` | `OAuth`, `UsernamePassword`, `Key` |
| FlexConnect Entra ID (future) | `FlexConnectAad` | `Aad`, `UsernamePassword`, `Key` |

The current sample lives in `src/FlexConnect.pq`. Adding OAuth/Aad means adding
these authentication kinds and the separate `FlexConnectAad` Kind if the host
still honors only the first kind.

## Revisit when

- Microsoft documents or announces `OAuth` + `Aad` in one connector, or
- the host reliably exposes both kinds in the credential dialog.

If that happens, move the `Aad` entry into the `FlexConnect` `Authentication`
record and remove the `FlexConnectAad` shared function/record. No
connection-layer change is needed: both end in a credential record the connector
maps to `OAuth2AccessToken`.

## Sources

- [Handling authentication for Power Query connectors](https://learn.microsoft.com/en-us/power-query/handling-authentication) (updated 2026-07-31)
- [Configuring Microsoft Entra for a custom connector](https://learn.microsoft.com/en-us/power-query/configure-microsoft-entra-for-connector)
- [Fabric community: Having both OAuth and AAD authentication in a custom connector](https://community.fabric.microsoft.com/t5/Power-Query/Having-both-OAuth-and-AAD-authentication-in-a-custom-connector/m-p/4211371) (Oct 2024)
- [Power Platform custom connector multi-auth](https://learn.microsoft.com/en-us/connectors/custom-connectors/multi-auth)
- [microsoft/vscode-powerquery-sdk issue #191](https://github.com/microsoft/vscode-powerquery-sdk/issues/191)
- Local evidence: the certified `Databricks.pqx` in the Power BI Desktop `CertifiedExtensions` folder uses `Databricks` / `DatabricksMultiCloud`.
