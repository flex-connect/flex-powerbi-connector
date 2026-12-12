# Source files

## Active

- `FlexSample.pq` — the connector used by `Build-Connector.ps1`. It is
  Microsoft's [SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC)
  adapted to the name `Flex`, the `"SQL Server"` ODBC driver, and an optional
  `Database` setting.
- `Diagnostics.pqm` — minimal no-op diagnostics module used by the sample.
- `OdbcConstants.pqm` — ODBC constants.
- `Flex*.png` — connector icons.
- `Flex.query.pq` — manual PQTest query.

## Historical / unused

- `Flex.pq` — the previous Starburst-derived connector. The build does not use
  it; it is kept only for history and can be deleted.
- `FlexTrace.query.pq` — stale trace-build query; can be deleted.
- `OdbcConstants.Sample.pqm` / `Flex.resources.resx` — sample copies; the build
  uses `OdbcConstants.pqm` and does not require the resource file (labels are
  hardcoded).

`Build-Connector.ps1` stages `FlexSample.pq` as `Flex.pq` in the package.
