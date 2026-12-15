#Requires -Version 7.0
<#
.SYNOPSIS
    Build Microsoft's SqlODBC sample as a frozen baseline connector.

.DESCRIPTION
    Downloads the exact SqlODBC sample files from a pinned commit of
    microsoft/DataConnectors, verifies each file's SHA-256, changes
    Config_DriverName, adds the local dev certificate trust keyword by default,
    and packages build/SqlODBCBaseline.mez.

    The baseline exists to capture the ODBC Driver Manager trace that Power BI
    produces with Microsoft's reference ODBC connector. It is a dev/test
    artifact: do not ship it, and do not use it as production code.

    FlexConnect.pqx is never touched. Pass -Install to copy the .mez into the
    Power BI custom connectors folder; the default is build-only.

.PARAMETER DriverName
    ODBC driver the baseline connects with.
    Default: "ODBC Driver 18 for SQL Server".

.PARAMETER OutputName
    Package base name. Default: SqlODBCBaseline.

.PARAMETER Install
    Copy the built .mez to the Power BI custom connectors folder.

.PARAMETER TrustServerCertificate
    Add TrustServerCertificate=yes to the staged baseline connection string.
    Default: true, for the local dev container's self-signed certificate.
    Pass -TrustServerCertificate:$false to omit it.

.PARAMETER Destination
    Override the install folder.

.PARAMETER CacheDir
    Download cache. Default: build/upstream/DataConnectors/<commit>/...

.EXAMPLE
    ./scripts/Build-BaselineConnector.ps1

.EXAMPLE
    ./scripts/Build-BaselineConnector.ps1 -Install
#>
[CmdletBinding()]
param(
    [string] $DriverName = "ODBC Driver 18 for SQL Server",
    [string] $OutputName = "SqlODBCBaseline",
    [switch] $Install,
    [bool] $TrustServerCertificate = $true,
    [string] $Destination,
    [string] $CacheDir
)

$ErrorActionPreference = "Stop"

# Pinned upstream source. Never build the baseline from master: a moving
# baseline makes previously captured SQL.LOG files incomparable.
$UpstreamCommit = "1051aa37746e364d1d7fdf7a9380ca3204f385b2" # 2024-05-16, "update SqlODBC"
$UpstreamPath = "samples/ODBC/SqlODBC"
$UpstreamUrlBase = "https://raw.githubusercontent.com/microsoft/DataConnectors/$UpstreamCommit/$UpstreamPath"

