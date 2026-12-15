# Capturing a Power BI ODBC Driver Manager trace

The baseline connector is Microsoft's SqlODBC sample, built by
`Build-BaselineConnector.ps1` with `Config_DriverName = "ODBC Driver 18 for SQL Server"`
and installed as `SqlODBCBaseline.mez`. It is separate from the `FlexConnect`
connector, which targets `flex-odbc`. The Driver Manager records every call
between Power BI's M engine and the driver, including the connection string,
`SQLGetInfo` items, metadata query arguments, prepared SQL, bound buffers, and
return codes.

That log is the specification for the flex-odbc simulator: it shows what Power
BI expects a driver to implement, in the order Power BI calls it.

## 1. Build the baseline connector

```powershell
./scripts/Build-BaselineConnector.ps1 -Install
```

This downloads the pinned SqlODBC sample, applies only the environment deltas
(the driver name and, for a local self-signed SQL Server certificate, the trust
keyword), and installs `SqlODBCBaseline.mez` to the Power BI custom connectors
folder. It appears in Power BI as **SqlODBC Sample (Custom)**.

## 2. Run a trace session

```powershell
./scripts/Trace-PowerBI.ps1
```

The script does the whole capture:

1. stops any running Power BI Desktop and its Mashup containers;
2. deletes old raw trace/log files;
3. starts ODBC Driver Manager tracing in `HKCU` (use `-Scope Machine` from an
   elevated shell when needed);
4. launches Power BI Desktop;
5. waits until Power BI exits;
6. restores the previous tracing settings and writes the cleaned log to
   `build\traces\power-bi-<timestamp>.log`.

In the launched Power BI, connect with **SqlODBC Sample (Custom)** to
`localhost,1433`, database `flex_odbc_test`, and exercise the session, then
close Power BI to finish the capture.

Useful options:

| Option | Meaning |
| --- | --- |
| `-TraceFile <path>` | Raw trace path (default `%TEMP%\flex-odbc-dm-trace-*.log`) |
| `-Scope User\|Machine` | HKCU (default) or HKLM tracing |
| `-Architecture x64\|x86` | Trace DLL (default x64) |
| `-PowerBIPath <exe>` | Explicit PBIDesktop.exe if auto-detection fails |
| `-LaunchTimeoutSeconds <n>` | Wait for Power BI to appear (default 180) |
| `-OutputDirectory <path>` | Cleaned-log folder (default `build\traces`) |

## 3. Session coverage

Use a fresh `.pbix` and keep the session focused. Each of these exercises a
different part of the driver surface:

1. **Connect** — environment and connection setup.
2. **Navigator metadata** — expand the catalog/schema/table tree; captures
   `SQLTables`, `SQLColumns`, `SQLGetTypeInfo`, and friends.
3. **Import** — load one table with a few thousand rows; prepared statements,
   binding, fetch, and `SQLGetData`.
4. **DirectQuery** — create a report in DirectQuery mode and add a visual;
   captures the folding/query path and statement reuse.
5. **Cancel** — start a long query and cancel it; captures `SQLCancel`,
   statement close, and connection reuse.
6. **Error path** — bad database or credentials; captures `SQLGetDiagRec`,
   `SQLGetDiagField`, and error handling.

Do not run unrelated ODBC work during the trace; the Driver Manager traces
every ODBC application in the selected scope. The cleaned log keeps only
Power BI blocks (`Microsoft.Mashu`, `pbidesktop`).

## 4. What to expect in the log

The Driver Manager writes `ENTER`/`EXIT` pairs. Typical functions for a Power BI
session include:

| Area | Functions |
| --- | --- |
| Environment/connection | `SQLAllocHandle`, `SQLSetEnvAttr`, `SQLDriverConnectW`, `SQLDisconnect`, `SQLFreeHandle` |
| Capability discovery | `SQLGetInfoW`, `SQLGetFunctions`, `SQLGetEnvAttr`, `SQLGetStmtAttr` |
| Metadata | `SQLTablesW`, `SQLColumnsW`, `SQLGetTypeInfoW`, `SQLStatisticsW`, `SQLPrimaryKeysW`, `SQLForeignKeysW`, `SQLSpecialColumnsW` |
| Query execution | `SQLPrepareW`, `SQLExecDirectW`, `SQLExecute`, `SQLNumResultCols`, `SQLDescribeColW`, `SQLColAttributeW` |
| Data retrieval | `SQLBindCol`, `SQLFetch`, `SQLFetchScroll`, `SQLGetData`, `SQLRowCount`, `SQLMoreResults` |
| Cleanup/cancel | `SQLFreeStmt`, `SQLCloseCursor`, `SQLCancel`, `SQLResetStmt` |
| Diagnostics | `SQLGetDiagRecW`, `SQLGetDiagFieldW` |

The trace records the attribute values behind the calls: info types passed to
`SQLGetInfoW`, SQL text passed to `SQLPrepareW`/`SQLExecDirectW`, buffer types
and sizes in `SQLBindCol`, and the return code of each call.

## 5. Security warning

> **Treat every trace as sensitive.** On this machine the Driver Manager masks
> the `SQLDriverConnectW` string as `******`, but other DM versions and other
> trace levels can record the full connection string, including `UID`/`PWD`.
> The log always contains query text and result metadata.

Before sharing a trace, redact:

- `UID=` and `PWD=` values in `SQLDriverConnectW` if they appear;
- any bearer tokens or OAuth2 properties if you later trace the FlexConnect connector;
- customer data that appears in SQL literals.

Delete the raw log when the simulator work is finished.

## 6. Feeding the simulator

Hand the cleaned log in `build\traces\` to the flex-odbc repository. The
simulator and its conformance tests live there; this repository only produces
the baseline capture.

## 7. If no trace file appears

- Confirm `Trace-PowerBI.ps1` actually launched Power BI and that the process
  appeared before you connected.
- Use `-Scope Machine` from an elevated shell if Power BI runs under another
  identity or user-scope tracing is not picked up.
- Confirm the trace directory is writable by the Power BI process.
- Check that the script reports a valid `odbctrac.dll` for the client
  architecture.
- Power BI Desktop's custom connector cache can survive reinstalls. If the
  connector does not appear as `(Custom)`, remove the `.mez`/`.pqx` from the
  custom connectors folder, restart Power BI, and copy it back.
