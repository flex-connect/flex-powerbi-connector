# FlexConnect Power BI connector

A Power BI custom connector based on Microsoft's
[SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC),
adapted for the Flex work.

The active source is **`src/FlexConnect.pq`**. Its production target is:

- connector and package name: `FlexConnect` / `FlexConnect.pqx`
- ODBC driver: `flex-odbc`
- DirectQuery enabled
- explicit connection keys: `ProtocolType=protobuf`,
  `TransportEndpoint=https://host:port`; **DSN input is not supported**
- authentication: connector credentials (username/password; API key/OAuth2
  later)

> The current source is still the SQL Server test build (`ODBC Driver 18`,
> `Server=host,port`, `Database`). Retargeting to flex-odbc and its connection
> keys is the remaining step before production use.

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

> This describes the current SQL Server test build. The production target is
> flex-odbc with an explicit `https://host:port` endpoint and no DSN.

**Get Data > Other > FlexConnect (Custom)**.

| Field | Value |
| --- | --- |
| Server | `host,port`, for the local container `localhost,1433` |
| Advanced options → Database | e.g. `flex_odbc_test` |
| Authentication | **Username and password** (`sa`) or Windows |

The sample takes the port inside the `Server` field (`Server=host,port`); there
is no separate Port input and no `Port` connection-string keyword.

> The current connector is fixed to the SQL Server ODBC driver so it can
> produce the baseline DM trace. To target flex-odbc later, change
> `Config_DriverName` and adjust the connection string keys in
> `src/FlexConnect.pq`.

## Baseline trace capture

The trace connector is Microsoft's SqlODBC sample, built by
`Build-BaselineConnector.ps1`; it appears in Power BI as **SqlODBC Sample (Custom)**.
It is separate from the `FlexConnect` development connector (also currently a
Driver 18 test build).

0. `./scripts/Build-BaselineConnector.ps1 -Install`
1. `./scripts/Start-Trace.ps1 -DeleteOld`
   - by default old `SQL.LOG` / `flex-odbc*.log` files are archived;
     `-DeleteOld` removes them
2. Fully close and reopen Power BI Desktop.
3. Connect with **SqlODBC Sample (Custom)** to `localhost,1433`, database
   `flex_odbc_test`, in **DirectQuery** mode.
4. Close Power BI Desktop.
5. `./scripts/Stop-Trace.ps1`
   - restores tracing and keeps only Power BI processes
   - writes `build\traces\power-bi-<timestamp>.log`

The cleaned log is ready to hand to flex-odbc.

## Repository layout

```text
flex-powerbi-connector/
  src/
    FlexConnect.pq         Active connector (Microsoft SqlODBC sample adapted)
    FlexConnect.proj       Power Query SDK project
    Diagnostics.pqm        Minimal no-op diagnostics module
    OdbcConstants.pqm      ODBC constants
    FlexConnect*.png       Connector icons
    FlexConnect.query.pq   Manual Power Query SDK test query
  scripts/
    Build-Connector.ps1             Build + install FlexConnect.pqx
    Build-BaselineConnector.ps1     Build SqlODBCBaseline.mez (-Install to install)
    Start-Trace.ps1                 Archive old logs and start DM tracing
    Stop-Trace.ps1                  Stop tracing, clean log, save to build\traces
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

## License

Apache License 2.0. See [LICENSE](LICENSE). Microsoft's SqlODBC sample and the
ODBC constants are covered by the notices in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

