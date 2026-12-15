// FlexConnect: Microsoft's SqlODBC sample adapted for flex-odbc.
//
// flex-odbc reads its transport configuration (ProtocolType,
// TransportEndpoint, and TLS material) from the machine's ODBCINST.INI driver
// key, not from the connection string. The connector therefore supplies only
// the driver name and credentials; the endpoint is deployment configuration.
// "ODBC Driver 18 for SQL Server" is used only by the separate baseline
// artifact built by scripts/Build-BaselineConnector.ps1.
//
// flex-odbc now reports the ANSI capability defaults, catalog/schema metadata,
// and the ANSI identifier quote itself, so this connector does not override
// them. The connector only chooses the SQL dialect Power BI should emit
// (LIMIT/OFFSET and POSITION) and supplies credentials.
//
[Version = "0.1.0"]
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
Config_DefaultUsernamePasswordHandling = true;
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
// Server and Port are shown in the Get Data dialog and passed to flex-odbc as
// Server/Port connection-string attributes. The current flex-odbc driver reads
// the actual endpoint from the ODBCINST.INI driver key, so these values are
// forwarded for the driver (and future implementations) but do not change the
// registered endpoint by themselves. A per-connection endpoint override is a
// flex-odbc TODO (see README "Future work").
[DataSource.Kind = "FlexConnect", Publish = "FlexConnect.Publish"]
shared FlexConnect.Contents = Value.ReplaceType(FlexConnectContentsImpl, FlexConnectContentsType);

FlexConnectContentsType = type function (
    Server as (type text meta [
        Documentation.FieldCaption = "Server",
        Documentation.FieldDescription = "Sidecar host name (no scheme or port). Passed to flex-odbc as the Server attribute.",
        Documentation.SampleValues = { "127.0.0.1" }
    ]),
    Port as (type number meta [
        Documentation.FieldCaption = "Port",
        Documentation.FieldDescription = "Sidecar TLS port. Passed to flex-odbc as the Port attribute.",
        Documentation.SampleValues = { 8443 }
    ])
) as table;

FlexConnectContentsImpl = (Server as text, Port as number) =>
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
        ConnectionString =
            if ServerName = "" then
                error Error.Record("Expression.Error", "Server must not be empty.")
            else if PortNumber < 1 or PortNumber > 65535 or Number.RoundDown(PortNumber) <> PortNumber then
                error Error.Record("Expression.Error", "Port must be an integer between 1 and 65535.")
            else
                [
                    Driver = Config_DriverName,
                    Server = ServerName,
                    Port = Text.From(PortNumber)
                ],
        //
        // Handle credentials
        // Credentials are not persisted with the query and are set through a separate
        // record field - CredentialConnectionString. The base Odbc.DataSource function
        // will handle UsernamePassword authentication automatically, but it is explictly
        // handled here as an example.
        //
        Credential = Extension.CurrentCredential(),
        CredentialConnectionString =
            if Credential[AuthenticationKind]? = "UsernamePassword" then
                // set connection string parameters used for basic authentication
                [UID = Credential[Username], PWD = Credential[Password]]
            else if (Credential[AuthenticationKind]? = "Windows") then
                // set connection string parameters used for windows/kerberos authentication
                [Trusted_Connection = "Yes"]
            else
                error Error.Record("Error", "Unhandled authentication kind: " & Credential[AuthenticationKind]?),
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
        OdbcDatasource = Odbc.DataSource(
            ConnectionString,
            [
                // A logical (true/false) that sets whether to view the tables grouped by their schema names
                HierarchicalNavigation = true,
                // Allows upconversion of numeric types
                SoftNumbers = true,
                // Allow upconversion / resizing of numeric and string types
                TolerateConcatOverflow = true,
                // Enables connection pooling via the system ODBC manager
                ClientConnectionPooling = true,
                // These values should be set by previous steps
                CredentialConnectionString = CredentialConnectionString,
                SqlCapabilities = SqlCapabilities,
                SQLColumns = SQLColumns,
                SQLGetInfo = SQLGetInfo,
                SQLGetTypeInfo = SQLGetTypeInfo
            ]
        )
    in
        OdbcDatasource;

// Data Source Kind description
FlexConnect = [
    // Set the TestConnection handler to enable gateway support.
    // The TestConnection handler will invoke your data source function to
    // validate the credentials the user has provider. Ideally, this is not
    // an expensive operation to perform. By default, the dataSourcePath value
    // will be a json string containing the required parameters of your data
    // source function. These should be parsed and parsed as individual parameters
    // to the specified data source function.
    TestConnection = (dataSourcePath) =>
        let
            json = Json.Document(dataSourcePath)
        in
            { "FlexConnect.Contents", json[Server], json[Port] },
    // Set supported types of authentication
    Authentication = [
        Windows = [],
        UsernamePassword = []
    ],
    Label = "FlexConnect"
];

// Data Source UI publishing description
FlexConnect.Publish = [
    Beta = false,
    Category = "Other",
    ButtonText = { "FlexConnect", "Connect to Flex through the FlexConnect connector" },
    LearnMoreUrl = "https://github.com/flex-connect/flex-powerbi-connector",
    SupportsDirectQuery = Config_EnableDirectQuery,
    SourceImage = FlexConnect.Icons,
    SourceTypeImage = FlexConnect.Icons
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
