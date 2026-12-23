// FlexConnect: Microsoft's SqlODBC sample adapted for flex-odbc.
//
// flex-odbc reads its transport configuration (ProtocolType,
// TransportEndpoint, and TLS material) from the machine's ODBCINST.INI driver
// key, not from the connection string. The connector therefore supplies the
// driver name, the endpoint attributes entered in Get Data, the non-credential
// connection properties from Advanced options, and the credentials for the
// selected authentication kind. "ODBC Driver 18 for SQL Server" is used only
// by the separate baseline artifact built by
// scripts/Build-SqlODBCConnector.ps1.
//
// flex-odbc now reports the ANSI capability defaults, catalog/schema metadata,
// and the ANSI identifier quote itself, so this connector does not override
// them. The connector only chooses the SQL dialect Power BI should emit
// (LIMIT/OFFSET and POSITION) and supplies credentials.
//
// Authentication kinds map onto the flex-odbc host's connection-string
// families (see docs/auth-kinds.md):
//
//   UsernamePassword  UID (plus PWD only when a password was entered)
//   Windows           Trusted_Connection=Yes (plus KerberosRemoteServiceName;
//                     the sidecar owns the Kerberos identity)
//   Key / Aad / OAuth AccessToken (bearer)
//
// TLS is always on: the connector always sends SSL=true, and the connection
// string field cannot turn it off or weaken its verification. The connector
// never sends the sidecar-owned OAuth2 provider keys. The OAuth kind acquires
// its own token with PKCE from the single developer-configured profile
// (src/OAuthProfile.pqm) and passes it as a bearer AccessToken.
//
[Version = "0.2.0"]
section FlexConnect;

// When set to true, additional trace information is written to the User log
// through Diagnostics.LogValue(). This repository ships a minimal no-op
// Diagnostics module, so the flag currently has no effect. Use the ODBC Driver
// Manager trace described in docs/trace-capture.md instead.
EnableTraceOutput = false;

/****************************
 * ODBC Driver Configuration
 ****************************/
// The name of your ODBC driver. Fixed per artifact: this connector targets
// flex-odbc, and the Driver 18 reference build is a separate artifact.
Config_DriverName = "flex-odbc";

// If your driver under-reports its SQL conformance level because it does not
// support the full range of CRUD operations, but does support the ANSI SQL required
// to support the SELECT operations performed by Power Query, you can override
// this value to report a higher conformance level. Please use one of the numeric
// values below (i.e. 8 for SQL_SC_SQL92_FULL).
//
// SQL_SC =
// [
//     SQL_SC_SQL92_ENTRY            = 1,
//     SQL_SC_FIPS127_2_TRANSITIONAL = 2,
//     SQL_SC_SQL92_INTERMEDIATE     = 4,
//     SQL_SC_SQL92_FULL             = 8
// ]
//
// Set to null to determine the value from the driver.
//
Config_SqlConformance = ODBC[SQL_SC][SQL_SC_SQL92_FULL];
// null, 1, 2, 4, 8
// This setting controls row count limits and offsets. If not set correctly, query
// folding capabilities for this connector will be extremely limited. You can use
// the LimitClauseKind constants to match common LIMIT/OFFSET SQL formats. If none
// of the supported formats match your desired SQL syntax, consider filing a feature
// request to support your variation.
//
// Supporting OFFSET is considerably less important than supporting LIMIT.
//
// LimitClauseKind values and formats:
//
// LimitClauseKind.Top (LIMIT only, OFFSET not supported)
// -------------------
// SELECT TOP 100 *
// FROM table
//
// LimitClauseKind.Limit (LIMIT only, OFFSET not supported)
// ---------------------
// SELECT *
// FROM table
// LIMIT 100
//
// LimitClauseKind.LimitOffset
// ---------------------------
// SELECT *
// FROM table
// LIMIT 100 OFFSET 200
//
// This option requires that the SQL dialect support all three variations:
// "LIMIT x", "LIMIT x OFFSET y" and "OFFSET y". If your SQL dialect only supports
// OFFSET when LIMIT is also specified, use LimitClauseKind.Limit instead.
//
// LimitClauseKind.AnsiSql2008
// ---------------------------
// SELECT *
// FROM table
// OFFSET 200 ROWS
// FETCH FIRST 100 ROWS ONLY
//
// flex-odbc forwards SQL to an ANSI sidecar, so use LIMIT/OFFSET instead of
// the SQL Server TOP form. The sample's default (LimitClauseKind.Top) is what
// makes Power BI emit T-SQL; H2 accepts "LIMIT x", "LIMIT x OFFSET y", and a
// bare "OFFSET y". The Starburst certified connector takes the same non-TOP
// route with a custom AstVisitor limit clause.
Config_LimitClauseKind = LimitClauseKind.LimitOffset;
// see above
// Set this option to true if your ODBC supports the standard username/password
// handling through the UID and PWD connection string parameters. If the user
// selects UsernamePassword auth, the supplied values will be automatically
// added to the CredentialConnectionString.
//
// If you wish to set these values yourself, or your driver requires additional
// parameters to be set, please set this option to 'false'
//
// This connector maps the credential itself, because it omits PWD when the
// password is empty (UID-only authentication), so the engine must not add its
// own UID/PWD keys.
//
Config_DefaultUsernamePasswordHandling = false;
// true, false
// Some drivers have problems will parameter bindings and certain data types.
// If the driver supports parameter bindings, then set this to true.
// When set to false, parameter values will be inlined as literals into the generated SQL.
// To enable inlining for a limited number of data types, set this value
// to null and set individual flags through the SqlCapabilities record.
//
// Set to null to determine the value from the driver.
//
Config_UseParameterBindings = null;
// true, false, null
// Override this setting to force the character escape value.
// This is typically done when you have set UseParameterBindings to false.
//
// Set to null to determine the value from the driver.
//
Config_StringLiteralEscapeCharacters  = { "'" }; // ex. { "'" } or { {"\", "\\"}, {"'", "\'"} }

