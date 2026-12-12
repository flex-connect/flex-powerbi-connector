// Manual trace-session query for the Flex connector.
//
// Use with build/Flex.mez:
//   PQTest run-test -e build/Flex.mez -q src/FlexTrace.query.pq
//
// Set a credential for the {"server":"localhost,1433"} path first. This file
// is not packaged into the .mez/.pqx.
let
    Options = [
        Database = "flex_odbc_test"
    ],
    Source = Flex.Contents("localhost,1433", Options),
    Database = Source{[Name = "flex_odbc_test"]}[Data]
in
    Database
