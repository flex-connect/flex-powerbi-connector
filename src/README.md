# Source files

## Active

- `FlexSample.pq` — the connector used by `Build-Connector.ps1`. It is
  Microsoft's [SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC)
  adapted to the name `Flex`, the `"SQL Server"` ODBC driver, and an optional
  `Database` setting.
- `FlexSample.proj` — Power Query SDK project for `FlexSample.pq`.
- `Diagnostics.pqm` — minimal no-op diagnostics module used by the sample.
- `OdbcConstants.pqm` — ODBC constants.
- `Flex*.png` — connector icons.
- `Flex.query.pq` / `FlexTrace.query.pq` — manual PQTest queries.

The previous Starburst-derived source was removed from the repository. The
historical analysis is in `docs/what-changed-from-starburst.md`.

`Build-Connector.ps1` stages `FlexSample.pq` as `Flex.pq` in the package.