// Override this if the driver expects the use of CAST instead of CONVERT.
// By default, the query will be generated using ANSI SQL CONVERT syntax.
//
// Set to null to leave default behavior.
//
Config_UseCastInsteadOfConvert = null;
// true, false, null
// Fold string functions to ANSI POSITION instead of LOCATE/CHARINDEX. This is
// the same override the Starburst certified connector uses; flex-odbc's sidecar
// accepts POSITION(substring IN string).
Config_UsePositionInsteadOfLocate = true;
// true, false, null
// Set this to true to enable Direct Query in addition to Import mode.
//
Config_EnableDirectQuery = true;

// true, false
// The redirect URI Power Query registers for custom connector OAuth flows.
OAuthRedirectUri = "https://oauth.powerbi.com/views/oauthredirect.html";

// Server and Port are shown in the Get Data dialog and passed to flex-odbc as
// Server/Port connection-string attributes. The current flex-odbc driver reads
// the actual endpoint from the ODBCINST.INI driver key, so these values are
// forwarded for the driver (and future implementations) but do not change the
// registered endpoint by themselves. A per-connection endpoint override is a
// flex-odbc TODO (see README "Future work").

// FlexConnect: the default connector. It offers username/password,
// Windows/Kerberos, access token, and Microsoft Entra ID (Aad).
[DataSource.Kind = "FlexConnect", Publish = "FlexConnect.Publish"]
shared FlexConnect.Contents = Value.ReplaceType(FlexConnectContentsImpl, FlexConnectContentsType);

// FlexConnect (OAuth 2.0): a separate data source kind because Power BI does
// not reliably offer both OAuth and Aad in one connector (docs/auth-kinds.md).
[DataSource.Kind = "FlexConnectOAuth", Publish = "FlexConnectOAuth.Publish"]
shared FlexConnectOAuth.Contents = Value.ReplaceType(FlexConnectOAuthContentsImpl, FlexConnectOAuthContentsType);

FlexConnectContentsType = FlexConnectType("FlexConnect", FlexConnectAdvancedOptions);

FlexConnectOAuthContentsType = FlexConnectType("FlexConnect (OAuth 2.0)", FlexConnectAdvancedOptions);

// Server and Port are required parameters, so they are part of the data source
// path. The Advanced options record is optional: the credential-time functions
// read the single profile from src/OAuthProfile.pqm, so they do not need the
// connection string from the path. Keeping the record optional also lets Power
// BI enable Sign in when the user leaves the connection string blank.
FlexConnectType = (typeName as text, advancedOptions as type) as type =>
    type function (
        Server as (type text meta [
            Documentation.FieldCaption = "Server",
            Documentation.FieldDescription = "Sidecar host name (no scheme or port). Passed to flex-odbc as the Server attribute.",
            Documentation.SampleValues = { "127.0.0.1" }
        ]),
        Port as (type number meta [
            Documentation.FieldCaption = "Port",
            Documentation.FieldDescription = "Sidecar port. Passed to flex-odbc as the Port attribute.",
            Documentation.SampleValues = { 8443 }
        ]),
        optional options as (advancedOptions meta [
            Documentation.FieldCaption = "Advanced options"
        ])
    ) as table meta [
        Documentation.Name = typeName
    ];

// Advanced options. The connector deliberately exposes one field: every
// non-credential connection property goes through the connection string field,
// which the connector parses and whitelists. TLS is always on, so there is no
// SSL switch, and the OAuth and Entra ID settings come from the single profile
// in src/OAuthProfile.pqm rather than from the dialog.
FlexConnectAdvancedOptions = type [
    optional ExtraConnectionString = (type text meta [
        Documentation.FieldCaption = "Connection string (non-credential properties)",
        Documentation.FieldDescription = "Additional non-credential connection properties as key=value pairs separated by semicolons. Only the keys enabled in the bundled connection string key profile (src/ConnectionStringKeys.pqm) are accepted; wrap a value that contains a semicolon in braces, for example Key={value;with;semicolon}. TLS is always on and cannot be changed here.",
        Documentation.SampleValues = { "Key=Value" }
    ])
];

FlexConnectContentsImpl = (Server as text, Port as number, optional options as record) as table =>
    FlexConnectImpl(Server, Port, if options = null then [] else options);

FlexConnectOAuthContentsImpl = (Server as text, Port as number, optional options as record) as table =>
    FlexConnectImpl(Server, Port, if options = null then [] else options);

