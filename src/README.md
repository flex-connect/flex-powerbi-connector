# Source files

## Active

- `FlexConnect.pq` — the connector used by `Build-Connector.ps1`. It is
  Microsoft's [SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC)
  adapted to the name `FlexConnect` and the `"flex-odbc"` ODBC driver. It
  defines three data source kinds, `FlexConnect`, `FlexConnectOAuth`, and
  `FlexConnectAad`. flex-odbc reads its endpoint from the registered driver
  key; the connector passes Server, Port, the Advanced options, the selected
  profile, and the credentials for the selected authentication kind.
- `FlexConnect.proj` — Power Query SDK project for `FlexConnect.pq`.
- `OAuthProfiles.pqm` — the developer-configured OAuth 2.0 and Entra ID
  profiles the connector offers in the Profile dropdown. Edit it and rebuild to
  add or change a profile.
- `Diagnostics.pqm` — minimal no-op diagnostics module; `EnableTraceOutput`
  therefore has no effect in this build.
- `OdbcConstants.pqm` — ODBC constants.
- `FlexConnect*.png` — connector icons.
- `FlexConnect.query.pq` — manual Power Query SDK test query.

`Build-Connector.ps1` stages `FlexConnect.pq` as the package entry point.
