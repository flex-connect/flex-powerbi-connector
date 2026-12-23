# Source files

## Active

- `FlexConnect.pq` — the connector used by `Build-Connector.ps1`. It is
  Microsoft's [SqlODBC sample](https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC)
  adapted to the name `FlexConnect` and the `"flex-odbc"` ODBC driver. It
  defines two data source kinds, `FlexConnect` (username/password,
  Windows/Kerberos, access token, Entra ID) and `FlexConnectOAuth` (OAuth 2.0,
  access token, username/password). flex-odbc reads its endpoint from the
  registered driver key; the connector passes Server, Port, the Advanced
  options, and the credentials for the selected authentication kind.
- `FlexConnect.proj` — Power Query SDK project for `FlexConnect.pq`.
- `OAuthProfile.pqm` — the single developer-configured OAuth 2.0 and Entra ID
  profile. Edit it and rebuild to point the connector at your identity
  provider.
- `ConnectionStringKeys.pqm` — the developer-configured whitelist of
  non-credential connection string keys the Advanced options field accepts.
  A generic/shipped build should ship `Keys = {}`; the bundled file carries the
  test-stack profile for the local flex-odbc-trino ODBC driver.
- `Diagnostics.pqm` — minimal no-op diagnostics module; `EnableTraceOutput`
  therefore has no effect in this build.
- `OdbcConstants.pqm` — ODBC constants.
- `FlexConnect*.png` — connector icons.
- `FlexConnect.query.pq` — manual Power Query SDK test query.

`Build-Connector.ps1` stages `FlexConnect.pq` as the package entry point.
