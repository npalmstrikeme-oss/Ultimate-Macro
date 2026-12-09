# Applies a staged update after the macro has exited. Started by lib\Updater.ahk from a copy in %TEMP%.
param(
    [Parameter(Mandatory)][string]$InstallDir,
    [Parameter(Mandatory)][string]$StageDir,
    [Parameter(Mandatory)][int]$ParentPid,
    [Parameter(Mandatory)][string]$ResultFile
)

$ErrorActionPreference = 'Stop'
$log = Join-Path $env:TEMP 'UM_update.log'
function Write-Log($message) { Add-Content -Path $log -Value ("{0:s} {1}" -f (Get-Date), $message) }

$InstallDir = $InstallDir.TrimEnd('\')
$filesDir = Join-Path $StageDir 'files'
$backupDir = Join-Path $StageDir 'backup'
$applied = New-Object System.Collections.ArrayList
$result = 'ok'

Write-Log "Applying update from $StageDir to $InstallDir"
try {
    Wait-Process -Id $ParentPid -Timeout 30 -ErrorAction SilentlyContinue

    # Helper scripts (watchdog, tools) run from the install folder and lock its files.
    Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'" |
        Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase) } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 700

    $manifest = Get-Content -LiteralPath (Join-Path $StageDir 'manifest.txt') | Where-Object { $_ }
    foreach ($rel in $manifest) {
        $source = Join-Path $filesDir $rel
        $target = Join-Path $InstallDir $rel
        $targetDir = Split-Path $target -Parent
        if (-not (Test-Path -LiteralPath $targetDir)) { New-Item -ItemType Directory -Path $targetDir -Force | Out-Null }

        $backup = $null
        if (Test-Path -LiteralPath $target) {
            $backup = Join-Path $backupDir $rel
            New-Item -ItemType Directory -Path (Split-Path $backup -Parent) -Force | Out-Null
            Copy-Item -LiteralPath $target -Destination $backup -Force
        }
        [void]$applied.Add([pscustomobject]@{ Target = $target; Backup = $backup })

        $copied = $false
        for ($attempt = 0; $attempt -lt 20 -and -not $copied; $attempt++) {
            try { Copy-Item -LiteralPath $source -Destination $target -Force; $copied = $true }
            catch { Start-Sleep -Milliseconds 500 }
        }
        if (-not $copied) { throw "Could not replace $rel because it is in use." }
    }
    Write-Log "Applied $($applied.Count) file(s)"
}
catch {
    $result = "failed: $($_.Exception.Message)"
    Write-Log "Update failed: $($_.Exception.Message). Rolling back."
    foreach ($item in $applied) {
        try {
            if ($item.Backup) { Copy-Item -LiteralPath $item.Backup -Destination $item.Target -Force }
            elseif (Test-Path -LiteralPath $item.Target) { Remove-Item -LiteralPath $item.Target -Force }
        }
        catch { Write-Log "Rollback failed for $($item.Target): $($_.Exception.Message)" }
    }
}

try {
    New-Item -ItemType Directory -Path (Split-Path $ResultFile -Parent) -Force | Out-Null
    Set-Content -LiteralPath $ResultFile -Value $result -Encoding UTF8
}
catch { Write-Log "Could not write the result file: $($_.Exception.Message)" }

Remove-Item -LiteralPath $StageDir -Recurse -Force -ErrorAction SilentlyContinue
Start-Process -FilePath (Join-Path $InstallDir 'Run.bat') -WorkingDirectory $InstallDir -WindowStyle Hidden