FlexConnectImpl = (Server as text, Port as number, Options as record) as table =>
    let
        //
        // Connection string settings
        //
        // flex-odbc reads its transport configuration (ProtocolType,
        // TransportEndpoint, and TLS material) from the registered
        // ODBCINST.INI driver key. Server and Port are still passed through;
        // data-source authentication is inferred by the driver from the
        // credential keys added below.
        //
        ServerName = Text.Trim(Server),
        PortNumber = Port,
        //
        // Advanced options
        //
        // The dialog exposes one field, the connection string. The OAuth and
        // Entra ID override fields are not declared in the type, so they never
        // appear in the dialog, but callers that pass them keep working: M
        // keeps undeclared record fields.
        OptionValue = (name as text) =>
            let
                names = Record.FieldNames(Options),
                match = List.First(List.Select(names, (candidate) => Text.Lower(candidate) = Text.Lower(name)), null)
            in
                if match = null then null else Record.FieldOrDefault(Options, match, null),
        OptionText = (name as text) as nullable text =>
            let
                value = OptionValue(name)
            in
                if value = null then null else Text.Trim(Text.From(value)),
        IsPresent = (value as nullable text) as logical => value <> null and value <> "",
        UnknownOptions = List.Select(
            Record.FieldNames(Options),
            (name) => not List.Contains(AllowedOptionFields, Text.Lower(name))
        ),
        ExtraConnectionString =
            let
                raw = OptionText("ExtraConnectionString")
            in
                if IsPresent(raw) then ValidateExtraConnectionString(raw) else null,
        ExtraConnectionStringKeys =
            if ExtraConnectionString = null then
                {}
            else
                List.Transform(ParseConnectionStringPairs(ExtraConnectionString), (pair) => Text.Lower(pair[Key])),
        HasKerberosServiceName = List.Contains(ExtraConnectionStringKeys, "kerberosremoteservicename"),
        //
        // Handle credentials
        // Credentials are not persisted with the query and are set through a separate
        // record field - CredentialConnectionString. The connector maps every
        // authentication kind itself, so Config_DefaultUsernamePasswordHandling
        // is false.
        //
        Credential = Extension.CurrentCredential(),
        AuthenticationKind = Credential[AuthenticationKind]?,
        // The Aad kind may be spelled "AAD", so the comparisons use a lower-case copy.
        Kind = if AuthenticationKind = null then null else Text.Lower(Text.From(AuthenticationKind)),
        Username = let value = Credential[Username]? in if value = null then null else Text.From(value),
        TrimmedUsername = if Username = null then null else Text.Trim(Username),
        Password = let value = Credential[Password]? in if value = null then null else Text.From(value),
        UsesToken = Kind = "key" or Kind = "oauth" or Kind = "aad",
        AccessToken =
            let
                value =
                    if Kind = "key" then
                        Credential[Key]?
                    else if Kind = "oauth" or Kind = "aad" then
                        Credential[access_token]?
                    else
                        null
            in
                if value = null then null else Text.From(value),
        // The connection string is built as text so that the Advanced options
        // text reaches the driver exactly as entered, braces included.
        ConnectionString =
            if ServerName = "" then
                error Error.Record("Expression.Error", "Server must not be empty.")
            else if PortNumber < 1 or PortNumber > 65535 or Number.RoundDown(PortNumber) <> PortNumber then
                error Error.Record("Expression.Error", "Port must be an integer between 1 and 65535.")
            else if not List.IsEmpty(UnknownOptions) then
                error Error.Record("Expression.Error", "'" & Text.Combine(UnknownOptions, ", ") & "' is not an Advanced option. Connection properties go in the connection string field, OAuth and Entra ID settings come from src/OAuthProfile.pqm, and TLS is always on.")
            else if Kind = "windows" and not HasKerberosServiceName then
                error Error.Record("Expression.Error", "Windows/Kerberos authentication requires KerberosRemoteServiceName in the connection string field.")
            else if Kind = "windows" and IsPresent(Password) then
                error Error.Record("Expression.Error", "Windows/Kerberos authentication uses the sidecar's Kerberos ticket/keytab and does not use a password. Select the Username and password authentication kind for password authentication.")
            else if Kind = "usernamepassword" and not IsPresent(TrimmedUsername) then
                error Error.Record("Expression.Error", "A username is required for username and password authentication.")
            else if UsesToken and not IsPresent(AccessToken) then
                error Error.Record("Expression.Error", "An access token is required for " & Text.From(AuthenticationKind) & " authentication.")
            else
                Text.Combine(
                    List.RemoveNulls({
                        FormatConnectionProperty("Driver", Config_DriverName),
                        FormatConnectionProperty("Server", ServerName),
                        FormatConnectionProperty("Port", Text.From(PortNumber)),
                        // TLS is always on.
                        FormatConnectionProperty("SSL", "true"),
                        ExtraConnectionString
                    }),
                    ";"
                ),
        CredentialConnectionString =
            if Kind = "usernamepassword" then
                // An empty password selects UID-only authentication. Sending
                // PWD= would make flex-odbc infer Basic with an empty password.
                if IsPresent(Password) then
                    [UID = Username, PWD = Password]
                else
                    [UID = Username]
            else if Kind = "windows" then
                // set connection string parameters used for windows/kerberos authentication
                [Trusted_Connection = "Yes"]
            else if UsesToken then
                // Key, OAuth, and Aad all end in a bearer token
                [AccessToken = AccessToken]
            else
                error Error.Record("DataSource.Error", "Unhandled authentication kind: " & (if AuthenticationKind = null then "null" else Text.From(AuthenticationKind))),
        //
        // Configuration options for the call to Odbc.DataSource
        //
        defaultConfig = Diagnostics.LogValue("BuildOdbcConfig", BuildOdbcConfig()),
        SqlCapabilities = Diagnostics.LogValue(
            "SqlCapabilities_Options",
            defaultConfig[SqlCapabilities] & [
                // Connector-level DirectQuery folding hints, matching
                // Microsoft's DirectQuery SqlODBC sample. flex-odbc reports
                // SQL_SC_SQL92_ENTRY and zero predicate/aggregate bits as its
                // conservative ANSI-sidecar defaults; the H2 sidecar does
                // execute SQL-92 GROUP BY, joins, predicates, and aggregates,
                // so the connector declares the folding dialect it wants.
                SupportsTop = false,
                SupportsDerivedTable = true,
                Sql92Conformance = 8, // SQL_SC_SQL92_FULL
                GroupByCapabilities = 4, // SQL_GB_NO_RELATION
                FractionalSecondsScale = 3
            ]
        ),
        // Please refer to the ODBC specification for SQLGetInfo properties and values.
        // https://github.com/Microsoft/ODBC-Specification/blob/master/Windows/inc/sqlext.h
        // flex-odbc reports the rest of the ANSI capability defaults itself
        // (grouping, limits, joins, value expressions, functions, aliases,
        // identifiers, catalog/schema usage, quote char). Only the SQL-92
        // predicate/aggregate claims remain connector-side, matching the
        // SqlODBC DirectQuery sample.
        SQLGetInfo = Diagnostics.LogValue(
            "SQLGetInfo_Options",
            defaultConfig[SQLGetInfo]
                & [
                    SQL_SQL92_PREDICATES = ODBC[SQL_SP][All],
                    SQL_AGGREGATE_FUNCTIONS = ODBC[SQL_AF][All]
                ]
        ),
        // SQLGetTypeInfo can be specified in two ways:
        // 1. A #table() value that returns the same type information as an ODBC
        //    call to SQLGetTypeInfo.
        // 2. A function that accepts a table argument, and returns a table. The
        //    argument will contain the original results of the ODBC call to SQLGetTypeInfo.
        //    Your function implementation can modify/add to this table.
        //
        // For details of the format of the types table parameter and expected return value,
        // please see: https://docs.microsoft.com/en-us/sql/odbc/reference/syntax/sqlgettypeinfo-function
        //
        // The sample implementation provided here will simply output the original table
        // to the user trace log, without any modification.
        SQLGetTypeInfo = (types) =>
            if (EnableTraceOutput <> true) then
                types
            else
                let
                    // Outputting the entire table might be too large, and result in the value being truncated.
                    // We can output a row at a time instead with Table.TransformRows()
                    rows = Table.TransformRows(types, each Diagnostics.LogValue("SQLGetTypeInfo " & _[TYPE_NAME], _)),
                    toTable = Table.FromRecords(rows)
                in
                    Value.ReplaceType(toTable, Value.Type(types)),
        // SQLColumns is a function handler that receives the results of an ODBC call
        // to SQLColumns(). The source parameter contains a table with the data type
        // information. This override is typically used to fix up data type mismatches
        // between calls to SQLGetTypeInfo and SQLColumns.
        //
        // For details of the format of the source table parameter, please see:
        // https://docs.microsoft.com/en-us/sql/odbc/reference/syntax/sqlcolumns-function
        //
        // The sample implementation provided here will simply output the original table
        // to the user trace log, without any modification.
        SQLColumns = (catalogName, schemaName, tableName, columnName, source) =>
            if (EnableTraceOutput <> true) then
                source
            else
            // the if statement conditions will force the values to evaluated/written to diagnostics
            if (
                Diagnostics.LogValue("SQLColumns.TableName", tableName) <> "***"
                and Diagnostics.LogValue("SQLColumns.ColumnName", columnName) <> "***"
            ) then
                let
                    // Outputting the entire table might be too large, and result in the value being truncated.
                    // We can output a row at a time instead with Table.TransformRows()
                    rows = Table.TransformRows(source, each Diagnostics.LogValue("SQLColumns", _)),
                    toTable = Table.FromRecords(rows)
                in
                    Value.ReplaceType(toTable, Value.Type(source))
            else
                source,
        // An empty CredentialConnectionString record makes the engine build an
        // invalid connection string ("No properties were defined"), so the
        // anonymous kind omits the field instead of passing an empty record.
        CredentialOptions =
            if Record.FieldCount(CredentialConnectionString) = 0 then
                []
            else
                [CredentialConnectionString = CredentialConnectionString],
        OdbcDatasource = Odbc.DataSource(
            ConnectionString,
            [
                // A logical (true/false) that sets whether to view the tables grouped by their schema names
                HierarchicalNavigation = true,
                // The connector publishes its own NativeQueryProperties below,
                // so hide the Odbc.DataSource native query entry point.
                HideNativeQuery = true,
                // Allows upconversion of numeric types
                SoftNumbers = true,
                // Allow upconversion / resizing of numeric and string types
                TolerateConcatOverflow = true,
                // Enables connection pooling via the system ODBC manager
                ClientConnectionPooling = true,
                // The connector supplies Trusted_Connection itself, together with
                // the Kerberos options the sidecar requires, so the engine must
                // not add its own SQL-compatible Windows authentication keys.
                SqlCompatibleWindowsAuth = false,
                // These values should be set by previous steps
                SqlCapabilities = SqlCapabilities,
                SQLColumns = SQLColumns,
                SQLGetInfo = SQLGetInfo,
                SQLGetTypeInfo = SQLGetTypeInfo,
                OnError = OnOdbcError
            ]
                & CredentialOptions
        ),
        // Build the navigation dialog from information_schema so that the
        // schema and table lists are loaded lazily, one level at a time. The
        // leaf table data still comes from Odbc.DataSource so query folding
        // and DirectQuery keep working.
        CatalogNavigation = ToCatalogNavigation(OdbcDatasource, ConnectionString, CredentialOptions)
    in
        CatalogNavigation;

