#Requires -Version 7.0
<#
.SYNOPSIS
    Stop the ODBC Driver Manager trace, clean the log, and save it under build.

.DESCRIPTION
    Restores the previous ODBC tracing settings, keeps only the trace blocks
    produced by Power BI, and writes the cleaned log to build\traces. The raw
    trace is left in place.

    The Driver Manager traces every ODBC application in the selected scope, so
    the raw log can contain unrelated processes. Blocks are kept when their
    process name is in -KeepProcess (Power BI's Mashup engine and Desktop by
    default); every other block is dropped.

.PARAMETER TraceFile
    Trace file to clean. If omitted, the TraceFile value is read from the
    registry before the tracing settings are restored.

.PARAMETER Scope
    User (HKCU, default) or Machine (HKLM).

.PARAMETER OutputDirectory
    Directory for the cleaned log. Default: <repo>\build\traces.

.PARAMETER KeepProcess
    Process names whose trace blocks are kept.
    Default: Microsoft.Mashu, pbidesktop.

.EXAMPLE
    ./scripts/Stop-Trace.ps1

.EXAMPLE
    ./scripts/Stop-Trace.ps1 -TraceFile C:\temp\pbi-odbc.log
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $TraceFile,
    [ValidateSet("User", "Machine")]
    [string] $Scope = "User",
    [string] $OutputDirectory,
    [string[]] $KeepProcess = @("Microsoft.Mashu", "pbidesktop")
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $repoRoot "build\traces"
}

$key = if ($Scope -eq "Machine") {
    "HKLM:\SOFTWARE\ODBC\ODBC.INI\ODBC"
} else {
    "HKCU:\Software\ODBC\ODBC.INI\ODBC"
}

# Remember the file before restoring the registry values.
if (-not $TraceFile -and (Test-Path $key)) {
    $TraceFile = (Get-ItemProperty -Path $key -Name TraceFile -ErrorAction SilentlyContinue).TraceFile
}

$names = @("Trace", "TraceFile", "TraceDll", "TraceAutoStop")
$backupPath = Join-Path $env:TEMP ("flex-odbc-trace-backup-{0}.json" -f $Scope)

if ($PSCmdlet.ShouldProcess($key, "Stop ODBC tracing")) {
    $restored = $false

    if (Test-Path $backupPath) {
        $backup = Get-Content -Path $backupPath -Raw | ConvertFrom-Json
        if ($backup.Key -eq $key) {
            foreach ($name in $names) {
                $value = $backup.Values.$name
                if ($null -ne $value -and "$value" -ne "") {
                    New-ItemProperty -Path $key -Name $name -Value "$value" -PropertyType String -Force | Out-Null
                } else {
                    Remove-ItemProperty -Path $key -Name $name -ErrorAction SilentlyContinue
                }
            }
            Remove-Item -Path $backupPath -Force
            $restored = $true
            Write-Host "ODBC tracing settings restored ($key)." -ForegroundColor Green
        }
    }

    if (-not $restored) {
        if (Test-Path $key) {
            New-ItemProperty -Path $key -Name Trace -Value "0" -PropertyType String -Force | Out-Null
            Write-Host "ODBC tracing stopped ($key)." -ForegroundColor Green
        } else {
            Write-Host "ODBC tracing key not found ($key); nothing to stop."
        }
    }

    Write-Host "Restart Power BI Desktop so the change takes effect."
}

if (-not $TraceFile -or -not (Test-Path -LiteralPath $TraceFile)) {
    Write-Warning "Trace file not found. Pass -TraceFile <path>."
    return
}

$pbi = Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessName -match 'PBIDesktop|Power BI Desktop' }
if ($pbi) {
    Write-Warning "Power BI Desktop is still running; close it so the trace is flushed before cleaning."
}

$source = (Resolve-Path -LiteralPath $TraceFile).Path
$stamp = if ((Split-Path -Leaf $source) -match '(\d{8}-\d{6})') {
    $matches[1]
} else {
    Get-Date -Format "yyyyMMdd-HHmmss"
}
$dest = Join-Path $OutputDirectory ("power-bi-{0}.log" -f $stamp)

if ([System.IO.Path]::GetFullPath($dest) -eq [System.IO.Path]::GetFullPath($source)) {
    throw "Refusing to overwrite the input trace. Pass a different -OutputDirectory or -TraceFile."
}

if ($PSCmdlet.ShouldProcess($dest, "Write cleaned Power BI trace")) {
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

    $keep = $false
    $rawLines = 0
    $keptLines = 0
    $removed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    $writer = [System.IO.StreamWriter]::new($dest, $false, [System.Text.UTF8Encoding]::new($false))
    try {
        foreach ($line in [System.IO.File]::ReadLines($source)) {
            $rawLines++

            # A block starts with "<process> <thread>\t...". Continuation lines
            # (tab-indented or blank) belong to the current block.
            if ($line -match '^(?<proc>\S+)\s+\S+\t') {
                $keep = $matches.proc -in $KeepProcess
                if (-not $keep) { [void]$removed.Add($matches.proc) }
            }

            if ($keep) {
                $writer.WriteLine($line)
                $keptLines++
            }
        }
    } finally {
        $writer.Close()
    }

    $item = Get-Item $dest
    Write-Host ""
    Write-Host ("Saved {0} ({1:N0} bytes)" -f $item.FullName, $item.Length) -ForegroundColor Green
    Write-Host ("Kept {0:N0} of {1:N0} lines" -f $keptLines, $rawLines)
    if ($removed.Count -gt 0) {
        Write-Host ("Removed processes: {0}" -f (($removed | Sort-Object) -join ", "))
    } else {
        Write-Host "Removed processes: none"
    }
    Write-Host ("Raw trace left at {0}" -f $source)
}
