#Requires -Version 7.0
<#
.SYNOPSIS
    Analyze an ODBC Driver Manager trace captured with the Flex trace build.

.DESCRIPTION
    Parses the DM trace and reports:
      - entry points and call counts
      - return codes, including error exits
      - DIAG messages and SQLSTATEs
      - SQLGetInfo items requested
      - distinct SQL text passed to SQLPrepareW / SQLExecDirectW

    Use this after a Flex Trace session to see which ODBC calls Power BI makes
    and where the driver is expected to succeed. The trace and the report can
    contain SQL text and metadata; treat both as sensitive.

.PARAMETER TraceFile
    Trace file to analyze. Defaults to the newest
    %TEMP%\flex-odbc-dm-trace-*.log file.

.PARAMETER Top
    Number of rows to show in each section. Default: 40.

.PARAMETER OutputPath
    Optional path for a UTF-8 report file. The report is also printed.

.EXAMPLE
    ./scripts/Analyze-Trace.ps1
    ./scripts/Analyze-Trace.ps1 -TraceFile "$env:TEMP\flex-odbc-dm-trace-20261211-192948.log"
    ./scripts/Analyze-Trace.ps1 -Top 100 -OutputPath .\traces\analysis.txt
#>
[CmdletBinding()]
param(
    [string] $TraceFile,
    [int] $Top = 40,
    [string] $OutputPath
)

$ErrorActionPreference = "Stop"

if (-not $TraceFile) {
    $TraceFile = Get-ChildItem $env:TEMP -File -Filter "flex-odbc-dm-trace-*.log" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}

if (-not $TraceFile -or -not (Test-Path $TraceFile)) {
    throw "No trace file found. Pass -TraceFile <path>, or run scripts/Enable-Trace.ps1 and capture a session first."
}

$calls = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)
$returns = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)
$errorExits = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)
$info = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)
$sql = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
$diag = [System.Collections.Generic.List[string]]::new()

function Add-Count {
    param($Dictionary, [string] $Key)
    if ($Dictionary.ContainsKey($Key)) { $Dictionary[$Key]++ } else { $Dictionary[$Key] = 1 }
}

$lineCount = 0
$currentFunction = ""
$currentIsSql = $false
$currentIsInfo = $false