//
// Navigation table functions
//
// The navigation dialog is a three-level tree: catalog -> schema -> table.
// Each level's Data field is a navigation table built on demand, so the
// schema query runs only when a catalog is expanded and the table query runs
// only when a schema is expanded. The leaf table data is looked up in the
// underlying Odbc.DataSource hierarchy.
//
QuoteIdentifier = (name as text) as text =>
    """" & Text.Replace(name, """", """""") & """";

QuoteStringLiteral = (value as text) as text =>
    "'" & Text.Replace(value, "'", "''") & "'";

ToCatalogNavigation = (odbcDataSource as table, connectionString as text, connectionOptions as record) as table =>
    let
        catalogRecords = Table.TransformRows(
            odbcDataSource,
            each [
                Name = _[Name],
                Data = ToSchemaNavigation(odbcDataSource, connectionString, connectionOptions, _[Name]),
                Kind = "Database",
                IsLeaf = false,
                // The underlying Odbc.DataSource catalog node is the target
                // for native queries (see NativeQueryProperties in Publish).
                NativeData = _[Data]
            ]
        ),
        catalogTable = Table.FromRecords(catalogRecords, {"Name", "Data", "Kind", "IsLeaf", "NativeData"})
    in
        ToNavigation(catalogTable);

ToSchemaNavigation = (odbcDataSource as table, connectionString as text, connectionOptions as record, catalogName as text) as table =>
    let
        queryTable = Table.TransformColumnNames(
            Odbc.Query(
                connectionString,
                "SELECT DISTINCT schema_name FROM " & QuoteIdentifier(catalogName)
                    & ".information_schema.schemata ORDER BY schema_name",
                connectionOptions
            ),
            Text.Lower
        ),
        schemaRecords = Table.TransformRows(
            queryTable,
            each [
                Name = _[schema_name],
                Data = ToTableNavigation(odbcDataSource, connectionString, connectionOptions, catalogName, _[schema_name]),
                Kind = "Schema",
                IsLeaf = false
            ]
        ),
        schemaTable = Table.FromRecords(schemaRecords, {"Name", "Data", "Kind", "IsLeaf"})
    in
        ToNavigation(schemaTable);

