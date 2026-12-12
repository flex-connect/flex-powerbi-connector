#Requires -Version 7.0
<#
.SYNOPSIS
    Run the Flex query through PQTest with SQL Server credentials.

.DESCRIPTION
    Builds a temporary query for the Flex extension, sets a PQTest
    credential in a temporary credential cache, runs the query, and removes the
    credential. The password is read from -Password, the user-level
    MSSQL_SA_PASSWORD environment variable, or the container's
    MSSQL_SA_PASSWORD and is never printed.

.PARAMETER Server
    SQL Server host. Default: localhost.

.PARAMETER Port
    SQL Server port. Default: 1433.

.PARAMETER Database
    Database to navigate. Default: flex_odbc_test.

.PARAMETER User
    SQL login. Default: sa.

.PARAMETER Password
    Password. If omitted, the user-level MSSQL_SA_PASSWORD or the container env
    is used.

.PARAMETER Container
    Docker container name for the password fallback. Default: sql_server_dev.

.PARAMETER Extension
    Path to the built Flex .mez. Default: build\Flex.mez.

.EXAMPLE
    ./scripts/Test-TraceConnection.ps1

.EXAMPLE
    ./scripts/Test-TraceConnection.ps1 -Database flex_odbc_test -Server 127.0.0.1
#>
[CmdletBinding()]
param(
    [string] $Server = "localhost",
    [int] $Port = 1433,
    [string] $Database = "flex_odbc_test",
    [string] $User = "sa",
    [string] $Password,
    [string] $Container = "sql_server_dev",
    [string] $Extension = (Join-Path (Split-Path -Parent $PSScriptRoot) "build\Flex.mez")
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $Extension)) {
    throw "Flex extension not found: $Extension. Run scripts/Build-Connector.ps1 first."
}

if (-not $Password) {
    $Password = [Environment]::GetEnvironmentVariable("MSSQL_SA_PASSWORD", "User")
}

if (-not $Password) {
    $Password = (docker exec $Container printenv MSSQL_SA_PASSWORD 2>$null).Trim()
}

if (-not $Password) {
    throw "No password. Pass -Password, set a user-level MSSQL_SA_PASSWORD, or make the container's MSSQL_SA_PASSWORD readable."
}

$pqtest = Join-Path (Split-Path -Parent $PSScriptRoot) "tools\sdktools\tools\PQTest.exe"
if (-not (Test-Path $pqtest)) {
    throw "PQTest.exe not found at $pqtest"
}

$tempQuery = Join-Path $env:TEMP ("flextrace-test-{0}.pq" -f $PID)
$tempCred = Join-Path $env:TEMP ("flextrace-test-cred-{0}.json" -f $PID)

try {
    @"
let
    Options = [Database = "$Database"],
    Source = Flex.Contents("$Server,$Port", Options),
    Database = Source{[Name = "$Database"]}[Data]
in
    Database
"@ | Set-Content -Path $tempQuery -Encoding utf8NoBOM

    $credential = [ordered]@{
        AuthenticationKind       = "UsernamePassword"
        AuthenticationProperties = [ordered]@{ Username = $User; Password = $Password }
        PrivacySetting           = "None"
        Permissions              = @()
    } | ConvertTo-Json -Depth 5

    $credential | & $pqtest set-credential -e $Extension -q $tempQuery -cfp $tempCred -p | Out-Host
    & $pqtest run-test -e $Extension -q $tempQuery -cfp $tempCred -p | Out-Host
    $exitCode = $LASTEXITCODE
    & $pqtest delete-credential --ALL -cfp $tempCred -p | Out-Host
    exit $exitCode
} finally {
    Remove-Item $tempQuery, $tempCred -Force -ErrorAction SilentlyContinue
}
