#Requires -Version 7.0
<#
.SYNOPSIS
    Run a complete Power BI ODBC trace session: stop, clean, trace, launch,
    wait, and save.

.DESCRIPTION
    One command for the whole capture:

      1. Stops any running Power BI Desktop and Mashup container processes.
      2. Deletes old raw ODBC trace/log files.
      3. Starts ODBC Driver Manager tracing.
      4. Launches Power BI Desktop.
      5. Waits until Power BI Desktop exits.
      6. Stops tracing and writes the cleaned Power BI log to build\traces.

    Tracing is stopped in a finally block, so Ctrl+C or an error does not leave
    ODBC tracing enabled.

.PARAMETER TraceFile
    Raw trace path. Default: a timestamped flex-odbc-dm-trace-*.log in %TEMP%.

.PARAMETER Scope
    User (HKCU, default, no admin needed) or Machine (HKLM, all users).

.PARAMETER Architecture
    x64 (default; Power BI Desktop is 64-bit) or x86.

.PARAMETER PowerBIPath
    Optional PBIDesktop.exe path. When omitted, the script uses PBIDesktop.exe
    from PATH if present, otherwise the Power BI Desktop Store app.

.PARAMETER LaunchTimeoutSeconds
    How long to wait for Power BI Desktop to appear. Default: 180.

.PARAMETER OutputDirectory
    Directory for the cleaned log. Default: <repo>\build\traces.

.EXAMPLE
    ./scripts/Trace-PowerBI.ps1

.EXAMPLE
    ./scripts/Trace-PowerBI.ps1 -TraceFile C:\temp\pbi-odbc.log -Scope Machine