ToTableNavigation = (odbcDataSource as table, connectionString as text, connectionOptions as record, catalogName as text, schemaName as text) as table =>
    let
        queryTable = Table.TransformColumnNames(
            Odbc.Query(
                connectionString,
                "SELECT table_catalog, table_schema, table_name, table_type FROM "
                    & QuoteIdentifier(catalogName)
                    & ".information_schema.tables WHERE table_schema = " & QuoteStringLiteral(schemaName)
                    & " AND table_type IN ('BASE TABLE', 'VIEW') ORDER BY table_schema, table_name",
                connectionOptions
            ),
            Text.Lower
        ),
        tableRecords = Table.TransformRows(
            queryTable,
            each [
                Name = _[table_name],
                Data = TableData(odbcDataSource, catalogName, schemaName, _[table_name]),
                Kind = if Text.Upper(_[table_type]) = "VIEW" then "View" else "Table",
                IsLeaf = true
            ]
        ),
        tableTable = Table.FromRecords(tableRecords, {"Name", "Data", "Kind", "IsLeaf"})
    in
        ToNavigation(tableTable);

// Look up the leaf table in the underlying Odbc.DataSource hierarchy. The
// lookup is by name only so it works for both tables and views regardless of
// the Kind value Odbc.DataSource assigns.
TableData = (odbcDataSource as table, catalogName as text, schemaName as text, tableName as text) as table =>
    let
        catalogRow = Table.SelectRows(odbcDataSource, each [Name] = catalogName){0},
        schemaTable = catalogRow[Data],
        schemaRow = Table.SelectRows(schemaTable, each [Name] = schemaName){0},
        tableTable = schemaRow[Data],
        tableRow = Table.SelectRows(tableTable, each [Name] = tableName){0}
    in
        tableRow[Data];

ToNavigation = (dataTable as table) as table =>
    let
        originalTableType = Value.Type(dataTable),
        newTableType = Type.AddTableKey(originalTableType, {"Name", "Kind"}, true) meta [
            NavigationTable.NameColumn = "Name",
            NavigationTable.DataColumn = "Data",
            NavigationTable.ItemKindColumn = "Kind",
            Preview.DelayColumn = "Kind",
            NavigationTable.IsLeafColumn = "IsLeaf"
        ],
        navigationTable = Value.ReplaceType(dataTable, newTableType)
    in
        navigationTable;

// Data Source Kind description
FlexConnect = [
    // Set the TestConnection handler to enable gateway support.
    // The TestConnection handler will invoke your data source function to
    // validate the credentials the user has provider. Ideally, this is not
    // an expensive operation to perform. By default, the dataSourcePath value
    // will be a json string containing the required parameters of your data
    // source function. These should be parsed and parsed as individual parameters
    // to the specified data source function.
    TestConnection = (dataSourcePath) => FlexConnectTestConnection("FlexConnect.Contents", dataSourcePath),
    // Set supported types of authentication. Aad is first because Power BI
    // may honor only the first kind listed; Entra ID is the default for this
    // connector.
    Authentication = [
        Aad = [
            AuthorizationUri = AadAuthorizationUri,
            Resource = AadResource,
            Scope = ".default",
            Label = "Entra ID"
        ],
        UsernamePassword = [
            Label = "Username and password"
        ],
        Windows = [
            Label = "Windows / Kerberos"
        ],
        Key = [
            Label = "Access token (JWT)",
            KeyLabel = "Access token (JWT)"
        ]
    ],
    Label = "FlexConnect"
];

// Data Source Kind description for the OAuth 2.0 connector.
FlexConnectOAuth = [
    TestConnection = (dataSourcePath) => FlexConnectTestConnection("FlexConnectOAuth.Contents", dataSourcePath),
    Authentication = [
        OAuth = [
            StartLogin = OAuthStartLogin,
            FinishLogin = OAuthFinishLogin,
            Refresh = OAuthRefresh,
            Label = "OAuth 2.0"
        ],
        Key = [
            Label = "Access token (JWT)",
            KeyLabel = "Access token (JWT)"
        ],
        UsernamePassword = [
            Label = "Username and password"
        ]
    ],
    Label = "FlexConnect (OAuth 2.0)"
];

// The data source path is a json string of the data source function's required
// parameters. The Advanced options record is optional, so it is usually absent
// from the path; DataSourcePathOptions falls back to an empty record.
FlexConnectTestConnection = (functionName as text, dataSourcePath as text) as list =>
    let
        json = Json.Document(dataSourcePath),
        options = DataSourcePathOptions(dataSourcePath)
    in
        { functionName, json[Server], json[Port], options };

// Data Source UI publishing description
FlexConnect.Publish = FlexConnectPublish("FlexConnect", "Connect to Flex through the FlexConnect connector");

FlexConnectOAuth.Publish = FlexConnectPublish("FlexConnect (OAuth 2.0)", "Connect to Flex through the FlexConnect connector with OAuth 2.0");

FlexConnectPublish = (typeName as text, typeTooltip as text) =>
    [
        Beta = false,
        Category = "Other",
        ButtonText = { typeName, typeTooltip },
        LearnMoreUrl = "https://github.com/flex-connect/flex-powerbi-connector",
        SupportsDirectQuery = Config_EnableDirectQuery,
        SourceImage = FlexConnect.Icons,
        SourceTypeImage = FlexConnect.Icons,
        // Native query support. The native query dialog selects a catalog;
        // the engine finds the catalog row in the navigation table and uses
        // its NativeData (the underlying Odbc.DataSource catalog node).
        NativeQueryProperties = [
            NavigationSteps = {
                [
                    Indices = {
                        [
                            FieldDisplayName = "Catalog",
                            IndexName = "Name"
                        ],
                        [
                            ConstantValue = "Database",
                            IndexName = "Kind"
                        ]
                    },
                    FieldAccess = "NativeData"
                ]
            },
            DefaultOptions = [
                EnableFolding = true
            ]
        ]
    ];

FlexConnect.Icons = [
    Icon16 = {
        Extension.Contents("FlexConnect16.png"),
        Extension.Contents("FlexConnect20.png"),
        Extension.Contents("FlexConnect24.png"),
        Extension.Contents("FlexConnect32.png")
    },
    Icon32 = {
        Extension.Contents("FlexConnect32.png"),
        Extension.Contents("FlexConnect40.png"),
        Extension.Contents("FlexConnect48.png"),
        Extension.Contents("FlexConnect64.png")
    }
];

