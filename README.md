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
- authentication: connector credentials (username/password; API key/OAuth2
  later)

> `ODBC Driver 18 for SQL Server` is the **baseline**, not the connector
> target. It is used only by `Build-BaselineConnector.ps1` to capture the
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

**Get Data > Other > FlexConnect (Custom)**.

The connector asks for **Server** and **Port** and passes them to flex-odbc as
`Server` and `Port` connection-string attributes. The current driver still
reads the actual endpoint from the machine's `ODBCINST.INI` driver key, so the
registered `TransportEndpoint` remains authoritative; a per-connection
endpoint override is a flex-odbc TODO.

| Field | Value |
| --- | --- |
| Server | Sidecar host name, e.g. `127.0.0.1` |
| Port | Sidecar TLS port, e.g. `8443` |
| Authentication | **Username and password**, or Windows |

Navigator then shows the sidecar hierarchy (for the sample sidecar:
`flex_odbc_test` > `dbo`), and the connector uses the driver's reported
catalog/schema/quote metadata.

## Baseline trace capture

The trace connector is Microsoft's SqlODBC sample, built by
`Build-BaselineConnector.ps1`; it appears in Power BI as **SqlODBC Sample (Custom)**.
It is separate from the `FlexConnect` connector, which targets flex-odbc.

1. `./scripts/Build-BaselineConnector.ps1 -Install`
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
    FlexConnect.pq         Active connector (Microsoft SqlODBC sample adapted)
    FlexConnect.proj       Power Query SDK project
    Diagnostics.pqm        Minimal no-op diagnostics module
    OdbcConstants.pqm      ODBC constants
    FlexConnect*.png       Connector icons
    FlexConnect.query.pq   Manual Power Query SDK test query
  scripts/
    Build-Connector.ps1             Build + install FlexConnect.pqx
    Build-BaselineConnector.ps1     Build SqlODBCBaseline.mez (-Install to install)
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
- Additional authentication kinds; see `docs/auth-kinds.md`.

## License

Apache License 2.0. See [LICENSE](LICENSE). Microsoft's SqlODBC sample and the
ODBC constants are covered by the notices in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

