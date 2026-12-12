# What changed from the Starburst connector

> **Superseded (2026-12-12):** The connector now uses Microsoft's
> [SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC).
> This document describes the earlier Starburst-derived baseline and is kept
> for history only. See the README and `src/FlexSample.pq` for the active code.

## Sources

| Artifact | Location |
| --- | --- |
| Certified package | `...\CertifiedExtensions\StarburstPresto.pqx` (version 5.4.4) |
| Pristine source | Not vendored; extract from the certified package when a diff baseline is needed. |
| Deliverable | `src/` (`Driver = "flex-odbc"`) |
| Trace build (on demand) | `src/`, `-ODBCDriver "SQL Server"` (`Driver = "SQL Server"`) |

Both packages are derived from the same certified source. The pristine source is
not vendored; the certified package remains the provenance reference, and
neither build edits the signed `.pqx` in place.

## Renames (avoid colliding with the certified Starburst connector)

The trace build is a build-time profile flip of the same source, not a second
connector codebase. It also gets its own Kinds so both packages can be installed
side by side.

| Baseline | Deliverable | Trace build |
| --- | --- | --- |
| `section Starburst` | `section Flex` | `section FlexTrace` |
| `StarburstPresto.Contents` / Kind | `Flex.Contents` / `Flex` | `FlexTrace.Contents` / `FlexTrace` |
| `StarburstAad.Contents` / Kind | `FlexAad.Contents` / `FlexAad` | `FlexTraceAad.Contents` / `FlexTraceAad` |
| Display name | `Flex` | `Flex Trace (SQL Server)` |
| `Starburst ODBC Driver` | `flex-odbc` | `SQL Server` |

If the connector kept the Starburst names, Power BI could resolve the certified
connector instead of this package and the code under test would never run.

## Connection layer

### Flex

The deliverable keeps the Starburst behavior but maps the endpoint and
credential keys to flex-odbc:

| Baseline | `Flex` | Why |
| --- | --- | --- |
| `Driver = "Starburst ODBC Driver"` | `Driver = "flex-odbc"` | The connector's target driver. |
| `Host`, `Port` connection keys | `Server`, `Port` | flex-odbc uses `Server`; the UI parameter stays `Host` for data-source-path compatibility. |
| `Catalog` advanced option | `Database` | flex-odbc uses `Database`. |
| `AuthenticationType` plus `AccessToken` | removed; `UID`/`PWD` for Basic, `OAuth2AccessToken` for OAuth/Key | flex-odbc infers the auth family from those keys. |
| `SSL`, `UseSystemTrustStore`, `AllowHostNameCNMismatch`, `AllowSelfSignedServerCert`, `RemoveTypeNameParameters`, `ApplicationName` | removed | Starburst-driver keys; flex-odbc does not use them. |
| `Roles`, `UseProxy`, `ProxyHost`, `ProxyPort` | removed | Starburst-specific. |
| Starburst OAuth/AAD helpers | kept for now | Still Starburst-shaped; see the work items below. |
| Free-form extra connection string | pass-through with a deny-list | The connector owns `Driver`, `Server`, `Port`, `Database`, the credentials, and the token keys. |

The connection string is:

```text
Driver={flex-odbc};Server=<host>;Port=<port>;Database=<db>
```

### FlexTrace (trace build)

The trace build is generated from the same source by setting
`BuildConnectionProfile = "sqlserver"`, `BuildDisplayName`, and `BuildDriverName`
in the staged copy. It selects the SQL Server connection profile and the minimal
ODBC options.