#>
[CmdletBinding()]
param(
    [string] $TraceFile = (Join-Path $env:TEMP ("flex-odbc-dm-trace-{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))),
    [ValidateSet("User", "Machine")]
    [string] $Scope = "User",
    [ValidateSet("x64", "x86")]
    [string] $Architecture = "x64",
    [string] $PowerBIPath,
    [int] $LaunchTimeoutSeconds = 180,
    [string] $OutputDirectory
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

$traceDll = if ($Architecture -eq "x86") {
    Join-Path $env:WINDIR "SysWOW64\odbctrac.dll"
} else {
    Join-Path $env:WINDIR "System32\odbctrac.dll"
}

$traceNames = @("Trace", "TraceFile", "TraceDll", "TraceAutoStop")
$backupPath = Join-Path $env:TEMP ("flex-odbc-trace-backup-{0}.json" -f $Scope)

function Get-PowerBIProcess {
    Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessName -match '^(PBIDesktop|Power BI Desktop)' }
}

function Get-MashupProcess {
    Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessName -like 'Microsoft.Mashup.Container*' }
}

function Stop-ProcessSet {
    param(
        [object[]] $Processes,
        [string] $Label
    )

    if (-not $Processes -or $Processes.Count -eq 0) { return }

    $names = ($Processes | ForEach-Object { "$($_.ProcessName)($($_.Id))" }) -join ", "
    Write-Host "Stopping ${Label}: $names"
    $Processes | Stop-Process -Force -ErrorAction SilentlyContinue
    foreach ($process in $Processes) {
        try { [void]$process.WaitForExit(15000) } catch { }
    }
}

function Clear-TraceFiles {
    param([string] $TraceFile)

    $targets = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $traceDir = Split-Path -Parent $TraceFile

    if ($traceDir -and (Test-Path -LiteralPath $traceDir)) {
        Get-ChildItem -LiteralPath $traceDir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^SQL\.LOG$|^flex-odbc-dm-trace-.*\.log$' } |
            ForEach-Object { [void]$targets.Add($_.FullName) }
    }

    Get-ChildItem -LiteralPath $env:TEMP -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^flex-odbc-dm-trace-.*\.log$|^SQL\.LOG$' } |
        ForEach-Object { [void]$targets.Add($_.FullName) }

    if (Test-Path -LiteralPath $TraceFile) {
        [void]$targets.Add((Resolve-Path -LiteralPath $TraceFile).Path)
    }

    foreach ($target in $targets) {
        try {
            Remove-Item -LiteralPath $target -Force -ErrorAction Stop
            Write-Host "Removed old trace/log: $target"
        } catch {
            Write-Warning "Could not remove $target (it may still be in use): $($_.Exception.Message)"
        }
    }
}

function Start-OdbcTrace {
    if (-not (Test-Path $traceDll)) {
        throw "Trace DLL not found: $traceDll"
    }

    $traceDir = Split-Path -Parent $TraceFile
    if ($traceDir -and -not (Test-Path $traceDir)) {
        New-Item -ItemType Directory -Force -Path $traceDir | Out-Null
    }

    Clear-TraceFiles -TraceFile $TraceFile

    if (-not (Test-Path $key)) {
        New-Item -Path $key -Force | Out-Null
    }

    if (-not (Test-Path $backupPath)) {
        $existing = Get-ItemProperty -Path $key
        $original = [ordered]@{}
        foreach ($name in $traceNames) {
            $original[$name] = if ($existing.PSObject.Properties.Name -contains $name) {
                $existing.$name
            } else {
                $null
            }
        }
        [ordered]@{ Key = $key; Values = $original } |
            ConvertTo-Json | Set-Content -Path $backupPath -Encoding utf8NoBOM
    }

    $values = [ordered]@{
        Trace         = "1"
        TraceFile     = $TraceFile
        TraceDll      = $traceDll
        TraceAutoStop = "1"
    }
    foreach ($name in $values.Keys) {
        New-ItemProperty -Path $key -Name $name -Value $values[$name] -PropertyType String -Force | Out-Null
    }

    Write-Host "ODBC tracing started." -ForegroundColor Green
    Write-Host "  Scope      : $Scope ($key)"
    Write-Host "  Trace DLL  : $traceDll"
    Write-Host "  Trace file : $TraceFile"
}

function Stop-OdbcTrace {
    if (Test-Path $backupPath) {
        $backup = Get-Content -Path $backupPath -Raw | ConvertFrom-Json
        if ($backup.Key -eq $key) {
            foreach ($name in $traceNames) {
                $value = $backup.Values.$name
                if ($null -ne $value -and "$value" -ne "") {
                    New-ItemProperty -Path $key -Name $name -Value "$value" -PropertyType String -Force | Out-Null
                } else {
                    Remove-ItemProperty -Path $key -Name $name -ErrorAction SilentlyContinue
                }
            }
            Remove-Item -Path $backupPath -Force
        }
    } elseif (Test-Path $key) {
        New-ItemProperty -Path $key -Name Trace -Value "0" -PropertyType String -Force | Out-Null
    }

    Write-Host "ODBC tracing stopped." -ForegroundColor Green

    if (-not $TraceFile -or -not (Test-Path -LiteralPath $TraceFile)) {
        Write-Warning "Trace file not found: $TraceFile"
        return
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

    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

    $keep = $false
    $keptLines = 0
    $rawLines = 0
    $keptProcesses = @("Microsoft.Mashu", "pbidesktop")
    $removed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    $writer = [System.IO.StreamWriter]::new($dest, $false, [System.Text.UTF8Encoding]::new($false))
    try {
        foreach ($line in [System.IO.File]::ReadLines($source)) {
            $rawLines++
            if ($line -match '^(?<proc>\S+)\s+\S+\t') {
                $keep = $matches.proc -in $keptProcesses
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
    Write-Host ("Saved {0} ({1:N0} bytes)" -f $item.FullName, $item.Length) -ForegroundColor Green
    Write-Host ("Kept {0:N0} of {1:N0} lines" -f $keptLines, $rawLines)
    if ($removed.Count -gt 0) {
        Write-Host ("Removed processes: {0}" -f (($removed | Sort-Object) -join ", "))
    }
    Write-Host ("Raw trace left at {0}" -f $source)
}

function Start-PowerBI {
    if ($PowerBIPath) {
        Start-Process -FilePath $PowerBIPath
        return
    }

    $exe = Get-Command PBIDesktop.exe -ErrorAction SilentlyContinue
    if ($exe) {
        Start-Process -FilePath $exe.Source
        return
    }

    $app = Get-StartApps -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^Power BI Desktop' } |
        Select-Object -First 1

    if ($app) {
        Start-Process -FilePath "explorer.exe" -ArgumentList ("shell:AppsFolder\{0}" -f $app.AppID)
        return
    }

    throw "Power BI Desktop was not found. Pass -PowerBIPath <PBIDesktop.exe> or install Power BI Desktop."
}

$traceStarted = $false

try {
    Stop-ProcessSet -Processes @(Get-PowerBIProcess) -Label "Power BI Desktop"
    Stop-ProcessSet -Processes @(Get-MashupProcess) -Label "Mashup containers"

    Start-OdbcTrace
    $traceStarted = $true

    Write-Host "Starting Power BI Desktop..."
    Start-PowerBI

    $deadline = (Get-Date).AddSeconds([Math]::Max(1, $LaunchTimeoutSeconds))
    $seen = $false

    while ((Get-Date) -lt $deadline) {
        $pbi = @(Get-PowerBIProcess)
        if ($pbi.Count -gt 0) {
            $seen = $true
            $ids = ($pbi | ForEach-Object { "$($_.ProcessName)($($_.Id))" }) -join ", "
            Write-Host "Power BI Desktop is running: $ids" -ForegroundColor Green
            Write-Host "Close Power BI Desktop to stop tracing and save the log."
            break
        }
        Start-Sleep -Milliseconds 500
    }

    if (-not $seen) {
        throw "Power BI Desktop did not start within $LaunchTimeoutSeconds seconds."
    }

    while ((Get-PowerBIProcess).Count -gt 0) {
        Start-Sleep -Seconds 2
    }

    Write-Host "Power BI Desktop exited." -ForegroundColor Green
    Start-Sleep -Seconds 2

    Stop-ProcessSet -Processes @(Get-MashupProcess) -Label "left-over Mashup containers"
} finally {
    if ($traceStarted) {
        Stop-OdbcTrace
    }
}
