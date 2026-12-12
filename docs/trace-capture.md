# Capturing a Power BI ODBC Driver Manager trace

The baseline connector is Microsoft's SqlODBC sample, built by
`Build-BaselineConnector.ps1` with `Config_DriverName = "ODBC Driver 18 for SQL Server"`
and installed as `SqlODBCBaseline.mez`. It is separate from the `FlexConnect`
development connector, which is also currently a Driver 18 test build. The
Driver Manager records every call between Power BI's M engine and the driver,
including the connection string, `SQLGetInfo` items, metadata query arguments,
prepared SQL, bound buffers, and return codes.

That log is the specification for the flex-odbc simulator: it shows what Power
BI expects a driver to implement, in the order Power BI calls it.

## 0. Build the baseline connector

```powershell
./scripts/Build-BaselineConnector.ps1 -Install
```

This downloads the pinned SqlODBC sample, applies only the environment deltas
(the driver name and, for a local self-signed SQL Server certificate, the trust
keyword), and installs `SqlODBCBaseline.mez` to the Power BI custom connectors
folder. It appears in Power BI as **SqlODBC Sample (Custom)**.

## 1. Start tracing

```powershell
./scripts/Start-Trace.ps1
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
**Close Power BI Desktop before starting tracing and reopen it afterwards.**

## 2. Run a session

Use a fresh `.pbix` and keep the session focused. Each of these exercises a
different part of the driver surface:

1. **Connect** — Get Data > Other > SqlODBC Sample (Custom), Server
   `localhost,1433`, SQL Server authentication. This captures environment and
   connection setup.
2. **Navigator metadata** — expand `flex_odbc_test`, `dbo`, and the table list.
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

## 3. Stop and clean

Close Power BI Desktop first so the last connection closes and the file is
flushed, then:

```powershell
./scripts/Stop-Trace.ps1
```

The script restores the previous tracing settings, keeps only the trace blocks
produced by Power BI (`Microsoft.Mashu` and `pbidesktop`), and writes the
cleaned log to `build\traces\power-bi-<timestamp>.log`. The raw trace remains
in `%TEMP%`.

Pass an explicit file if you moved or renamed the log:

```powershell
./scripts/Stop-Trace.ps1 -TraceFile C:\temp\pbi-odbc.log
```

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

- Confirm Power BI Desktop was fully closed before `Start-Trace.ps1` and
  restarted after it.
- Use `-Scope Machine` from an elevated shell if Power BI runs under another
  identity or user-scope tracing is not picked up.
- Confirm the trace directory is writable by the Power BI process.
- Check `TraceDll` points at an existing `odbctrac.dll` for the client
  architecture.
- Power BI Desktop's custom connector cache can survive reinstalls. If the
  connector does not appear as `(Custom)`, remove the `.mez`/`.pqx` from the
  custom connectors folder, restart Power BI, and copy it back.
