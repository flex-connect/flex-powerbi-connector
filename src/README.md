# Source files

## Active

- `FlexConnect.pq` — the connector used by `Build-Connector.ps1`. It is
  Microsoft's [SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC)
  adapted to the name `FlexConnect` and the `"flex-odbc"` ODBC driver. flex-odbc
  reads its endpoint and TLS configuration from the registered driver key, so
  the connector takes no connection parameters.
- `FlexConnect.proj` — Power Query SDK project for `FlexConnect.pq`.
- `Diagnostics.pqm` — minimal no-op diagnostics module; `EnableTraceOutput`
  therefore has no effect in this build.
- `OdbcConstants.pqm` — ODBC constants.
- `FlexConnect*.png` — connector icons.
- `FlexConnect.query.pq` — manual Power Query SDK test query.

`Build-Connector.ps1` stages `FlexConnect.pq` as the package entry point.
