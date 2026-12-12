#Requires -Version 7.0
<#
.SYNOPSIS
    Build and install the Flex Power BI connector.

.DESCRIPTION
    Single connector source, src/FlexSample.pq, adapted from Microsoft's
    SqlODBC sample:
    https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC

    The connector uses the installed SQL Server ODBC driver ("SQL Server"),
    reports DirectQuery support, and is packaged as Flex.pqx. Every build
    installs automatically to the Power BI custom connectors folder.

.PARAMETER OutputName
    Package base name. Default: Flex.

.PARAMETER Version
    Version string written into the manifest. Default: 1.0.0.

.PARAMETER Destination
    Optional custom install folder. Defaults to the Power BI known Documents
    folder: <Documents>\Microsoft Power BI Desktop\Custom Connectors.

.EXAMPLE
    ./scripts/Build-Connector.ps1

.EXAMPLE
    ./scripts/Build-Connector.ps1 -OutputName Flex -Destination C:\temp\connectors
#>
[CmdletBinding()]
param(
    [string] $OutputName = "Flex",
    [string] $Version = "1.0.0",
    [string] $Destination
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$buildRoot = Join-Path $repoRoot "build"
$sourceDir = Join-Path $repoRoot "src"
$entryPoint = "FlexSample.pq"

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

function Install-Package {
    param(
        [string] $PqxPath,
        [string] $Destination
    )

    $targetDir = if ($Destination) {
        $Destination
    } else {
        $documents = [Environment]::GetFolderPath("MyDocuments")
        Join-Path $documents "Microsoft Power BI Desktop\Custom Connectors"
    }

    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    $target = Join-Path $targetDir (Split-Path -Leaf $PqxPath)
    Copy-Item -Path $PqxPath -Destination $target -Force
    Write-Host ("Installed {0}" -f $target) -ForegroundColor Green
    Write-Host "Get Data > Other > $([IO.Path]::GetFileNameWithoutExtension($PqxPath)) (Custom)"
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

# The sample's entry point is FlexSample.pq; package it as Flex.pq.
Copy-Item (Join-Path $sourceDir $entryPoint) (Join-Path $stageDir "Flex.pq")

# Stage the icons and PowerShell Query modules the connector loads.
Get-ChildItem $sourceDir -File |
    Where-Object { $_.Name -like "Flex*.png" -or $_.Extension -eq ".pqm" } |
    Copy-Item -Destination $stageDir

# Optional resource file; labels are hardcoded in FlexSample.pq, so this is
# included only if present.
$resourceFile = Join-Path $sourceDir "resources.resx"
if (Test-Path $resourceFile) {
    Copy-Item $resourceFile $stageDir
}

$pqFile = Join-Path $stageDir "Flex.pq"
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
