#Requires -Version 7.0
<#
.SYNOPSIS
    Build and install the FlexConnect Power BI connector.

.DESCRIPTION
    Single connector source, src/FlexConnect.pq, adapted from Microsoft's
    SqlODBC sample:
    https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC

    The connector uses the driver configured in src/FlexConnect.pq (flex-odbc;
    ODBC Driver 18 belongs to the separate baseline artifact), reports
    DirectQuery support, and is packaged as FlexConnect.pqx. Every build
    installs automatically to the Power BI custom connectors folder.

.PARAMETER OutputName
    Package base name. Default: FlexConnect.

.PARAMETER Version
    Version string written into the manifest. Default: 1.0.0.

.PARAMETER Destination
    Optional custom install folder. Defaults to the Power BI known Documents
    folder: <Documents>\Microsoft Power BI Desktop\Custom Connectors.

.EXAMPLE
    ./scripts/Build-Connector.ps1

.EXAMPLE
    ./scripts/Build-Connector.ps1 -OutputName FlexConnect -Destination C:\temp\connectors
#>
[CmdletBinding()]
param(
    [string] $OutputName = "FlexConnect",
    [string] $Version = "1.0.0",
    [string] $Destination
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$buildRoot = Join-Path $repoRoot "build"
$sourceDir = Join-Path $repoRoot "src"
$entryPoint = "FlexConnect.pq"

function Find-MakePqx {
    param([string] $RepoRoot)

    $candidates = @(
        (Join-Path $RepoRoot "tools\sdktools\tools\MakePQX.exe")
    )

    $vscode = Join-Path $env:USERPROFILE ".vscode\extensions"
    if (Test-Path $vscode) {
        $candidates += Get-ChildItem $vscode -Directory -Filter "powerquery.vscode-powerquery-sdk-*" |
            ForEach-Object {
                Get-ChildItem $_.FullName -Recurse -File -Filter "MakePQX.exe" -ErrorAction SilentlyContinue |
                    Select-Object -ExpandProperty FullName
            }
    }

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) { return $candidate }
    }

    throw @"
MakePQX.exe not found.

Install the Power Query SDK extension in VS Code, or download the SDK tools:
  nuget install Microsoft.PowerQuery.SdkTools -OutputDirectory tools\nuget
and point tools\sdktools at the extracted package, or build once from VS Code
so the extension downloads its tools.
"@
}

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

function Install-Package {
    param(
        [string] $PqxPath,
        [string] $Destination
    )

    $targetDir = if ($Destination) {
        $Destination
    } else {
        Get-CustomConnectorsFolder
    }

    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    $target = Join-Path $targetDir (Split-Path -Leaf $PqxPath)
    Copy-Item -Path $PqxPath -Destination $target -Force
    Write-Host ("Installed {0}" -f $target) -ForegroundColor Green
    Write-Host "Get Data > Other > FlexConnect (Custom)"
}

$makePqx = Find-MakePqx -RepoRoot $repoRoot
Write-Host "MakePQX: $makePqx"

if (-not (Test-Path (Join-Path $sourceDir $entryPoint))) {
    throw "Entry point not found: $(Join-Path $sourceDir $entryPoint)"
}

$stageDir = Join-Path $buildRoot $OutputName
$mezPath = Join-Path $buildRoot "$OutputName.mez"
$pqxPath = Join-Path $buildRoot "$OutputName.pqx"

Write-Host ""
Write-Host "=== $OutputName ===" -ForegroundColor Cyan
Write-Host "Source : $sourceDir"

if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
Remove-Item $mezPath, $pqxPath -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null

# Stage the connector source as the package entry point.
Copy-Item (Join-Path $sourceDir $entryPoint) (Join-Path $stageDir "FlexConnect.pq")

# Stage the icons and PowerShell Query modules the connector loads.
Get-ChildItem $sourceDir -File |
    Where-Object { $_.Name -like "FlexConnect*.png" -or $_.Extension -eq ".pqm" } |
    Copy-Item -Destination $stageDir

# Optional resource file; labels are hardcoded in FlexConnect.pq, so this is
# included only if present.
$resourceFile = Join-Path $sourceDir "resources.resx"
if (Test-Path $resourceFile) {
    Copy-Item $resourceFile $stageDir
}

$pqFile = Join-Path $stageDir "FlexConnect.pq"
$text = Get-Content $pqFile -Raw
$text = $text -replace '\[Version = "[^"]+"', "[Version = `"$Version`""
Set-Content -Path $pqFile -Value $text -Encoding utf8NoBOM

# Root-level zip entries, which is what Power BI expects inside a .mez.
Compress-Archive -Path (Join-Path $stageDir "*") -DestinationPath $mezPath -CompressionLevel Optimal -Force

& $makePqx pack --mez $mezPath --target $pqxPath
if ($LASTEXITCODE -ne 0) {
    throw "MakePQX pack failed with exit code $LASTEXITCODE"
}
if (-not (Test-Path $pqxPath)) {
    throw "MakePQX did not produce $pqxPath"
}

$item = Get-Item $pqxPath
Write-Host ("Built {0} ({1:N0} bytes)" -f $item.FullName, $item.Length) -ForegroundColor Green

Install-Package -PqxPath $pqxPath -Destination $Destination

Write-Host ""
Write-Host "The package is unsigned. Power BI Desktop must be set to allow any extension."
Write-Host "  File > Options and settings > Options > Security > Data Extensions"
Write-Host "  = (Not recommended) Allow any extension to load without validation or warning"
