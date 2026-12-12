#Requires -Version 7.0
<#
.SYNOPSIS
    Enable the ODBC Driver Manager trace for the current user or machine.

.DESCRIPTION
    Writes the standard ODBC tracing values:
        Trace        = 1
        TraceFile    = <path>
        TraceDll     = odbctrac.dll for the selected architecture
        TraceAutoStop= 1

    Before writing the new settings, the script cleans old ODBC trace/log files
    from the target directory (the current TraceFile, SQL.LOG, and
    flex-odbc*.log/trc).  By default they are moved to a timestamped archive
    under %TEMP%; use -DeleteOld to remove them instead.  Files that are still
    in use by another process are skipped with a warning.

    The Driver Manager reads these when an ODBC application starts, so restart
    Power BI Desktop after enabling tracing.  Close Power BI Desktop when you
    are done so the trace file is flushed and tracing stops.

.PARAMETER TraceFile
    Output log path.  Defaults to a timestamped file in %TEMP%.

.PARAMETER Scope
    User (HKCU, default, no admin needed) or Machine (HKLM, all users).

.PARAMETER Architecture
    x64 (default; Power BI Desktop is 64-bit) or x86.

.PARAMETER KeepOld
    Keep existing trace/log files instead of archiving or removing them.

.PARAMETER DeleteOld
    Delete old trace/log files instead of archiving them to
    %TEMP%\flex-odbc-trace-archive-<timestamp>.

.EXAMPLE
    ./scripts/Enable-Trace.ps1

.EXAMPLE
    ./scripts/Enable-Trace.ps1 -TraceFile C:\temp\pbi-odbc.log -Scope Machine
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $TraceFile = (Join-Path $env:TEMP ("flex-odbc-dm-trace-{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))),
    [ValidateSet("User", "Machine")]
    [string] $Scope = "User",
    [ValidateSet("x64", "x86")]
    [string] $Architecture = "x64",
    [switch] $KeepOld,
    [switch] $DeleteOld
)

$ErrorActionPreference = "Stop"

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

if (-not (Test-Path $traceDll)) {
    throw "Trace DLL not found: $traceDll"
}

$traceDir = Split-Path -Parent $TraceFile
if ($traceDir -and -not (Test-Path $traceDir)) {
    if ($PSCmdlet.ShouldProcess($traceDir, "Create trace directory")) {
        New-Item -ItemType Directory -Force -Path $traceDir | Out-Null
    }
}

$values = [ordered]@{
    Trace         = "1"
    TraceFile     = $TraceFile
    TraceDll      = $traceDll
    TraceAutoStop = "1"
}

# Save the previous values once so Disable-Trace.ps1 can restore the
# machine's existing ODBC tracing configuration instead of guessing.
$backupPath = Join-Path $env:TEMP ("flex-odbc-trace-backup-{0}.json" -f $Scope)

if ($PSCmdlet.ShouldProcess($key, "Enable ODBC tracing")) {
    if (-not $KeepOld) {
        # Clean old trace/log files so the new capture starts empty.
        $oldFiles = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

        if (Test-Path $key) {
            $existingTraceFile = (Get-ItemProperty -Path $key -Name TraceFile -ErrorAction SilentlyContinue).TraceFile
            if ($existingTraceFile) { [void]$oldFiles.Add($existingTraceFile) }
        }

        if ($traceDir -and (Test-Path $traceDir)) {
            Get-ChildItem $traceDir -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^SQL\.LOG$|^flex-odbc.*\.(log|trc)$' } |
                ForEach-Object { [void]$oldFiles.Add($_.FullName) }
        }

        # The target may exist from an earlier run with the same name.
        [void]$oldFiles.Add($TraceFile)

        $archiveDir = Join-Path $env:TEMP ("flex-odbc-trace-archive-{0}" -f (Get-Date -Format "yyyyMMdd-HHmmss"))

        if (-not $DeleteOld -and $oldFiles.Count -gt 0) {
            if ($PSCmdlet.ShouldProcess($archiveDir, "Create trace archive")) {
                New-Item -ItemType Directory -Force -Path $archiveDir | Out-Null
                Write-Host "Archiving old trace/log files to $archiveDir"
            }
        }

        foreach ($oldFile in $oldFiles) {
            if (-not (Test-Path -LiteralPath $oldFile)) { continue }
            $action = if ($DeleteOld) { "Delete old trace/log" } else { "Archive old trace/log" }
            if ($PSCmdlet.ShouldProcess($oldFile, $action)) {
                try {
                    if ($DeleteOld) {
                        Remove-Item -LiteralPath $oldFile -Force -ErrorAction Stop
                        Write-Host "Removed old trace/log: $oldFile"
                    } else {
                        Move-Item -LiteralPath $oldFile -Destination (Join-Path $archiveDir (Split-Path -Leaf $oldFile)) -Force -ErrorAction Stop
                        Write-Host "Archived old trace/log: $oldFile"
                    }
                } catch {
                    Write-Warning "Could not move/remove $oldFile (it may be in use): $($_.Exception.Message)"
                }
            }
        }
    }

    if (-not (Test-Path $key)) {
        New-Item -Path $key -Force | Out-Null
    }

    if (-not (Test-Path $backupPath)) {
        $existing = Get-ItemProperty -Path $key
        $original = [ordered]@{}
        foreach ($name in $values.Keys) {
            $original[$name] = if ($existing.PSObject.Properties.Name -contains $name) {
                $existing.$name
            } else {
                $null
            }
        }
        [ordered]@{ Key = $key; Values = $original } |
            ConvertTo-Json | Set-Content -Path $backupPath -Encoding utf8NoBOM
    }

    foreach ($name in $values.Keys) {
        New-ItemProperty -Path $key -Name $name -Value $values[$name] -PropertyType String -Force | Out-Null
    }

    Write-Host "ODBC tracing enabled." -ForegroundColor Green
    Write-Host "  Scope      : $Scope ($key)"
    Write-Host "  Trace DLL  : $traceDll"
    Write-Host "  Trace file : $TraceFile"
    Write-Host ""
    Write-Host "Restart Power BI Desktop, then connect with the Flex Trace connector." -ForegroundColor Cyan
    Write-Host "Close Power BI Desktop when finished; run scripts/Disable-Trace.ps1 afterwards."
}