try {
    $stream = [System.IO.File]::Open(
        $TraceFile,
        [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Read,
        [System.IO.FileShare]::ReadWrite
    )
    $reader = [System.IO.StreamReader]::new($stream)
} catch {
    throw "Cannot read '$TraceFile'. It is probably still open by Power BI Desktop's ODBC driver. Close Power BI Desktop completely and try again. $($_.Exception.Message)"
}

try {
    while ($null -ne ($line = $reader.ReadLine())) {
        $lineCount++

        if ($line -match 'ENTER\s+(SQL[A-Za-z0-9_]+)') {
            $fn = $Matches[1]
            Add-Count $calls $fn
            $currentFunction = $fn
            $currentIsSql = $fn -match '^SQL(Prepare|ExecDirect)'
            $currentIsInfo = $fn -match '^SQLGetInfo'
            continue
        }

        if ($line -match 'EXIT\s+(SQL[A-Za-z0-9_]+)\s+with return code\s+(-?\d+)\s+\(([^)]+)\)') {
            $fn = $Matches[1]
            $status = $Matches[3].Trim()
            Add-Count $returns "$fn $status"
            if ($status -notin @("SQL_SUCCESS", "SQL_SUCCESS_WITH_INFO", "SQL_NO_DATA", "SQL_NO_DATA_FOUND")) {
                Add-Count $errorExits "$fn $status"
            }
            $currentFunction = ""
            $currentIsSql = $false
            $currentIsInfo = $false
            continue
        }

        if ($line -match 'DIAG\s+\[([^\]]+)\]\s+(.*)$') {
            $diag.Add(("[{0}] {1}" -f $Matches[1], $Matches[2].Trim()))
            continue
        }

        if ($currentIsInfo -and $line -match '<\s*(SQL_[A-Za-z0-9_]+)\s*>') {
            Add-Count $info $Matches[1]
            continue
        }

        if ($currentIsSql -and $line -match '"(.*)"\s*$') {
            $text = $Matches[1].Trim()
            if ($text) { Add-Count $sql $text }
        }
    }
} finally {
    $reader.Dispose()
    $stream.Dispose()
}

$report = [System.Collections.Generic.List[string]]::new()

function Add-Line {
    param([string] $Text)
    $report.Add($Text)
    Write-Host $Text
}

function Add-Section {
    param([string] $Title)
    Add-Line ""
    Add-Line ("=" * 78)
    Add-Line $Title
    Add-Line ("=" * 78)
}

function Add-Table {
    param($Rows, [string[]] $Columns)
    if (-not $Rows -or @($Rows).Count -eq 0) {
        Add-Line "(none)"
        return
    }
    Add-Line (($Rows | Format-Table -Property $Columns -AutoSize | Out-String -Width 240).TrimEnd())
}

Add-Line "Flex ODBC trace analysis"
Add-Line ("Trace : {0}" -f (Resolve-Path -LiteralPath $TraceFile))
Add-Line ("Size  : {0:N0} bytes" -f (Get-Item -LiteralPath $TraceFile).Length)
Add-Line ("Lines : {0:N0}" -f $lineCount)

Add-Section "Entry points (calls)"
$rows = $calls.GetEnumerator() |
    Sort-Object Value -Descending |
    Select-Object -First $Top |
    ForEach-Object { [pscustomobject]@{ Count = $_.Value; EntryPoint = $_.Key } }
Add-Table $rows @("Count", "EntryPoint")

Add-Section "Return codes"
$rows = $returns.GetEnumerator() |
    Sort-Object Value -Descending |
    Select-Object -First $Top |
    ForEach-Object { [pscustomobject]@{ Count = $_.Value; FunctionAndStatus = $_.Key } }
Add-Table $rows @("Count", "FunctionAndStatus")

Add-Section "Error exits"
$rows = $errorExits.GetEnumerator() |
    Sort-Object Value -Descending |
    Select-Object -First $Top |
    ForEach-Object { [pscustomobject]@{ Count = $_.Value; FunctionAndStatus = $_.Key } }
Add-Table $rows @("Count", "FunctionAndStatus")

Add-Section "DIAG messages"
$rows = $diag |
    Group-Object |
    Sort-Object Count -Descending |
    Select-Object -First $Top |
    ForEach-Object { [pscustomobject]@{ Count = $_.Count; Message = $_.Name } }
Add-Table $rows @("Count", "Message")

Add-Section "SQLGetInfo items"
$rows = $info.GetEnumerator() |
    Sort-Object Value -Descending |
    Select-Object -First $Top |
    ForEach-Object { [pscustomobject]@{ Count = $_.Value; InfoItem = $_.Key } }
Add-Table $rows @("Count", "InfoItem")

Add-Section "Distinct SQL statements"
$rows = $sql.GetEnumerator() |
    Sort-Object Value -Descending |
    Select-Object -First $Top |
    ForEach-Object {
        $text = ($_.Key -replace '\s+', ' ').Trim()
        # The DM trace appends "\ 0" for the wide-string terminator.
        $text = ($text -replace '\\\s*0$', '').Trim()
        if ($text.Length -gt 220) { $text = $text.Substring(0, 220) + "..." }
        [pscustomobject]@{ Count = $_.Value; SQL = $text }
    }
Add-Table $rows @("Count", "SQL")

Add-Line ""
Add-Line "NOTE: trace text can contain SQL literals, metadata, and connection details."
Add-Line "Treat the trace and this report as sensitive."

if ($OutputPath) {
    $dir = Split-Path -Parent $OutputPath
    if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $report | Set-Content -Path $OutputPath -Encoding utf8NoBOM
    Write-Host "Report written to $OutputPath"
}
