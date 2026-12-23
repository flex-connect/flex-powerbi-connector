# FlexConnect Power BI connector

A Power BI custom connector based on Microsoft's
[SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC),
adapted for the Flex work.

The active source is **`src/FlexConnect.pq`**:

- connector and package name: `FlexConnect` / `FlexConnect.pqx`
- ODBC driver: `flex-odbc`
- DirectQuery enabled
- transport configured on the machine's `ODBCINST.INI` driver key
  (`ProtocolType=protobuf`, `TransportEndpoint=https://host:port`, TLS
  material); the connection string carries `Driver=flex-odbc` plus the
  `Server`/`Port` attributes entered in Get Data; **DSN input is not
  supported**
- two data source kinds in one package: `FlexConnect` (username/password,
  Windows/Kerberos, access token, and Microsoft Entra ID) and
  `FlexConnectOAuth` (OAuth 2.0, access token, username/password)
- TLS always on; no anonymous kind and no client-certificate authentication

> `ODBC Driver 18 for SQL Server` is the **baseline**, not the connector
> target. It is used only by `Build-SqlODBCConnector.ps1` to capture the
> reference ODBC Driver Manager trace.

## Build

```powershell
./scripts/Build-Connector.ps1
```

The builder packages `FlexConnect.pq` with `MakePQX` as an unsigned
`FlexConnect.pqx` and **installs it automatically** to the Power BI custom
connectors folder.

| Option | Meaning |
| --- | --- |
| `-OutputName <name>` | Package base name. Default `FlexConnect`. |
| `-Version <x.y.z>` | Manifest version. Default `1.0.0`. |
| `-Destination <path>` | Override the install folder. |

Power BI Desktop probes two folders, in this order:

```text
<Documents>\Power BI Desktop\Custom Connectors           # checked first
<Documents>\Microsoft Power BI Desktop\Custom Connectors # legacy fallback
```

If the first folder exists, the second is ignored entirely. The build scripts
resolve the same way automatically. Documents is the user's **known folder**;
on this machine OneDrive redirects it to:

```text
C:\Users\xsgao\OneDrive\Documents
```

Power BI Desktop must allow unsigned extensions while developing:

**File > Options and settings > Options > Security > Data Extensions >
"(Not recommended) Allow any extension to load without validation or warning."**

## Using the connector

**Get Data > Other > FlexConnect (Custom)** or **FlexConnect (OAuth 2.0)
(Custom)**.

The connector asks for **Server**, **Port**, and **Advanced options**, and
passes them to flex-odbc as connection-string attributes. The current driver
still reads the actual endpoint from the machine's `ODBCINST.INI` driver key,
so the registered `TransportEndpoint` remains authoritative; a per-connection
endpoint override is a flex-odbc TODO.

| Field | Value |
| --- | --- |
| Server | Sidecar host name, e.g. `127.0.0.1` |
| Port | Sidecar port, e.g. `8443` |
| Advanced options | One optional field: the connection string (non-credential properties) |

> **Breaking change (0.2.0).** The Profile parameter is gone: both connectors
> use the single profile in `src/OAuthProfile.pqm`. The Advanced options record
> is optional again, so `FlexConnect.Contents(server, port)` works and
> `FlexConnect.Contents(server, port, [])` keeps working. TLS is always on, and
> the typed Advanced options of the unreleased 0.2.0 draft (`SSL`, `Catalog`,
> `CertificateFile`, ...) are gone: those properties go in the connection
> string field, and passing them in the options record is an error.

### Advanced options

The dialog exposes one field, **Connection string (non-credential
properties)**: `key=value` pairs separated by semicolons, for example
`KerberosRemoteServiceName=trino;Catalog=tpch`. Wrap a value that contains a
semicolon in braces, for example
`SSLTrustStorePath={C:\certs\a;b\truststore.p12}`.

The connector parses the field and accepts only the keys in the bundled
connection string key profile, `src/ConnectionStringKeys.pqm`. Like
`OAuthProfile.pqm`, that file is developer-configured: a generic/shipped
FlexConnect build should ship an **empty** whitelist (`Keys = {}`), which
rejects every `ExtraConnectionString` key. The bundled file carries the
test-stack profile for the local flex-odbc-trino ODBC driver:

| Group | Keys |
| --- | --- |
| TLS trust | `SSLTrustStorePath`, `SSLTrustStoreType`, `SSLUseSystemTrustStore` |
| Kerberos | `KerberosRemoteServiceName` |
| Proxy | `HttpProxy`, `SocksProxy` |
| Catalog/schema | `Catalog`, `Schema` |

Everything else is rejected with the list of valid keys. That includes the
credential keys (`UID`, `PWD`, `AccessToken`, `ApiKey*`, `OAuth2*`), the
identity selectors (`Trusted_Connection`, `Integrated Security`,
`Certificate*`), the keys that turn TLS off or weaken its verification (`SSL`,
`SSLEnabled`, `SSLVerification`, `HostnameInCertificate`), the client keystore
keys, `ExternalAuthentication`, `ExtraHeaders`, `ExtraCredential.*`,
`SSLTrustStorePassword` (a secret, not a query/path value),
`ValidateConnection` (the Trino sidecar forces it to true and ignores the
value), `SqlDialect` (the Trino driver key already pins `ansi`; a user
override could corrupt Trino SQL normalization), the other Kerberos keys
(`KerberosPrincipal`, `KerberosConfigPath`, `KerberosKeytabPath`,
`KerberosCredentialCachePath`, `KerberosUseCanonicalHostname`,
`KerberosServicePrincipalPattern`, `KerberosDelegation` — Power BI cannot pass
Kerberos credentials to the sidecar; the sidecar authenticates with its own
JVM Kerberos configuration from sidecar `--config` defaults), the Trino JDBC
session/client properties left over from the
StarburstPresto connector (`ApplicationNamePrefix`, `ClientInfo`, `ClientTags`,
`TraceToken`, `TimeZone`, `Locale`, `QueryMaxLength`, `Roles`,
`SessionProperties`, `ResourceEstimates`, `ExplicitPrepare`, `Timeout`,
`Encoding`, `DisallowLocalRedirect`, `SqlPath`, `Compression`,
`DisableCompression`, `AssumeLiteral*`,
`AssumeNullCatalogMeansCurrentCatalog`, `Source`), and the keys the connector
sets itself (`Driver`, `Server`, `Host`, `Port`, `DSN`).

With an empty whitelist, Windows/Kerberos authentication fails the connector's
`KerberosRemoteServiceName` check unless that auth kind is hidden or disabled
in the generic build; the test-stack profile includes `KerberosRemoteServiceName`
so Windows/Kerberos works there.

TLS is always on: the connector always sends `SSL=true`, and verification stays
`FULL`. Use the trust store keys for a private CA.

### Profile

OAuth 2.0 and Entra ID settings come from the single profile in
`src/OAuthProfile.pqm`, which the build stages into the package. End users
never type or select an issuer, client ID, scope, tenant, or resource. Edit
that file and rebuild to point the connector at your identity provider.

| Field | Meaning |
| --- | --- |
| `Issuer` | OIDC issuer; endpoints are discovered from `<Issuer>/.well-known/openid-configuration` |
| `DiscoveryUrl` | Discovery document URL, when it is not the issuer's well-known location |
| `ClientId` | Public client ID (required for OAuth 2.0) |
| `Scope` | Space-delimited scopes; defaults to `openid` |
| `AuthorizationEndpoint`, `TokenEndpoint` | Explicit endpoints for a provider without OIDC discovery |
| `DeviceAuthorizationEndpoint` | Reserved; the connector uses the authorization code flow with PKCE |
| `TenantId` | Entra tenant; defaults to `common` |
| `Resource` | Entra Application ID URI (required for Entra ID) |