//
// Connection string helpers
//
// One key=value pair. A value that contains a semicolon, a brace, or
// significant leading or trailing whitespace is wrapped in braces, which is
// the grammar flex-odbc's connection-string parser accepts.
FormatConnectionProperty = (key as text, value as text) as text =>
    let
        needsBraces =
            Text.Contains(value, ";")
                or Text.Contains(value, "{")
                or Text.Contains(value, "}")
                or value <> Text.Trim(value)
    in
        key & "=" & (if needsBraces then "{" & Text.Replace(value, "}", "}}") & "}" else value);

// The keys the Advanced options connection string may carry, loaded from
// src/ConnectionStringKeys.pqm. The list is kept in its own file so the
// whitelist can be reviewed and updated without touching the connector logic.
ExtraConnectionStringKeys = ConnectionStringKeys[Keys];

// The Advanced options record fields the connector accepts. Only the
// connection string is declared in the type, so it is the only field the
// dialog shows. OAuth and Entra ID settings come from src/OAuthProfile.pqm.
AllowedOptionFields = {
    "extraconnectionstring"
};

// Validate the Advanced options connection string and return it unchanged, so
// that the braces the user typed reach flex-odbc's parser as they are.
ValidateExtraConnectionString = (connectionString as text) as text =>
    let
        allowed = List.Transform(ExtraConnectionStringKeys, Text.Lower),
        keys = List.Transform(ParseConnectionStringPairs(connectionString), (pair) => Text.Lower(pair[Key])),
        invalid = List.Distinct(List.Select(keys, (key) => not List.Contains(allowed, key))),
        duplicated = List.Distinct(List.Select(keys, (key) => List.Count(List.Select(keys, (other) => other = key)) > 1))
    in
        if not List.IsEmpty(invalid) then
            error Error.Record(
                "Expression.Error",
                "'" & Text.Combine(invalid, ", ") & "' are not valid connection string properties. Valid properties are: '"
                    & Text.Combine(ExtraConnectionStringKeys, ", ") & "'."
            )
        else if not List.IsEmpty(duplicated) then
            error Error.Record("Expression.Error", "'" & Text.Combine(duplicated, ", ") & "' is specified more than once.")
        else
            connectionString;

// Split "key=value;key2={value;with;semicolons}" into key/value records.
// Braces follow flex-odbc's parser: a braced value may contain semicolons and
// escapes a literal brace as }}.
ParseConnectionStringPairs = (connectionString as text) as list =>
    let
        state = List.Accumulate(
            Text.ToList(connectionString),
            [Braced = false, Buffer = "", Tokens = {}],
            (current, character) =>
                if character = "{" and not current[Braced] then
                    [Braced = true, Buffer = current[Buffer] & character, Tokens = current[Tokens]]
                else if character = "}" and current[Braced] then
                    [Braced = false, Buffer = current[Buffer] & character, Tokens = current[Tokens]]
                else if character = ";" and not current[Braced] then
                    [Braced = false, Buffer = "", Tokens = current[Tokens] & { current[Buffer] }]
                else
                    [Braced = current[Braced], Buffer = current[Buffer] & character, Tokens = current[Tokens]]
        ),
        tokens = List.Select(state[Tokens] & { state[Buffer] }, each Text.Trim(_) <> ""),
        pairs = List.Transform(
            tokens,
            (token) =>
                let
                    separator = Text.PositionOf(token, "=")
                in
                    if separator = -1 then
                        error Error.Record("Expression.Error", "Connection string properties must be key=value pairs: '" & Text.Trim(token) & "'.")
                    else
                        [
                            Key = Text.Trim(Text.Start(token, separator)),
                            Value = Text.Trim(Text.Range(token, separator + 1))
                        ]
        )
    in
        if state[Braced] then
            error Error.Record("Expression.Error", "The connection string has an unbalanced '{'.")
        else
            pairs;

// The Advanced options record inside a data source path, or an empty record.
// The lookup is case-insensitive so that a host that renames the parameter
// cannot silently drop the connection properties.
DataSourcePathOptions = (dataSourcePath as text) as record =>
    let
        json = try Json.Document(dataSourcePath) otherwise null,
        names = if json is record then Record.FieldNames(json) else {},
        optionName = List.First(List.Select(names, (name) => Text.Lower(name) = "options"), null),
        // Record field access with an identifier is a literal field name in M,
        // so the dynamic lookup goes through Record.FieldOrDefault.
        options = if optionName = null then null else Record.FieldOrDefault(json, optionName, null)
    in
        if options is record then options else [];

// A trimmed text field of a record, or null when it is absent or empty. The
// lookup is case-insensitive.
RecordText = (record as record, name as text) as nullable text =>
    let
        names = Record.FieldNames(record),
        match = List.First(List.Select(names, (candidate) => Text.Lower(candidate) = Text.Lower(name)), null),
        value = if match = null then null else Record.FieldOrDefault(record, match, null)
    in
        if value = null or Text.Trim(Text.From(value)) = "" then null else Text.Trim(Text.From(value));

// The first non-empty value, or null.
FirstNonEmpty = (values as list) as nullable text =>
    List.First(List.Select(values, (value) => value <> null and value <> ""), null);

