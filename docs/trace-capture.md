# Capturing a Power BI ODBC Driver Manager trace

The `Flex` connector is built from `src/FlexSample.pq` (the Microsoft SqlODBC
sample) with `Config_DriverName = "SQL Server"`. The ODBC Driver Manager records
every call between Power BI's M engine and the driver, including the connection
string, `SQLGetInfo` items, metadata query arguments, prepared SQL, bound
buffers, and return codes.

That log is the specification for the flex-odbc simulator: it shows what Power
BI expects a driver to implement, in the order Power BI calls it.

## 0. Build the trace connector

```powershell
./scripts/Build-Connector.ps1
```

This builds and installs `Flex.pqx` to the Power BI custom connectors folder
(the known Documents folder, which may be OneDrive). There is only one
connector now.

## 1. Enable tracing

```powershell
./scripts/Enable-Trace.ps1
```

By default this writes the trace settings for the current user:

```text
HKCU\Software\ODBC\ODBC.INI\ODBC
  Trace         = 1
  TraceFile     = %TEMP%\flex-odbc-dm-trace-<timestamp>.log
  TraceDll      = %WINDIR%\System32\odbctrac.dll
  TraceAutoStop = 1
```

Before writing the settings, the script cleans the target trace directory: the
current `TraceFile`, `SQL.LOG`, and `flex-odbc*.log/trc` files are moved to
`%TEMP%\flex-odbc-trace-archive-<timestamp>` by default. Use `-DeleteOld` to
delete them instead, or `-KeepOld` to skip cleanup.

Power BI Desktop is 64-bit, so the `x64` trace DLL is used. Use
`-Architecture x86` only for 32-bit clients, and `-Scope Machine` when the
application runs under a different user identity or you need tracing for all
users (requires an elevated shell).

The Driver Manager reads these values when an ODBC application starts.
**Close Power BI Desktop before enabling tracing and reopen it afterwards.**

## 2. Run a session

Use a fresh `.pbix` and keep the session focused. Each of these exercises a
different part of the driver surface:

1. **Connect** — Get Data > Other > Flex (Custom), Server `localhost,1433`,
   Database `flex_odbc_test`, SQL Server authentication. This captures
   environment and connection setup.
2. **Navigator metadata** — expand the database, `dbo`, and the table list.
   This captures `SQLTables`, `SQLColumns`, `SQLGetTypeInfo` and friends.
3. **Import** — load one table with a few thousand rows. This captures
   prepared statements, binding, fetch, and `SQLGetData`.
4. **DirectQuery** — create a report in DirectQuery mode and add a visual.
   This captures the folding/query path and statement reuse.
5. **Cancel** — start a long query and cancel it. This captures `SQLCancel`,
   statement close, and connection reuse.
6. **Error path** — point the connector at a bad database or use bad
   credentials. This captures `SQLGetDiagRec`, `SQLGetDiagField`, and error
   handling.

Do not run a trace while doing unrelated ODBC work if you want a clean log; the
Driver Manager traces every ODBC application in the selected scope.

## 3. Stop and summarize

Close Power BI Desktop first so the last connection closes and the file is
flushed, then:

```powershell
./scripts/Disable-Trace.ps1 -Summarize
```

The summary lists the most frequent ODBC entry points. Pass an explicit file if
you moved or renamed the log:

```powershell
./scripts/Disable-Trace.ps1 -TraceFile C:\temp\pbi-odbc.log -Summarize
```

## 4. Analyze the trace

```powershell
./scripts/Analyze-Trace.ps1 -TraceFile <path> -Top 40 -OutputPath .\traces\analysis.txt
```

The analyzer reports entry-point counts, return codes, error exits, DIAG
messages, `SQLGetInfo` items, and distinct SQL text from `SQLPrepareW` /
`SQLExecDirectW`. Use it to prioritize what the flex-odbc simulator must
implement.

The report is as sensitive as the trace: it can contain SQL literals and
metadata.

## 5. What to expect in the log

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

The trace also records the attribute values behind the calls: info types passed
to `SQLGetInfoW`, SQL text passed to `SQLPrepareW`/`SQLExecDirectW`, buffer
types and sizes in `SQLBindCol`, and the return code of each call.

A connection-only smoke trace looks like this (from the SQL Server driver on
this machine):

```text
pwsh.exe  ENTER SQLAllocHandle
        SQLSMALLINT                  1 <SQL_HANDLE_ENV>
        SQLHANDLE           0x0000000000000000
        SQLHANDLE *         0x00000258992CC930

pwsh.exe  EXIT  SQLAllocHandle  with return code 0 (SQL_SUCCESS)
        ...

pwsh.exe  ENTER SQLDriverConnectW
        HDBC                0x000002589407CE20
        HWND                0x0000000000000000
        WCHAR *             0x00007FFE5B5DE0A8 [      -3] "******\ 0"
        SWORD                       -3
        ...

pwsh.exe  EXIT  SQLDriverConnectW  with return code -1 (SQL_ERROR)
        ...
        DIAG [28000] [Microsoft][ODBC SQL Server Driver][SQL Server]Login failed for user 'sa'. (18456)
```

## 6. Security warning

> **Treat every trace as sensitive.** On this machine the Driver Manager masks
> the `SQLDriverConnectW` string as `******`, but other DM versions and other
> trace levels can record the full connection string, including `UID`/`PWD`.
> The log always contains query text and result metadata.

Before sharing a trace, redact:

- `UID=` and `PWD=` values in `SQLDriverConnectW` if they appear;
- any bearer tokens or OAuth2 properties if you later trace the flex connector;
- customer data that appears in SQL literals.

Delete the raw log when the simulator work is finished.

## 7. Feeding the simulator

Recommended workflow:

1. Capture one trace per scenario above into separate files.
2. Keep a short notes file per trace: which table, which report, what failed.
3. Build a fake ODBC driver DLL that implements the entry points in the union
   of the traces, logs its arguments, and returns the minimum results Power BI
   needs to proceed.
4. Diff the fake driver's observed call sequence against the real SQL Server
   trace. Any call the fake driver does not expect is a missing requirement.
5. Implement the same sequence in flex-odbc's ODBC layer and re-run with the
   driver name changed to `flex-odbc`.

## 8. If no trace file appears

- Confirm Power BI Desktop was fully closed before `Enable-Trace.ps1` and
  restarted after it.
- Use `-Scope Machine` from an elevated shell if Power BI runs under another
  identity or user-scope tracing is not picked up.
- Confirm the trace directory is writable by the Power BI process.
- Check `TraceDll` points at an existing `odbctrac.dll` for the client
  architecture.
- Power BI Desktop's custom connector cache can survive reinstalls. If the
  connector does not appear as `(Custom)`, remove the `.pqx` from the custom
  connectors folder, restart Power BI, and copy it back.
