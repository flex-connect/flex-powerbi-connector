// flex-odbc custom connector for Power BI.
//
// Baseline: the certified StarburstPresto.pqx source (StarburstEnterprise.pq,
// version 5.4.4). This file is the deliverable connector and points at the
// flex-odbc driver.
//
// Inherited Starburst behavior that still needs flex-specific work:
// - OAuthStartLogin/GetOAuthConfig target Starburst's public-client endpoint;
//   replace with the OIDC discovery flow in flex-odbc docs.
// - SQLColumns/SQLGetInfo/AstVisitor and the lazy navigator are Trino-shaped.
// - The UI keeps Host as the parameter name for data-source-path compatibility;
//   the connection string maps it to flex-odbc's Server key. Database maps
//   directly to flex-odbc's Database key.
[Version = "1.0.0", Traits = [GatewayRequired = true]]
section Flex;

// Build profile. The checked-in defaults build the flex-odbc deliverable.
// scripts/Build-Connector.ps1 replaces BuildConnectionProfile and
// BuildDriverName for the on-demand SQL Server trace build; they are not meant
// to be edited by hand.
BuildDriverName = "flex-odbc";
BuildConnectionProfile = "flex";          // "flex" | "sqlserver" (future: "flightsql")
BuildTraceProfile = BuildConnectionProfile = "sqlserver";
BuildDisplayName = "Flex";

//Indicates the level of SQL-92 supported by the driver.
Config_SqlConformance = 8;

// Set to null to leave default behavior.
Config_UsePositionInsteadOfLocate = true; // true, false, null

// OAuth constants
PublicClientUri = "/oauth2${PUBLIC_REFERENCE}/public-client";
RedirectUri = "https://oauth.powerbi.com/views/oauthredirect.html";

// Connector types
GENERIC = "Generic"; // Generic 
AAD = "AAD"; // Secured by Microsoft AAD/Entra ID

// Shared function is the entry point that can be used in Power Query.
// The Kind is independent of the certified Starburst connector so both can
// coexist in Power BI without one shadowing the other.
[DataSource.Kind="Flex", Publish="Flex.Publish"]
shared Flex.Contents = Value.ReplaceType(FlexGenericImpl, FlexGenericType);

[DataSource.Kind="FlexAad", Publish="FlexAad.Publish"]
shared FlexAad.Contents = Value.ReplaceType(FlexAadImpl, FlexAadType);

// Authentication options shown in the credential dialog. flex-odbc infers
// Basic from UID/PWD, OAuth2 from OAuth2* keys, and Bearer from AccessToken.
Flex = [
    SupportsEncryption = not BuildTraceProfile,
    Authentication = [
        UsernamePassword = [
            Label = "Username and password"
        ]
    ] & (if BuildTraceProfile then
        [
            Windows = [
                Label = "Windows authentication"
            ]
        ]
    else
        [
            OAuth = [
                StartLogin = OAuthStartLogin,
                FinishLogin = OAuthFinishLogin,
                Refresh = OAuthRefresh,
                Logout = OAuthLogout,
                Label = "OAuth"
            ],
            Key = [
                Label = "Access Token",
                KeyLabel = "Access Token"
            ]
        ]
    ),

    // Needed for use with Power BI Service.
    TestConnection = (dataSourcePath) =>
        let
            json = Json.Document(dataSourcePath),
            Host = json[Host],
            Port = json[Port]
        in
            { "Flex.Contents", Host, Port }
];

// Define authentication options in authentication dialog.
FlexAad = [
    SupportsEncryption = not BuildTraceProfile,
    Authentication = [
        UsernamePassword = [
            Label = "Password"
        ],
        Aad = [
            AuthorizationUri = AadGetAuthorizationUri,
            Resource = AadGetResource,
            Scope = ".default",
            Label = "Entra ID"
        ],
        Key = [
            Label = "Access Token",
            KeyLabel = "Access Token"
        ]
    ],

    // Needed for use with Power BI Service.
    TestConnection = (dataSourcePath) =>
        let
            json = Json.Document(dataSourcePath),
            Host = json[Host],
            Port = json[Port]
        in
            { "FlexAad.Contents", Host, Port }
];

// Define appearance in the Get Data dialog
Flex.Publish = FlexPublish(
    BuildDisplayName,
    if BuildTraceProfile then
        "Connect through the Microsoft SQL Server ODBC driver to capture an ODBC trace"
    else
        "Connect to a data source through the flex-odbc driver"
);