# SHA-256 of each pinned file at $UpstreamCommit.
$FileHashes = [ordered]@{
    "Diagnostics.pqm"   = "4D65D66FB9D26471A4F3EDBF356BD21A0589AF621C43328AEC4D4F294AF48A98"
    "OdbcConstants.pqm" = "4148187601E4FF0F776915A08C731586460F3B41C517C57399E3632A2FE24F75"
    "SqlODBC.pq"        = "F86B7C4ACD946EA7A588091831C84692DC1B81E57CBCBA1A28A7F47DAA825A1E"
    "resources.resx"    = "41C950A33B1B601C5015EE6A0D96872A39A311E775538259ABFF22A100BE35A7"
    "SqlODBC16.png"     = "8CEB023B70B0465B994F38B5E84B9AB5D55A721DB2CC95079B2444CE7ECFEEDD"
    "SqlODBC20.png"     = "3A227D0AC7C4809483E0CBB4D221E46C193A96E72978F289762943D6A8C4D2EE"
    "SqlODBC24.png"     = "DCD88CAA2E7648E38A738CAFC49363DB5D1219637B3E4C380E9AAF26A402EFBA"
    "SqlODBC32.png"     = "B7EB8EB5DCA4F0ADD96ACA1A359824FD49A19EBE805C81FA911FE252B1D40279"
    "SqlODBC40.png"     = "BC0F832D8376BD7AC747DD6CCEC17A2A014767B73A989485ED1298C1BD739FA6"
    "SqlODBC48.png"     = "5210854A53575CFDE0F9941C5A3C8C068EE1CFACB65678E583BD1C1CEEE29ECC"
    "SqlODBC64.png"     = "CAF9A1BE6C3FE7B395A4900B134AA1B521A5F8E7C3D5AA151FF4F6F04C1F0C6D"
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$buildRoot = Join-Path $repoRoot "build"
$cache = if ($CacheDir) {
    $CacheDir
} else {
    Join-Path $buildRoot "upstream\DataConnectors\$UpstreamCommit\samples\ODBC\SqlODBC"
}
$stageDir = Join-Path $buildRoot $OutputName
$mezPath = Join-Path $buildRoot "$OutputName.mez"

function Get-CustomConnectorsFolder {
    # Power BI Desktop looks in "<Documents>\Power BI Desktop\Custom
    # Connectors" first and only falls back to the legacy
    # "<Documents>\Microsoft Power BI Desktop\Custom Connectors" when the
    # first folder does not exist. If both exist, the first one wins and the
    # legacy folder is ignored.
    $documents = [Environment]::GetFolderPath("MyDocuments")
    $preferred = Join-Path $documents "Power BI Desktop\Custom Connectors"
    $legacy = Join-Path $documents "Microsoft Power BI Desktop\Custom Connectors"
    if (Test-Path $preferred) { return $preferred }
    return $legacy
}

function Get-PinnedFile {
    param(
        [string] $Name,
        [string] $Hash
    )

    $path = Join-Path $cache $Name
    $uri = "$UpstreamUrlBase/$Name"

    if (Test-Path $path) {
        $actual = (Get-FileHash -Path $path -Algorithm SHA256).Hash
        if ($actual -eq $Hash) { return $path }
        Write-Host ("  cache hash mismatch for {0}; downloading again" -f $Name) -ForegroundColor Yellow
    }

    Write-Host ("  download {0}" -f $Name)
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $path

    $actual = (Get-FileHash -Path $path -Algorithm SHA256).Hash
    if ($actual -ne $Hash) {
        throw "SHA-256 mismatch for ${Name}: expected $Hash, got $actual"
    }
    return $path
}

Write-Host ""
Write-Host "=== $OutputName ===" -ForegroundColor Cyan
Write-Host "Upstream : microsoft/DataConnectors@$UpstreamCommit"
Write-Host "Path     : $UpstreamPath"
Write-Host "Driver   : $DriverName"
Write-Host ""

New-Item -ItemType Directory -Force -Path $cache | Out-Null
$sources = @{}
foreach ($entry in $FileHashes.GetEnumerator()) {
    $sources[$entry.Key] = Get-PinnedFile -Name $entry.Key -Hash $entry.Value
    Write-Host ("  verified {0}" -f $entry.Key) -ForegroundColor DarkGray
}

if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
Remove-Item $mezPath -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null

# Copy everything except the connector definition, then apply the allowed
# deltas: the driver name and, by default, the local dev certificate trust.
# Everything else stays exactly upstream.
foreach ($name in $FileHashes.Keys) {
    if ($name -ne "SqlODBC.pq") {
        Copy-Item -Path $sources[$name] -Destination (Join-Path $stageDir $name)
    }
}

$pq = Get-Content -Path $sources["SqlODBC.pq"] -Raw
$literal = 'Config_DriverName = "SQL Server Native Client 11.0";'
$literalCount = ([regex]::Matches($pq, [regex]::Escape($literal))).Count
if ($literalCount -ne 1) {
    throw "Expected exactly one driver-name literal in SqlODBC.pq; found $literalCount. Upstream layout changed?"
}
$replacement = 'Config_DriverName = "{0}";' -f $DriverName
$pq = $pq.Replace($literal, $replacement)

if ($TrustServerCertificate) {
    # The baseline runs against the local SQL Server container, whose
    # self-signed certificate Driver 18 rejects by default. Keep TLS and skip
    # certificate validation in this dev/test artifact only.
    $pattern = '([ \t]*)ApplicationIntent = "ReadOnly",(\r?\n)'
    $certCount = ([regex]::Matches($pq, $pattern)).Count
    if ($certCount -ne 1) {
        throw "Expected exactly one ApplicationIntent line in SqlODBC.pq; found $certCount. Upstream layout changed?"
    }
    $pq = [regex]::Replace(
        $pq,
        $pattern,
        '$1ApplicationIntent = "ReadOnly",$2$1TrustServerCertificate = "yes",$2'
    )
}

Set-Content -Path (Join-Path $stageDir "SqlODBC.pq") -Value $pq -Encoding utf8NoBOM -NoNewline

# Root-level zip entries, which is what Power BI expects inside a .mez.
Compress-Archive -Path (Join-Path $stageDir "*") -DestinationPath $mezPath -CompressionLevel Optimal -Force

$item = Get-Item $mezPath
Write-Host ""
Write-Host ("Built {0} ({1:N0} bytes)" -f $item.FullName, $item.Length) -ForegroundColor Green
Write-Host "The baseline is an unsigned dev/test artifact; Power BI must allow any extension." -ForegroundColor Yellow
Write-Host "Remove it from the custom connectors folder before shipping or using production data."

$driver = Get-OdbcDriver | Where-Object { $_.Name -eq $DriverName -and $_.Platform -eq "64-bit" }
if (-not $driver) {
    Write-Warning "ODBC driver '$DriverName' (64-bit) is not registered on this machine."
}

if ($Install) {
    $targetDir = if ($Destination) {
        $Destination
    } else {
        Get-CustomConnectorsFolder
    }
    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    $target = Join-Path $targetDir (Split-Path -Leaf $mezPath)
    Copy-Item -Path $mezPath -Destination $target -Force
    Write-Host ("Installed {0}" -f $target) -ForegroundColor Green
    Write-Host "Get Data > Other > SqlODBC Sample (Custom)"
} else {
    Write-Host ""
    Write-Host "Not installed. Add -Install to copy the baseline into the Power BI custom connectors folder."
}
