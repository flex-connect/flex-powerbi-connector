#Requires -Version 7.0
<#
.SYNOPSIS
    Disable the ODBC Driver Manager trace and optionally summarize the log.

.DESCRIPTION
    Removes the Trace/TraceFile/TraceDll/TraceAutoStop values from the ODBC
    tracing key.  With -Summarize, reads the trace file and prints the ODBC
    entry points that appear most often, which is a quick first pass for the
    flex-odbc simulator work.

.PARAMETER TraceFile
    Trace file to summarize.  If omitted, the TraceFile value is read from the
    registry before it is removed.

.PARAMETER Scope
    User (HKCU, default) or Machine (HKLM).

.PARAMETER Summarize
    Print entry-point counts from the trace file.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $TraceFile,
    [ValidateSet("User", "Machine")]
    [string] $Scope = "User",
    [switch] $Summarize
)

$ErrorActionPreference = "Stop"

$key = if ($Scope -eq "Machine") {
    "HKLM:\SOFTWARE\ODBC\ODBC.INI\ODBC"
} else {
    "HKCU:\Software\ODBC\ODBC.INI\ODBC"
}

# Remember the file before removing the values.
if (-not $TraceFile -and (Test-Path $key)) {
    $TraceFile = (Get-ItemProperty -Path $key -Name TraceFile -ErrorAction SilentlyContinue).TraceFile
}

$names = @("Trace", "TraceFile", "TraceDll", "TraceAutoStop")

$backupPath = Join-Path $env:TEMP ("flex-odbc-trace-backup-{0}.json" -f $Scope)

if ($PSCmdlet.ShouldProcess($key, "Disable ODBC tracing")) {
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
            Write-Host "ODBC tracing disabled ($key)." -ForegroundColor Green
        } else {
            Write-Host "ODBC tracing key not found ($key); nothing to disable."
        }
    }

    Write-Host "Restart Power BI Desktop so the change takes effect."
}

if ($Summarize) {
    if (-not $TraceFile -or -not (Test-Path $TraceFile)) {
        Write-Warning "Trace file not found. Pass -TraceFile <path>."
        return
    }

    $item = Get-Item $TraceFile
    Write-Host ""
    Write-Host ("Trace file: {0} ({1:N0} bytes)" -f $item.FullName, $item.Length) -ForegroundColor Cyan

    # Count each call once: the Driver Manager writes an ENTER and a matching
    # EXIT line, and only the ENTER line has the entry point name after it.
    $entryPoints = Select-String -Path $TraceFile -Pattern 'ENTER\s+(SQL[A-Za-z0-9_]+)' -AllMatches |
        ForEach-Object { $_.Matches } |
        ForEach-Object { $_.Groups[1].Value } |
        Group-Object |
        Sort-Object Count -Descending

    if (-not $entryPoints) {
        Write-Host "No SQL* entry points recognized in the file."
        return
    }

    $entryPoints |
        Select-Object -First 40 @{ n = "Count"; e = { $_.Count } }, @{ n = "EntryPoint"; e = { $_.Name } } |
        Format-Table -AutoSize
}