| Baseline | Trace build | Why |
| --- | --- | --- |
| `Driver = "Starburst ODBC Driver"` | `Driver = "SQL Server"` | Point at the Microsoft driver being traced. |
| `Host`, `Port` properties | `Server = host,port` | SQL Server ODBC uses `Server`, not `Host`/`Port`. Named instances and already-embedded ports are left alone. |
| `Catalog` advanced option | `Database` advanced option | SQL Server's keyword is `Database`. |
| Defaults `AllowHostNameCNMismatch`, `AllowSelfSignedServerCert`, `RemoveTypeNameParameters`, `ApplicationName`, `SSL`, `UseSystemTrustStore` | removed | Starburst-driver-specific keywords; the SQL Server driver rejects or ignores them. `APP` is used for the application name. |
| `AuthenticationType`, `Roles`, `UseProxy`, `ProxyHost`, `ProxyPort` | removed | Starburst-specific. |
| OAuth/AAD authentication kinds and their `StartLogin`/`FinishLogin`/`Refresh`/`Logout` helpers | removed | SQL Server does not use them, and they would only add noise to the trace. They return when the production flex connector is built. |
| Free-form extra connection string | same shape, with a deny-list | `Driver`, `Server`, `Database`, `UID`, `PWD`, `DSN`, `FILEDSN`, `Trusted_Connection` cannot be overridden. |

The resulting connection string is:

```text
Driver={SQL Server};Server=<host>,<port>;Database=<db>;APP=Power BI FlexTrace 1.0.0
```

Microsoft's SQL Server ODBC driver takes the port **inside `Server`**
(`Server=host,port`). `Port` is not a separate keyword. The Senturus connector
uses psqlODBC, where `Server=...;Port=...` is valid — do not copy that form into
the SQL Server trace build.

Credentials are passed separately through `CredentialConnectionString`
(`UID`/`PWD`, or `Trusted_Connection=Yes`).

## ODBC options

| Option | Baseline | `Flex` | `FlexTrace` |
| --- | --- | --- | --- |
| `ClientConnectionPooling` | true | true | true |
| `HierarchicalNavigation` | true | true | true |
| `HideNativeQuery` | true | true | true |
| `SoftNumbers` | true | true | true |
| `TolerateConcatOverflow` | true | true | true |
| `CancelQueryExplicitly` | true | true | true |
| `CredentialConnectionString` | Starburst auth mapping | `UID`/`PWD` or `OAuth2AccessToken` | SQL Server auth mapping |
| `AstVisitor` LIMIT translation | yes | kept (pending flex backend) | removed — SQL Server does not accept `LIMIT` |
| `SQLColumns` type-name fix | yes | kept (pending) | removed — that fix is for Starburst/Trino type declarations |
| `SQLGetInfo` overrides (`SQL_SQL92_PREDICATES`, `SQL_AGGREGATE_FUNCTIONS`) | yes | kept (pending) | removed — let Power BI see the driver's real capabilities |
| `SqlCapabilities` (`FractionalSecondsScale`, `Sql92Translation`) | yes | kept (pending) | removed |
| `OnError` Starburst error codes | yes | message updated; codes pending | removed — default errors are what we want to trace |

## Navigation

`Flex` keeps the Starburst lazy navigator, which runs Trino-style SQL
against `information_schema`; it is flagged as pending a flex-odbc-specific
metadata implementation. The trace profile returns `Odbc.DataSource` directly,
so Power BI's own navigation path runs and the Driver Manager records the
standard `SQLTables`/`SQLColumns`/`SQLGetTypeInfo` calls. Those are the calls the
flex-odbc driver must support.

## Packaging

Unchanged from the Starburst project:

1. Copy `.pq`, PNG icons, `OdbcConstants.pqm`, and `resources.resx` into a
   staging directory.
2. Apply the build profile (driver, display name, trace mode).
3. Zip the contents at the root into `.mez`.
4. `MakePQX pack --mez ... --target <package>.pqx`.

The output is unsigned. Power BI Desktop must be set to allow any extension
during development; the Starburst README documents the same requirement.

## Known work items for `Flex`

- Replace the Starburst OAuth endpoint with the OIDC discovery flow in
  `../flex-odbc/docs/power-bi-connector-oauth-discovery.md`.
- Replace the Trino-style `information_schema` navigator, or use the standard
  `Odbc.DataSource` navigation.
- Revisit `SQLColumns`, `SQLGetInfo`, and the `LIMIT` AST visitor against the
  actual flex-odbc backend.
- Decide whether the AAD/Entra path is needed or should be removed.
- Keep `OAuth` and `Aad` in separate Kinds for now; the evidence and the
  revisit trigger are in [auth-kinds.md](auth-kinds.md).
