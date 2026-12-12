// Manual test query for the Power Query SDK (VS Code).
//
// Credentials are resolved by the Power Query SDK, not by this file. Run
// "Set Credential" for this data source in the Power Query SDK section before
// evaluating the file.
//
// This query is not packaged into the .mez/.pqx.
// For trace capture, enable DM tracing and use this same FlexConnect connector.
let
    Options = [
        Database = "flex_odbc_test"
    ],
    Source = FlexConnect.Contents("localhost,1433", Options),
    Database = Source{[Name = "flex_odbc_test"]}[Data],
    Schema = Database{[Name = "dbo"]}[Data]
in
    Schema