Safe to bake into the profile: issuer URL, public client ID, scope,
authorization/token/discovery endpoints, tenant ID, resource (Application ID
URI), and the redirect URI. Never bake a client secret, token, private key,
password, or PKCE verifier: the package is readable by everyone who installs
it, and the connector is a public client. The connector's redirect URI is the
Power Query constant `https://oauth.powerbi.com/views/oauthredirect.html`
(`OAuthRedirectUri` in `src/FlexConnect.pq`); the IdP's public client must
allow it. The bundled profile targets the flex-odbc-trino test stack for
OAuth 2.0 (`https://localhost:8180/realms/trino`, public client
`flex-odbc-trino-public`, scope `openid`); the test stack's realm registers
the Power BI redirect URI on that client. Keycloak serves HTTPS with the
test stack's generated CA, so the machine must trust
`tests/flex-odbc-trino/generated/certs/ca.pem` for Power BI Desktop to reach
it.

### Authentication kinds

| Kind | Connector | Connection string | Notes |
| --- | --- | --- | --- |
| Username and password | both | `UID`, plus `PWD` when a password was entered | An empty password selects UID-only authentication. |
| Windows / Kerberos | `FlexConnect` | `Trusted_Connection=Yes` | Requires `KerberosRemoteServiceName` in the connection string field. Windows authentication alone is not sufficient for Trino Kerberos. Power BI cannot pass Kerberos credentials to the sidecar: the sidecar authenticates with its own JVM Kerberos configuration (krb5.conf, keytab, ccache, principal from the sidecar `--config` defaults). "Use the current credentials" sends `Trusted_Connection=Yes`; "User alternate credentials" with a password is rejected because Kerberos does not use a password — select Username and password for Basic authentication instead. |
| Access token (JWT) | both | `AccessToken` | Mapped from the Key credential; never `ApiKey`, which the sidecar rejects. |
| Entra ID | `FlexConnect` | `AccessToken` | Uses the built-in Microsoft Entra client; the token is passed as a bearer token. |
| OAuth 2.0 | `FlexConnectOAuth` | `AccessToken` | The connector runs the authorization code flow with PKCE as a public client and passes the token as a bearer token. |

There is no anonymous kind and no client-certificate authentication. The
connector never sends the sidecar-owned `OAuth2*` provider keys.

Navigator then shows the sidecar hierarchy (for the sample sidecar:
`flex_odbc_test` > `dbo`), and the connector uses the driver's reported
catalog/schema/quote metadata.

## Test matrix

Use the `flex-odbc-trino` test stack (`tests/flex-odbc-trino` in the sidecar
repository): `trino-anon` on 8081 (HTTP), `trino-basic` on 8443, `trino-jwt`
on 8444, `trino-cert` on 8445 (TLS with the generated test CA), and Keycloak
on 8180 (HTTPS with the generated test CA). The stack's credentials are
`user` / `password`; the trust store is `generated/certs/truststore.p12` with
the password `changeit`. The trust store password is a secret: configure the
trust store in the `ODBCINST.INI` driver key (`SSLTrustStorePath`,
`SSLTrustStorePassword`, `SSLTrustStoreType`), not in the connection string
field, which rejects `SSLTrustStorePassword`.

TLS is always on, so the HTTP endpoint on 8081 is only useful to confirm that
the connector refuses it.

| Auth | Endpoint | Connector settings | Expected |
| --- | --- | --- | --- |
| Basic | `localhost:8443` | Username and password `user` / `password`, test trust store in the `ODBCINST.INI` driver key | Connect; catalogs `flex_odbc_test`, `memory`, `system`, `tpcds`, `tpch`; a wrong password is rejected |
| UID-only | `localhost:8443` | Username and password with an empty password | Rejected by the password authenticator; the connector sends `UID` without `PWD` |
| Bearer/JWT | `localhost:8444` | Access token (JWT) = Keycloak token, test trust store in the `ODBCINST.INI` driver key | Connect; an invalid token is rejected |
| OAuth2 | `localhost:8444` + Keycloak `localhost:8180` | FlexConnect (OAuth 2.0) with the bundled profile | Connect with the acquired token |
| Entra ID | no container in the stack | FlexConnect with an Entra profile in `src/OAuthProfile.pqm` | Manual test against a Trino endpoint behind Entra ID |
| Windows/Kerberos | no container in the stack | Windows / Kerberos plus `KerberosRemoteServiceName` in the connection string field | Manual/KDC test; document prerequisites |

Power BI Desktop validation:

1. `./scripts/Build-Connector.ps1` (installs `FlexConnect.pqx`).
2. Enable unsigned extensions in Power BI Desktop.
3. Get Data > Other > FlexConnect (Custom); test Import and DirectQuery.
4. Capture `%TEMP%\SQL.LOG` and the sidecar stderr. The Windows Driver Manager
   can drop connect diagnostics; when it does, the connector appends a hint to
   the Power BI error message.

## Baseline trace capture

The trace connector is Microsoft's SqlODBC sample, built by
`Build-SqlODBCConnector.ps1`; it appears in Power BI as **SqlODBC Sample (Custom)**.
It is separate from the `FlexConnect` connector, which targets flex-odbc.

1. `./scripts/Build-SqlODBCConnector.ps1 -Install`
2. `./scripts/Trace-PowerBI.ps1`
   - stops any running Power BI Desktop
   - deletes old raw trace/log files
   - starts ODBC Driver Manager tracing
   - launches Power BI Desktop and waits for it to exit
   - restores tracing and writes `build\traces\power-bi-<timestamp>.log`
3. In the launched Power BI, connect with **SqlODBC Sample (Custom)** to
   `localhost,1433`, database `flex_odbc_test`, in **DirectQuery** mode.
4. Close Power BI Desktop; the script finishes and saves the cleaned log.

The cleaned log is ready to hand to flex-odbc.

## Repository layout

```text
flex-powerbi-connector/
  src/
    FlexConnect.pq         Active connector: the FlexConnect and
                           FlexConnectOAuth kinds (SqlODBC sample adapted)
    FlexConnect.proj       Power Query SDK project
    OAuthProfile.pqm       Developer-configured OAuth 2.0 and Entra ID profile
    Diagnostics.pqm        Minimal no-op diagnostics module
    OdbcConstants.pqm      ODBC constants
    FlexConnect*.png       Connector icons
    FlexConnect.query.pq   Manual Power Query SDK test query
  scripts/
    Build-Connector.ps1             Build + install FlexConnect.pqx
    Build-SqlODBCConnector.ps1      Build SqlODBCBaseline.mez (-Install to install)
    Trace-PowerBI.ps1               Stop Power BI, trace, launch, wait, save
  docs/
    trace-capture.md       Capture procedure
    auth-kinds.md          Future OAuth/Aad note
  build/                   Build output (gitignored)
  tools/                   Local MakePQX / PQ SDK tools (gitignored)
```

## Notes

- The `.pqx` is unsigned; keep the Data Extensions setting permissive while
  developing.
- The trace/DM scripts still apply; they only depend on the connector using a
  real ODBC driver.
- The old `Flex.pqx` package (built from the removed `FlexSample.pq`), along
  with the abandoned `FlexOdbc*` / `FlexTrace*` packages, is not produced by the
  current scripts. Remove any copies from both custom-connector folders or
  rename them to `.disabled`. Only `FlexConnect.pqx` and the optional
  `SqlODBCBaseline.mez` should be active.
- Stale build output from the removed experiments (`build\Flex*`,
  `build\FlexOdbc*`, `build\FlexTrace*`, `build\reference-databricks`) is safe
  to delete. `build\FlexConnect*` and `build\SqlODBCBaseline*` are current.

## Future work

- flex-odbc per-connection endpoint override: consume the `Server`/`Port`
  values from Get Data (or a composed `TransportEndpoint`) so the dialog
  selects the sidecar. Today the registered driver-key endpoint is
  authoritative.
- Host-driven OAuth2 (the sidecar's `FLEX_ODBC_TRINO_OAUTH2_*` provider
  metadata) is not wired up: the connector acquires its own token and passes it
  as a bearer `AccessToken`. See `docs/auth-kinds.md`.
- Client-certificate authentication is not supported. It would need a
  `CertificateFile` option and a way to keep the certificate password out of
  the data source path.
- Anonymous authentication is not offered: the connector uses
  `SQLDriverConnect` without a DSN, so there is no default credential to fall
  back to.
- `OAuthProfile.pqm` is edited by hand. A build step could generate it from a
  JSON file if the profile is managed outside the repository.

## License

Apache License 2.0. See [LICENSE](LICENSE). Microsoft's SqlODBC sample and the
ODBC constants are covered by the notices in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

