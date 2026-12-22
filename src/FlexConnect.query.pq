// Manual test query for the Power Query SDK (VS Code).
//
// Credentials are resolved by the Power Query SDK, not by this file. Run
// "Set Credential" for this data source in the Power Query SDK section before
// evaluating the file.
//
// This query is not packaged into the .mez/.pqx.
// Server and Port are passed to flex-odbc as connection attributes; the
// current driver still reads the actual endpoint from its registered driver
// key. The sidecar's catalog model supplies the catalog and schema.
//
// The Advanced options record is a required parameter, because only required
// parameters are part of the data source path that TestConnection, the OAuth
// login functions, and the Aad authorization functions read. It carries one
// field, the connection string (non-credential properties). TLS is always on.
let
    Source = FlexConnect.Contents("127.0.0.1", 8443, []),
    Catalog = Source{[Name = "flex_odbc_test"]}[Data],
    Schema = Catalog{[Name = "dbo"]}[Data]
in
    Schema