// Define appearance in the Get Data dialog
FlexAad.Publish = FlexPublish(
    BuildDisplayName & " secured by Entra ID",
    "Connect to a data source through flex-odbc with Entra ID SSO"
);

FlexPublish = (typeName as text, typeTooltip as text) =>
    [
        Beta = false,
        Category = "Other",
        SupportsDirectQuery = true,

        ButtonText = { typeName, typeTooltip },

        SourceImage = Flex.Icons,
        SourceTypeImage = Flex.Icons,

        // Native query support
        NativeQueryProperties =
        [
            NavigationSteps = {
                [
                    Indices = {
                        [
                            FieldDisplayName = "Database",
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

Flex.Icons = [
    Icon16 = { Extension.Contents("Flex16.png"), Extension.Contents("Flex20.png"), Extension.Contents("Flex24.png"), Extension.Contents("Flex32.png") },
    Icon32 = { Extension.Contents("Flex32.png"), Extension.Contents("Flex40.png"), Extension.Contents("Flex48.png"), Extension.Contents("Flex64.png") }
];

// Define appearance in connect dialog.
FlexGenericType = FlexType(BuildDisplayName);

// Define appearance in connect dialog.
FlexAadType = FlexType(BuildDisplayName & " secured by Entra ID");

FlexType = (typeName as text) =>
    type function (
        Host as (type text meta [
            Documentation.FieldCaption = "Server",
            Documentation.FieldDescription = "The hostname of the flex-odbc data source.",
            Documentation.SampleValues = { "localhost" }
        ]),
        Port as (type number meta [
            Documentation.FieldCaption = "Port",
            Documentation.FieldDescription =
                if BuildTraceProfile then
                    "SQL Server TCP port. Use 1433 for the local container."
                else
                    "The port the flex-odbc sidecar is listening on.",
            Documentation.SampleValues = { if BuildTraceProfile then 1433 else 443 }
        ]),
        optional options as (type [
            optional Database = (type text meta [
                Documentation.FieldCaption = "Database",
                Documentation.FieldDescription = "Initial database. Leave empty to use the server default.",
                Documentation.SampleValues = { "tpch" },
                Documentation.DefaultValue = ""
            ]),
            optional ExtraConnectionString = (type text meta [
                Documentation.FieldCaption = "Additional connection properties",
                Documentation.FieldDescription = "Optional name=value;... pairs appended to the ODBC connection string. Driver, Server, Port, UID and PWD are controlled by the connector.",
                Documentation.SampleValues = { "Encrypt=yes" },
                Documentation.DefaultValue = ""
             ])
        ] meta [
            Documentation.FieldCaption = "Advanced options"
        ])
    )
    as table meta [
        Documentation.Name = typeName
    ];

// Generic connector implementation
FlexGenericImpl = (Host as text, Port as number, optional Options as record) as table =>
    FlexImpl(Host, Port, if Options <> null then Options else [], GENERIC);

// AAD-enabled connector implementation
FlexAadImpl = (Host as text, Port as number, optional Options as record) as table =>
    FlexImpl(Host, Port, if Options <> null then Options else [], AAD);

// Base implementation
FlexImpl = (Host as text, Port as number, Options as record, ImplType as text) as table =>
    let
        Credential = Extension.CurrentCredential(),
        AuthenticationMode = Credential[AuthenticationKind],

        // flex-odbc infers the auth family from the connection string: Basic
        // from UID/PWD, OAuth2 from OAuth2* keys, Bearer from AccessToken.
        CredentialConnectionString =
            if AuthenticationMode = "UsernamePassword" then
                [
                    UID = Credential[Username],
                    PWD = Credential[Password]
                ]
            else if AuthenticationMode = "Windows" then
                (if BuildTraceProfile then
                    [
                        Trusted_Connection = "Yes"
                    ]
                else
                    [])
            else if AuthenticationMode = "OAuth" then
                (if BuildTraceProfile then
                    []
                else
                    [
                        OAuth2AccessToken = Credential[access_token]
                    ])
            else if AuthenticationMode = "Key" then
                (if BuildTraceProfile then
                    []
                else
                    [
                        OAuth2AccessToken = Credential[Key]
                    ])
            else
                [],

        // The UI calls it Database, and flex-odbc uses the same key.
        DatabaseProperty =
            if Record.HasFields(Options, "Database")
                    and Options[Database] <> null
                    and Text.Length(Text.Trim(Options[Database])) > 0 then
                [
                    Database = Text.Trim(Options[Database])
                ]
            else
                [],

        // Extract name-value pairs from ExtraConnectionString.
        ExtraConnectionStringProperties =
            if Record.HasFields(Options, "ExtraConnectionString")
                    and Options[ExtraConnectionString] <> null
                    and Text.Length(Text.Trim(Options[ExtraConnectionString])) > 0 then
                ValidateExtraConnectionString(Options[ExtraConnectionString], ImplType)
            else
                [],

        BaseConnectionString =
            if BuildTraceProfile then
                [
                    Driver = BuildDriverName,
                    // Microsoft's SQL Server ODBC driver takes the port inside
                    // Server (Server=host,port). Unlike psqlODBC (the Senturus
                    // connector), Port is not a separate connection-string
                    // keyword; passing it separately makes DBNETLIB try the
                    // default/named-instance path and fail with 08001.
                    Server =
                        if Port = null
                                or Port = 0
                                or Text.Contains(Host, "\")
                                or Text.Contains(Host, ",") then
                            Host
                        else
                            Host & "," & Number.ToText(Port),
                    APP = "Power BI FlexTrace 1.0.0"
                ]
            else
                [
                    Driver = BuildDriverName,
                    // Production flex-odbc profile: flex-odbc accepts Server
                    // and Port as separate keywords. The SQL Server trace build
                    // uses the branch above, where the UI's Host and Port are
                    // folded into Server=host,port.
                    // For Galaxy-style hosts, keep the host part only.
                    Server = Text.Split(Host, "/"){0},
                    Port = Port
                ],

        ConnectionString =
            MergeConnectionProperties(
                ExtraConnectionStringProperties,
                BaseConnectionString & DatabaseProperty
            ),

        // Sanitized summary for connection errors. Never includes UID/PWD.
        ConnectionSummary =
            Text.Combine(
                List.RemoveNulls({
                    "Driver=" & (try ConnectionString[Driver] otherwise ""),
                    "Server=" & (try ConnectionString[Server] otherwise ""),
                    if Record.HasFields(ConnectionString, "Port") then "Port=" & Text.From(ConnectionString[Port]) else null,
                    if Record.HasFields(ConnectionString, "Database") then "Database=" & ConnectionString[Database] else null,
                    "Auth=" & AuthenticationMode
                }),
                "; "
            ),

        DefaultOptions = BuildOdbcOptions(),

        SqlCapabilities = DefaultOptions[SqlCapabilities] & [
            FractionalSecondsScale = 3,
            Sql92Translation = "PassThrough"
        ],

        SQLGetInfo = DefaultOptions[SQLGetInfo] & [
            SQL_SQL92_PREDICATES = ODBC[SQL_SP][All],
            SQL_AGGREGATE_FUNCTIONS = ODBC[SQL_AF][All]
        ],

        // SQLColumns should match SQLGetTypeInfo
        SQLColumns = (catalogName, schemaName, tableName, columnName, source) =>
            // Older drivers may return a data type declaration instead of the pure type,
            // e.g. varchar(20) vs. varchar - fix them here
            let
                FixTypeName  = (typeName) =>
                    if Text.StartsWith(typeName, "array") then
                        "array"
                    else if Text.StartsWith(typeName, "row") then
                        "row"
                    else if Text.StartsWith(typeName, "json") then
                        "json"
                    else if Text.StartsWith(typeName, "map") then
                        "map"
                    else if Text.StartsWith(typeName, "varchar") then
                        "varchar"
                    else if Text.StartsWith(typeName, "char") then
                        "char"
                    else if Text.StartsWith(typeName, "decimal") then
                        "decimal"
                    else if Text.StartsWith(typeName, "timestamp") and Text.Contains(typeName, "with time zone") then
                        "timestamp with time zone"
                    else if Text.StartsWith(typeName, "time") and Text.Contains(typeName, "with time zone") then
                        "time with time zone"
                    else if Text.StartsWith(typeName, "timestamp") then
                        "timestamp"
                    else if Text.StartsWith(typeName, "time") then
                        "time"
                    else 
                        typeName,

                #"FixedTypeNameTable" = Table.TransformColumns(source, { { "TYPE_NAME", FixTypeName } })

            in
                #"FixedTypeNameTable",

        // Transforms TOP queries into LIMIT queries.
        AstVisitor = [
            LimitClause = (skip, take) =>
                let
                    offset = if (skip <> null and skip > 0) then Text.Format("OFFSET #{0} ROWS", {skip}) else "",
                    limit = if (take <> null) then Text.Format("LIMIT #{0}", {take}) else ""
                in
                    [
                        Text = Text.Format("#{0} #{1}", {offset, limit}),
                        Location = "AfterQuerySpecification"
                    ]
        ],

        // Deliverable profile: keep the Starburst/Trino-shaped handlers and the
        // lazy navigator until the flex-odbc backend's metadata is known.
        FullOdbcOptions = [
            ClientConnectionPooling = true,
            AstVisitor = AstVisitor,
            SQLColumns = SQLColumns,
            SQLGetInfo = SQLGetInfo,
            SqlCapabilities = SqlCapabilities,
            OnError = (errorRecord) => OnOdbcError(errorRecord, ConnectionSummary),
            CredentialConnectionString = CredentialConnectionString,
            HierarchicalNavigation = true,
            HideNativeQuery = true,
            SoftNumbers = true,
            TolerateConcatOverflow = true,
            CancelQueryExplicitly = true
        ],

        // Trace profile: only the standard Power BI ODBC calls, so the Driver
        // Manager log shows the baseline a flex-odbc implementation must meet.
        TraceOdbcOptions = [
            ClientConnectionPooling = true,
            OnError = (errorRecord) => OnOdbcError(errorRecord, ConnectionSummary),
            CredentialConnectionString = CredentialConnectionString,
            HierarchicalNavigation = true,
            HideNativeQuery = true,
            SoftNumbers = true,
            TolerateConcatOverflow = true,
            CancelQueryExplicitly = true
        ],

        OdbcOptions = if BuildTraceProfile then TraceOdbcOptions else FullOdbcOptions,

        OdbcDataSource = Odbc.DataSource(ConnectionString, OdbcOptions),
        CatalogNavigation = ToCatalogNavigation(OdbcDataSource, ConnectionString, [CredentialConnectionString = CredentialConnectionString], Options),
        Result = if BuildTraceProfile then OdbcDataSource else CatalogNavigation
    in
        Result;

// Build ODBC options based on ODBC driver 
BuildOdbcOptions = () as record =>
    let
        Merge = (previous as record, optional caps as record, optional funcs as record, optional getInfo as record) as record =>
            let
                newCaps = if (caps <> null) then previous[SqlCapabilities] & caps else previous[SqlCapabilities],
                newFuncs = if (funcs <> null) then previous[SQLGetFunctions] & funcs else previous[SQLGetFunctions],
                newGetInfo = if (getInfo <> null) then previous[SQLGetInfo] & getInfo else previous[SQLGetInfo]
            in
                [ SqlCapabilities = newCaps, SQLGetFunctions = newFuncs, SQLGetInfo = newGetInfo ],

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

        withSqlConformance =
            if (Config_SqlConformance <> null) then
                let
                    getInfo = [
                        SQL_SQL_CONFORMANCE = Config_SqlConformance
                    ]
                in
                    Merge(withLocateOrPosition, null, null, getInfo)
            else
                withLocateOrPosition
    in
        withSqlConformance;

// Handles ODBC errors.
OnOdbcError = (errorRecord as record, optional connectionSummary as text) =>
    let
        ErrorMessage = try errorRecord[Message] otherwise "",
        ConnectionHostPort = try errorRecord[Detail][DataSourcePath] otherwise "",

        // flex-odbc and Starburst drivers do not necessarily populate the same
        // error fields. Both may return a list or a table; normalize to one
        // record and fall back to the original error rather than masking it
        // with a conversion error.
        OdbcErrors = try errorRecord[Detail][OdbcErrors] otherwise null,
        OdbcErrorRecord =
            if OdbcErrors is table then
                (if Table.RowCount(OdbcErrors) > 0 then Table.First(OdbcErrors) else null)
            else if OdbcErrors is list then
                (if List.Count(OdbcErrors) > 0 then OdbcErrors{0} else null)
            else
                null,
        OdbcErrorCode = if OdbcErrorRecord <> null then
            (try OdbcErrorRecord[NativeError] otherwise null)
        else
            null,
        OdbcErrorSqlState = if OdbcErrorRecord <> null then
            (try OdbcErrorRecord[SQLState] otherwise null)
        else
            null,

        IsDriverNotInstalled =
            ErrorMessage <> "" and Text.Contains(ErrorMessage, "doesn't correspond to an installed ODBC driver"),
        IsODBCUnreachable =
            OdbcErrorCode <> null and OdbcErrorCode = 1020, // ODBC server can not be reached on the given host
        IsEncryptionError =
            OdbcErrorCode <> null and (OdbcErrorCode = 1130 or OdbcErrorCode = 1160), // SSL/TLS mismatch
        IsConnectFailure =
            OdbcErrorSqlState <> null and OdbcErrorSqlState = "08001"
    in
        if IsDriverNotInstalled then
            error Error.Record("DataSource.Error", "The flex-odbc driver is not installed on the host. Please install the appropriate driver. " & ConnectionHostPort)
        else if IsEncryptionError then
            // Report error to trigger option to fallback to unencrypted connection.
            error Extension.CredentialError(Credential.EncryptionNotSupported)
        else if IsODBCUnreachable then
            error Error.Record("DataSource.Error", "Could not connect to server. Please double check your ODBC configuration. " & ConnectionHostPort)
        else if IsConnectFailure then
            error Error.Record(
                "DataSource.Error",
                "Could not connect to the database. " &
                    (if connectionSummary <> null then "[" & connectionSummary & "] " else "") &
                    ErrorMessage
            )
        else
            error errorRecord;

//
// OAuth helper functions
//
// https://docs.microsoft.com/en-us/power-query/handlingauthentication
OAuthStartLogin = (resourceUrl, state, display) =>
    let
        oauthConfig = GetOAuthConfig(resourceUrl),
        codeVerifier = Text.NewGuid() & Text.NewGuid(),
        authQuery = try Uri.Parts(oauthConfig[authUrl])[Query] otherwise [],
        extraQuery = Record.RemoveFields(
            [
                client_id = oauthConfig[publicClientId],
                state = state,
                scope = CombineAsText(oauthConfig[scopes]),
                response_type = "code",
                code_challenge_method = "S256",
                code_challenge = CreateSha256Hash(codeVerifier),
                redirect_uri = RedirectUri
            ],
            Record.FieldNames(authQuery),
            MissingField.Ignore
        ),
        authorizeUrl =
            oauthConfig[authUrl]
            & (if Record.FieldCount(authQuery) = 0 then "?" else "&")
            & Uri.BuildQueryString(extraQuery)
    in
        [
            LoginUri = authorizeUrl,
            CallbackUri = RedirectUri,
            WindowWidth = 1024,
            WindowHeight = 720,
            Context = [ResourceUrl = resourceUrl, CodeVerifier = codeVerifier]
        ];

OAuthFinishLogin = (context, callbackUri, state) =>
    let
        parts = Uri.Parts(callbackUri)[Query],
        result =
            if (Record.HasFields(parts, {"error", "error_description"})) then
                error Error.Record(parts[error], parts[error_description], parts)
            else
                OAuthGetToken(
                    context[ResourceUrl],
                    parts[code],
                    "authorization_code",
                    context[CodeVerifier]
                )
    in
        result;

OAuthRefresh = (resourceUrl, refresh_token) =>
    OAuthGetToken(
        resourceUrl,
        refresh_token,
        "refresh_token"
    );

OAuthLogout = (clientApplication, resourceUrl, accessToken) =>
    let
        oauthConfig = GetOAuthConfig(resourceUrl),
        logoutUrl = oauthConfig[logoutUrl]
    in
        logoutUrl;

OAuthGetToken = (resourceUrl, code, grant_type, optional verifier) as record =>
    let
        oauthConfig = GetOAuthConfig(resourceUrl),
        codeVerifier =
            if (verifier <> null) then
                [
                    code_verifier = verifier
                ]
            else
                [],
        codeParameter =
            if (grant_type = "authorization_code") then
                [
                    code = code
                ]
            else
                [
                    refresh_token = code
                ],
        tokenQuery = try Uri.Parts(oauthConfig[tokenUrl])[Query] otherwise [],
        content = Record.RemoveFields(
            codeVerifier
            & codeParameter
            & [
                client_id = oauthConfig[publicClientId],
                grant_type = grant_type,
                redirect_uri = RedirectUri
            ],
            Record.FieldNames(tokenQuery),
            MissingField.Ignore
        ),
        response =
                Web.Contents(
                    oauthConfig[tokenUrl],
                    [
                        Content = Text.ToBinary(Uri.BuildQueryString(content)),
                        Headers = [
                            #"Content-type" = "application/x-www-form-urlencoded",
                            #"Accept" = "application/json"
                        ],
                        ManualStatusHandling = {}
                    ]
                ),
        doc = Json.Document(response)
    in
        // check for error in response
        if (doc[error]? <> null) then
            error
                Error.Record(
                    doc[error],
                    doc[error_description],
                    doc[message]?
                )
        else
            doc;

//
// Aad helper functions
//
AadGetAuthorizationUri = (resourceUrl as text) as text =>
   let 
        oauthConfig = GetOAuthConfig(resourceUrl),
        tentantId = Text.Split(oauthConfig[authUrl], "/"){3},
        authorizationUri = "https://login.microsoftonline.com/" & tentantId & "/oauth2/authorize"
    in
        authorizationUri;

AadGetResource = (resourceUrl as text) as text =>
    let
        oauthConfig = GetOAuthConfig(resourceUrl),
        isEntraScope = (url as text, schema as text) as logical => 
            Text.StartsWith(url, schema) and Text.Contains(Text.Middle(url, Text.Length(schema)), "/"),
        getAppIdUrl = (url as text, schema as text) as text => 
            Text.Middle(url, 0, Text.Length(schema) + Text.PositionOf(Text.Middle(url, Text.Length(schema)), "/")),
        sortedScopes = List.Sort(oauthConfig[scopes]),
        appIdUrls = List.Transform(
            sortedScopes, 
            each 
                if isEntraScope(_, "https://") then getAppIdUrl(_, "https://") 
                else if isEntraScope(_, "http://") then getAppIdUrl(_, "http://") 
                else if isEntraScope(_, "api://") then getAppIdUrl(_, "api://") 
                else ""
        ),
        filteredUrls = List.Select(appIdUrls, each _ <> "")
    in
        if List.IsEmpty(filteredUrls) then 
            error "Could not find Application ID URI from returned scope list."
        else 
            filteredUrls{0};

//
// Navigation table functions
//
ToCatalogNavigation = (odbcDataSource as table, connectionString as any, connectionOptions as record, options as record) as table =>
    let 
        catalogRecords = Table.TransformRows(odbcDataSource, 
            each [
                Name = _[Name], 
                // Create schema navigation for each catalog entry
                Data = ToSchemaNavigation(odbcDataSource, connectionString, connectionOptions, _[Name]), 
                Kind = "Database",
                IsLeaf = false,
                NativeData = _[Data]
            ]
        ),
        catalogTable = Table.FromRecords(catalogRecords, {"Name", "Data", "Kind", "IsLeaf", "NativeData"}),

        // Filter the catalog table by the Database option.
        // If the Database option is not defined, return all catalogs.
        filteredCatalogTable =
            if Record.HasFields(options, "Database") 
                    and options[Database] <> null 
                    and Text.Length(Text.Trim(options[Database])) > 0 then
                Table.SelectRows(catalogTable, each [Name] = options[Database])
            else
                catalogTable
    in 
        // Raise an error if the Database filter matched nothing.
        // Make the empty result explicit.
        if Record.HasFields(options, "Database") 
                and options[Database] <> null 
                and Text.Length(Text.Trim(options[Database])) > 0 
                and Table.IsEmpty(filteredCatalogTable) then
            error Error.Record("DataSource.Error", "No database found matching the specified name '" & options[Database] & "'.")
        else
            ToNavigation(filteredCatalogTable);

ToSchemaNavigation = (sourceTable as table, connectionString as any, connectionOptions as record, catalogName as text) as table =>
    let 
        queryTable = Odbc.Query(
            connectionString,  
            "SELECT schema_name FROM """ & Text.Replace(catalogName, """", """""") 
                & """.""information_schema"".""schemata"" WHERE schema_name <> 'information_schema'",
            connectionOptions
        ),
        schemaRecords = Table.TransformRows(queryTable, 
            each [
                Name = _[schema_name], 
                Data = ToTableNavigation(sourceTable, connectionString, connectionOptions, catalogName, _[schema_name]), 
                Kind = "Schema",
                IsLeaf = false
            ]
        ),
        schemaTable = Table.FromRecords(schemaRecords, {"Name", "Data", "Kind", "IsLeaf"}),
        navigationTable = ToNavigation(schemaTable)
    in 
        navigationTable;

ToTableNavigation = (sourceTable as table, connectionString as any, connectionOptions as record, catalogName as text, schemaName as text) as table =>
    let 
        queryTable = Odbc.Query(
            connectionString, 
            "SELECT table_name FROM """ & Text.Replace(catalogName, """", """""")
                & """.""information_schema"".""tables"" WHERE table_schema = '" & Text.Replace(schemaName, "'", "''") & "'",
            connectionOptions
        ),
        tableRecords = Table.TransformRows(queryTable, 
            each [
                Name = _[table_name], 
                Data = sourceTable{[Name=catalogName,Kind="Database"]}[Data]{[Name=schemaName,Kind="Schema"]}[Data]{[Name=_[table_name],Kind="Table"]}[Data],
                Kind = "Table",
                IsLeaf = true
            ]
        ),
        tableTable = Table.FromRecords(tableRecords, {"Name", "Data", "Kind", "IsLeaf"}),
        navigationTable = ToNavigation(tableTable)
    in 
        navigationTable;

ToNavigation = (dataTable as table) as table =>
    let
        originalTableType = Value.Type(dataTable),
        newTableType = Type.AddTableKey(originalTableType, {"Name", "Kind"}, true) meta 
        [
            NavigationTable.NameColumn = "Name",
            NavigationTable.DataColumn = "Data",
            NavigationTable.ItemKindColumn = "Kind",
            Preview.DelayColumn = "Kind",
            NavigationTable.IsLeafColumn = "IsLeaf"
        ],
        navigationTable = Value.ReplaceType(dataTable, newTableType)
    in
        navigationTable;

//
// Util functions
//
// Gets OAuth parameters from the data source.
// TODO: this still calls the Starburst public-client endpoint; replace it
// with the standard OIDC discovery flow documented in flex-odbc.
GetOAuthConfig = (resourceUrl as text) as record =>
    let
        // host may suffixed with /public-reference
        hostParts = Text.Split(Json.Document(resourceUrl)[Host], "/"),
        host = hostParts{0},
        publicReference = if (List.Count(hostParts) = 2) then "/" & hostParts{1} else "",
        port = Text.From(Json.Document(resourceUrl)[Port]),
        baseUrl = "https://" & host & ":" & port,
        oauthUrl = baseUrl & Text.Replace(PublicClientUri, "${PUBLIC_REFERENCE}", publicReference),
        oauthConfig = GetData(oauthUrl)
    in
        oauthConfig;

// Sends a GET request and get Json response as a record
GetData = (url as text) =>
    let
        data =
            Json.Document(
                Web.Contents(
                    url,
                    [
                        Headers = [
                            Accept = "application/json"
                    ]
                ])
            )
    in
        data;

// Create SHA256 hash code in URL ready format 
CreateSha256Hash = (codeVerifier as text) as text =>
    let
        hash = Crypto.CreateHash(CryptoAlgorithm.SHA256, Text.ToBinary(codeVerifier)),
        base64Text = Binary.ToText(hash, BinaryEncoding.Base64),
        base64TextTrimmed = Text.TrimEnd(base64Text, "="),
        base64Url = Text.Replace(Text.Replace(base64TextTrimmed, "+", "-"), "/", "_")
    in
        base64Url;

// Combine items as text
CombineAsText = (items as list, optional separator as nullable text) as text =>
    let
        asText = List.Transform(items, each "" & _),
        scopeString = Text.Combine(asText, " ")
    in
        scopeString;

// Parse connection string like "catalog=tpch;roles={system=public;postgres=admin};ssl=1",
ParseConnectionString = (connString as text) as record =>
    let
        // Split connection and trim off escape chars {}
        tokens = List.Generate(
            // initial
            // i: index of char, q: within {} or not, buf: buffer of a name-value pair, val: emitted name-value pair
            () => [i = 0, q = false, buf = Text.At(connString, 0), val = null],
            // condition
            each _[i] < Text.Length(connString),
            // next
            each
                let
                    i = _[i],
                    q = _[q],
                    buf = _[buf],
                    val = _[val],
                    // move to next char
                    i1 = i + 1,
                    c = Text.At(connString, i1),
                    // flip state flag q
                    q1 = if not q and c = "{" then true else if q and c = "}" then false else q,
                    // skip separator (;) and reset buffer, otherwise append to buffer
                    buf1 = if not q and c = ";" then "" else buf & c,
                    // a separator (;) or end of string, emit buffer to val, otherwise emit null
                    val1 = if not q and c = ";" then buf else if i1 = Text.Length(connString) - 1 then buf1 else null
                in
                    [i = i1, q = q1, buf = buf1, val = val1]
        ),

        // get emitted nv pair strings from tokens, and convert to list of nv pair records
        // remove {} from values as needed
        nvRecords = List.Transform(
            // split by =
            List.Transform(
                // remove nulls
                List.Select(
                // select val only
                List.Transform(tokens, each _[val]), each _ <> null and Text.Length(Text.Trim(_)) > 0),
                each 
                [
                    n = Text.Trim(Text.Middle(_, 0, Text.PositionOf(_, "="))),
                    v = Text.Trim(Text.Middle(_, Text.PositionOf(_, "=") + 1))
                ]
            ),
            each 
            [
                n = _[n],
                v = if Text.At(_[v], 0) = "{" then Text.Middle(_[v], 1, Text.Length(_[v]) - 2) else _[v]
            ]
        ),

        // convert records to a table with two columns, Name and Value
        nvTable = Table.RenameColumns(
            // convert to a table
            if List.Count(nvRecords) = 0 then
                // make an empty table
                Table.SelectRows(Table.FromRecords({[n = null, v = null]}), each _[n] <> null)
            else
                // transform list into a table
                Table.FromRecords(nvRecords),
            {{"n", "Name"}, {"v", "Value"}}
        )
    in
        // return a record
        Record.FromTable(nvTable);

// Concatenate properties in name=value;name2=value2 format 
FormatConnectionString = (rec as record) as text =>
    if Record.FieldCount(rec) > 0 then 
        let 
            str = List.Accumulate(
                Table.ToRecords(Record.ToTable(rec)), 
                "", 
                (str, current) => str & current[Name] & "=" & current[Value] & ";"
            )
        in
            Text.Middle(str, 0, Text.Length(str) - 1)
    else 
        "";

// Case-insensitive connection property merge
// MergeConnectionProperties([a = 1, b = 2], [A = "a"]) => [b = 2, A = "a"]
MergeConnectionProperties = (rec1 as record, rec2 as record) =>
    let 
        // get normalized name (lower case) to original name map
        getNameMap = (rec as record) as record => 
            Record.FromList(
                Record.FieldNames(rec), 
                List.Transform(
                    Record.FieldNames(rec),
                    each Text.Lower(_)
                )
            ),

        // normalize field name (lower case)
        normalizeFieldNames = (rec as record) =>
            Record.RenameFields(
                rec,
                List.Transform(
                    Record.FieldNames(rec),
                    each {_, Text.Lower(_)}
                )
            ),

        // rename field names using original names
        ret = Record.RenameFields(
            // normalize field names then merge
            normalizeFieldNames(rec1) & normalizeFieldNames(rec2),
            List.Transform(
                Table.ToRecords(
                    Record.ToTable(
                        getNameMap(rec1) & getNameMap(rec2)
                    )
                ),
                each {_[Name], _[Value]}
            )
        )
    in
        ret;

// Only whitelisted properties can be specified via extraConnectionString
// Extra properties are passed through to flex-odbc, but the connector owns the
// keys that define the endpoint and the credential. The driver's own parser
// decides which remaining keys it understands.
ValidateExtraConnectionString = (extraConnectionString as text, implType as text) as record =>
    let
        properties = ParseConnectionString(Text.Trim(extraConnectionString)),
        forbidden = {
            "driver", "dsn", "filedsn",
            "server", "port", "database",
            "uid", "user", "pwd", "password",
            "authentication",
            "accesstoken", "apikey", "apikeyname",
            "oauth2accesstoken", "oauth2refreshtoken", "oauth2clientsecret"
        },
        names = Record.FieldNames(properties),
        invalid = List.Select(names, each List.Contains(forbidden, Text.Lower(_)))
    in
        if List.IsEmpty(invalid) then
            properties
        else
            error Error.Record(
                "Expression.Error",
                "These connection properties are controlled by the connector or the credential dialog and cannot be set in ExtraConnectionString: "
                    & Text.Combine(invalid, ", ") & "."
            );

// Loads functions from another project file.
Extension.LoadFunction = (name as text) =>
    let
        binary = Extension.Contents(name),
        asText = Text.FromBinary(binary)
    in
        Expression.Evaluate(asText, #shared);

ODBC = Extension.LoadFunction("OdbcConstants.pqm");
Odbc.Flags = ODBC[Flags];