//
// OAuth helper functions
//
// The connector runs the authorization code flow with PKCE as a public
// client and passes the resulting access token to flex-odbc as a bearer
// AccessToken. It never holds a client secret and never sends the
// sidecar-owned OAuth2 provider keys. The provider settings come from the
// single profile in src/OAuthProfile.pqm.
//
// https://learn.microsoft.com/en-us/power-query/handling-authentication
//
OAuthConfig = () as record =>
    let
        profile = OAuthProfile,
        issuer = RecordText(profile, "Issuer"),
        discoveryUrl = RecordText(profile, "DiscoveryUrl"),
        clientId = RecordText(profile, "ClientId"),
        scope = FirstNonEmpty({ RecordText(profile, "Scope"), "openid" }),
        explicitAuthorization = RecordText(profile, "AuthorizationEndpoint"),
        explicitToken = RecordText(profile, "TokenEndpoint"),
        needsDiscovery = explicitAuthorization = null or explicitToken = null,
        // The discovery document is public. The certified Starburst and
        // Databricks connectors call Web.Contents from their OAuth functions
        // the same way, without a Web credential.
        document =
            if not needsDiscovery then
                null
            else if discoveryUrl <> null then
                Json.Document(Web.Contents(discoveryUrl, [Headers = [Accept = "application/json"]]))
            else if issuer <> null then
                Json.Document(Web.Contents(Text.TrimEnd(issuer, "/") & "/.well-known/openid-configuration", [Headers = [Accept = "application/json"]]))
            else
                error Error.Record("DataSource.Error", "src/OAuthProfile.pqm has no Issuer, DiscoveryUrl, or explicit authorization and token endpoints."),
        authorizationEndpoint =
            if explicitAuthorization <> null then
                explicitAuthorization
            else if document is record then
                document[authorization_endpoint]?
            else
                null,
        tokenEndpoint =
            if explicitToken <> null then
                explicitToken
            else if document is record then
                document[token_endpoint]?
            else
                null
    in
        if clientId = null then
            error Error.Record("DataSource.Error", "src/OAuthProfile.pqm has no ClientId. Add one to src/OAuthProfile.pqm.")
        else if authorizationEndpoint = null or tokenEndpoint = null then
            error Error.Record("DataSource.Error", "src/OAuthProfile.pqm has no authorization or token endpoint. Check its Issuer or DiscoveryUrl.")
        else
            [
                Issuer = issuer,
                ClientId = clientId,
                Scope = scope,
                AuthorizationEndpoint = authorizationEndpoint,
                TokenEndpoint = tokenEndpoint
            ];

OAuthStartLogin = (dataSourcePath, state, display) =>
    let
        config = OAuthConfig(),
        codeVerifier = Text.NewGuid() & Text.NewGuid(),
        codeChallenge = Base64UrlEncode(Crypto.CreateHash(CryptoAlgorithm.SHA256, Text.ToBinary(codeVerifier, TextEncoding.Ascii))),
        query = Uri.BuildQueryString([
            client_id = config[ClientId],
            scope = config[Scope],
            response_type = "code",
            state = state,
            code_challenge = codeChallenge,
            code_challenge_method = "S256",
            redirect_uri = OAuthRedirectUri
        ]),
        separator = if Text.Contains(config[AuthorizationEndpoint], "?") then "&" else "?",
        loginUri = config[AuthorizationEndpoint] & separator & query
    in
        [
            LoginUri = loginUri,
            CallbackUri = OAuthRedirectUri,
            WindowWidth = 1024,
            WindowHeight = 720,
            Context = codeVerifier
        ];

OAuthFinishLogin = (context, callbackUri, state) =>
    let
        parts = Uri.Parts(callbackUri)[Query],
        errorCode = parts[error]?,
        errorDescription = parts[error_description]?,
        code = parts[code]?
    in
        if errorCode <> null then
            error Error.Record(
                "DataSource.Error",
                "OAuth authorization failed: " & Text.From(errorCode) & (if errorDescription = null then "" else " " & Text.From(errorDescription))
            )
        else if code = null then
            error Error.Record("DataSource.Error", "The OAuth callback did not contain an authorization code.")
        else
            OAuthTokenRequest(
                OAuthConfig(),
                [
                    grant_type = "authorization_code",
                    code = code,
                    code_verifier = context,
                    redirect_uri = OAuthRedirectUri
                ]
            );

OAuthRefresh = (dataSourcePath, refreshToken) =>
    OAuthTokenRequest(
        OAuthConfig(),
        [
            grant_type = "refresh_token",
            refresh_token = refreshToken
        ]
    );

// Parse a token-endpoint response and return the token document, or raise a
// DataSource.Error. The body is read once with Json.Document and the status
// metadata is not touched: Value.Metadata on a Web.Contents response makes
// Power BI Desktop send the POST a second time, and the IdP rejects the
// replayed authorization code as already used.
OAuthTokenResponse = (response as binary) as record =>
    let
        document = try Json.Document(response) otherwise null,
        errorCode = if document is record then document[error]? else null,
        errorDescription = if document is record then document[error_description]? else null,
        accessToken = if document is record then document[access_token]? else null
    in
        if errorCode = null and accessToken <> null then
            document
        else
            error Error.Record(
                "DataSource.Error",
                "The OAuth token request failed"
                    & (if errorCode = null then "" else ": " & Text.From(errorCode))
                    & (if errorDescription = null then "" else " " & Text.From(errorDescription))
            );

OAuthTokenRequest = (config as record, parameters as record) as record =>
    let
        content = parameters & [client_id = config[ClientId]]
    in
        OAuthTokenResponse(
            Web.Contents(
                config[TokenEndpoint],
                [
                    Content = Text.ToBinary(Uri.BuildQueryString(content)),
                    Headers = [
                        #"Content-type" = "application/x-www-form-urlencoded",
                        Accept = "application/json"
                    ],
                    ManualStatusHandling = {400, 401, 403}
                ]
            )
        );

// Create a SHA256 hash in URL-ready base64 (the PKCE code challenge).
Base64UrlEncode = (value as binary) as text =>
    let
        base64 = Binary.ToText(value, BinaryEncoding.Base64),
        trimmed = Text.TrimEnd(base64, "=")
    in
        Text.Replace(Text.Replace(trimmed, "+", "-"), "/", "_");

//
// Aad helper functions
//
// The Aad kind uses the built-in Microsoft Entra client, so the connector
// only has to name the authorization endpoint and the resource application.
// Both come from the single profile in src/OAuthProfile.pqm.
//
AadAuthorizationUri = (dataSourcePath as text) as text =>
    let
        tenant = FirstNonEmpty({ RecordText(OAuthProfile, "TenantId"), "common" })
    in
        if Text.Contains(tenant, "/") then
            error Error.Record("DataSource.Error", "The Entra tenant must be a tenant ID or a domain name, not a URL.")
        else
            "https://login.microsoftonline.com/" & tenant & "/oauth2/authorize";

