# Flex Power BI connector

A Power BI custom connector based on Microsoft's
[SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC),
adapted for the Flex work.

The active source is **`src/FlexSample.pq`**:

- connector and package name: `Flex` / `Flex.pqx`
- ODBC driver: `Config_DriverName = "SQL Server"` (the installed legacy driver)
- DirectQuery enabled
- SQL Server connection keywords: `Server=host,port`, `Database`,
  `Application Name`, `Connect Timeout`
- authentication: Windows and username/password
- optional advanced options: `Database`, `ApplicationName`, `ConnectionTimeout`

The previous Starburst-derived source and trace build were removed. The
historical analysis remains in `docs/what-changed-from-starburst.md`.

## Build

```powershell
./scripts/Build-Connector.ps1
```

The builder stages `FlexSample.pq` as `Flex.pq`, packages it with `MakePQX` as
an unsigned `Flex.pqx`, and **installs it automatically** to the Power BI custom
connectors folder.

| Option | Meaning |
| --- | --- |
| `-OutputName <name>` | Package base name. Default `Flex`. |
| `-Version <x.y.z>` | Manifest version. Default `1.0.0`. |
| `-Destination <path>` | Override the install folder. |

Microsoft’s documented install folder is:

```text
<Documents>\Microsoft Power BI Desktop\Custom Connectors
```

Documents is the user's **known folder**. On this machine OneDrive redirects it
to:

```text
C:\Users\xsgao\OneDrive\Documents\Microsoft Power BI Desktop\Custom Connectors
```

Power BI Desktop must allow unsigned extensions while developing:

**File > Options and settings > Options > Security > Data Extensions >
"(Not recommended) Allow any extension to load without validation or warning."**

## Using the connector

**Get Data > Other > Flex (Custom)**.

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
> `src/FlexSample.pq`.

## Trace capture

1. `./scripts/Enable-Trace.ps1`
   - archives old `SQL.LOG` / `flex-odbc*.log` files by default
   - `-DeleteOld` deletes them; `-KeepOld` skips cleanup
2. Fully close and reopen Power BI Desktop.
3. Connect with **Flex** to `localhost,1433`, database `flex_odbc_test`.
4. Close Power BI Desktop.
5. `./scripts/Disable-Trace.ps1 -TraceFile <path> -Summarize`
6. `./scripts/Analyze-Trace.ps1 -TraceFile <path>`

`Analyze-Trace.ps1` reports entry-point counts, return codes, error exits, DIAG
messages, `SQLGetInfo` items, and distinct SQL text.

## Test without Power BI

```powershell
./scripts/Test-TraceConnection.ps1 -Database flex_odbc_test
```

The script reads `MSSQL_SA_PASSWORD` from the user environment (or the
`sql_server_dev` container), uses a temporary PQTest credential, runs
`Flex.Contents("localhost,1433", [Database=...])`, and removes the credential.
It never prints the password.

## Repository layout

```text
flex-powerbi-connector/
  src/
    FlexSample.pq          Active connector (Microsoft SqlODBC sample adapted)
    FlexSample.proj        Power Query SDK project
    Diagnostics.pqm        Minimal no-op diagnostics module
    OdbcConstants.pqm      ODBC constants
    Flex*.png              Connector icons
    Flex.query.pq          Manual PQTest query
    FlexTrace.query.pq     Manual trace-session query
  scripts/
    Build-Connector.ps1    Build + install Flex.pqx
    Enable-Trace.ps1       Archive old logs and enable DM tracing
    Disable-Trace.ps1      Disable tracing and summarize
    Analyze-Trace.ps1      Detailed trace report
    Test-TraceConnection.ps1  PQTest connection smoke test
  docs/
    trace-capture.md       Capture procedure
    auth-kinds.md          Future OAuth/Aad note
    what-changed-from-starburst.md  Historical, superseded
  build/                   Build output (gitignored)
  tools/                   Local MakePQX / PQ SDK tools (gitignored)
```

## Notes

- The `.pqx` is unsigned; keep the Data Extensions setting permissive while
  developing.
- The trace/DM scripts still apply; they only depend on the connector using a
  real ODBC driver.
- The old `FlexTrace` package, if present in the custom connectors folder, is
  renamed to `.disabled`. Only `Flex.pqx` should be active.

## License

MIT. See [LICENSE](LICENSE). Microsoft's SqlODBC sample and the ODBC constants
are covered by the notices in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