AadResource = (dataSourcePath as text) as text =>
    let
        resource = RecordText(OAuthProfile, "Resource")
    in
        if resource = null then
            error Error.Record("DataSource.Error", "src/OAuthProfile.pqm has no Resource. Add an Entra ID Resource to src/OAuthProfile.pqm.")
        else
            resource;

//
// Error handling
//
// The Windows Driver Manager can drop connect-time diagnostics, which leaves
// Power BI with "An error occurred but no ODBC error information was
// available." When that happens the connector adds the checks that most often
// explain it. Every other error is re-raised unchanged.
OnOdbcError = (errorRecord as record) as any =>
    let
        detail = Record.FieldOrDefault(errorRecord, "Detail", null),
        odbcErrors = if detail is record then Record.FieldOrDefault(detail, "OdbcErrors", null) else null,
        // The engine reports the driver's diagnostics as an OdbcErrors table and
        // repeats the first one as NativeError and SQLState.
        hasOdbcErrors =
            (odbcErrors is table and not Table.IsEmpty(odbcErrors))
                or (odbcErrors is list and not List.IsEmpty(odbcErrors))
                or (detail is record and (Record.HasFields(detail, "NativeError") or Record.HasFields(detail, "SQLState"))),
        reason = Record.FieldOrDefault(errorRecord, "Reason", null),
        message = Record.FieldOrDefault(errorRecord, "Message", "An unknown error occurred."),
        hint = "flex-odbc returned no ODBC diagnostics. Check that SSL matches the endpoint (a TLS port needs SSL enabled), that the flex-odbc driver is installed, and that the Advanced options for this authentication kind are set."
    in
        if hasOdbcErrors or reason <> "DataSource.Error" then
            error errorRecord
        else
            error Error.Record(reason, message & " " & hint, [Detail = detail, Hint = hint]);

// build settings based on configuration variables
BuildOdbcConfig = () as record =>
    let
        Merge = (previous as record, optional caps as record, optional funcs as record, optional getInfo as record) as record =>
            let
                newCaps = if (caps <> null) then previous[SqlCapabilities] & caps else previous[SqlCapabilities],
                newFuncs = if (funcs <> null) then previous[SQLGetFunctions] & funcs else previous[SQLGetFunctions],
                newGetInfo = if (getInfo <> null) then previous[SQLGetInfo] & getInfo else previous[SQLGetInfo]
            in
                [SqlCapabilities = newCaps, SQLGetFunctions = newFuncs, SQLGetInfo = newGetInfo],
        defaultConfig = [
            SqlCapabilities = [],
            SQLGetFunctions = [],
            SQLGetInfo = []
        ],
        withLocateOrPosition =
            if (Config_UsePositionInsteadOfLocate <> null) then
                let
                    value =
                        if (Config_UsePositionInsteadOfLocate = true) then
                            ODBC[SQL_FN_STR][SQL_FN_STR_POSITION]
                        else
                            ODBC[SQL_FN_STR][SQL_FN_STR_LOCATE],
                    getInfo = [
                        SQL_STRING_FUNCTIONS = value
                    ]
                in
                    Merge(defaultConfig, null, null, getInfo)
            else
                defaultConfig,
        withParams =
            if (Config_UseParameterBindings = false) then
                let
                    caps = [
                        SupportsNumericLiterals = true,
                        SupportsStringLiterals = true,
                        SupportsOdbcDateLiterals = true,
                        SupportsOdbcTimeLiterals = true,
                        SupportsOdbcTimestampLiterals = true
                    ],
                    funcs = [
                        SQL_API_SQLBINDPARAMETER = false
                    ]
                in
                    Merge(withLocateOrPosition, caps, funcs)
            else
                withLocateOrPosition,
        withEscape =
            if (Config_StringLiteralEscapeCharacters <> null) then
                let
                    caps = [
                        StringLiteralEscapeCharacters = Config_StringLiteralEscapeCharacters
                    ]
                in
                    Merge(withParams, caps)
            else
                withParams,
        withLimitClauseKind = let caps = [
            LimitClauseKind = Config_LimitClauseKind
        ] in Merge(withEscape, caps),
        withCastOrConvert =
            if (Config_UseCastInsteadOfConvert <> null) then
                let
                    value =
                        if (Config_UseCastInsteadOfConvert = true) then
                            ODBC[SQL_FN_CVT][SQL_FN_CVT_CAST]
                        else
                            ODBC[SQL_FN_CVT][SQL_FN_CVT_CONVERT],
                    getInfo = [
                        SQL_CONVERT_FUNCTIONS = value
                    ]
                in
                    Merge(withLimitClauseKind, null, null, getInfo)
            else
                withLimitClauseKind,
        withSqlConformance =
            if (Config_SqlConformance <> null) then
                let
                    getInfo = [
                        SQL_SQL_CONFORMANCE = Config_SqlConformance
                    ]
                in
                    Merge(withCastOrConvert, null, null, getInfo)
            else
                withCastOrConvert
    in
        withSqlConformance;

//
// Load common library functions
//
Extension.LoadFunction = (name as text) =>
    let
        binary = Extension.Contents(name), asText = Text.FromBinary(binary)
    in
        Expression.Evaluate(asText, #shared);

// Diagnostics module contains multiple functions. We can take the ones we need.
Diagnostics = Extension.LoadFunction("Diagnostics.pqm");

Diagnostics.LogValue = if (EnableTraceOutput) then Diagnostics[LogValue] else (prefix, value) => value;

// OdbcConstants contains numeric constants from the ODBC header files, and a
// helper function to create bitfield values.
ODBC = Extension.LoadFunction("OdbcConstants.pqm");

// OAuthProfile contains the single developer-configured OAuth 2.0 and Entra ID
// profile (src/OAuthProfile.pqm). End users never type or select it.
OAuthProfile = Extension.LoadFunction("OAuthProfile.pqm");

// ConnectionStringKeys contains the whitelist of non-credential connection
// string keys the Advanced options field accepts (src/ConnectionStringKeys.pqm).
ConnectionStringKeys = Extension.LoadFunction("ConnectionStringKeys.pqm");
