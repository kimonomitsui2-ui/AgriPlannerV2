# backup_database.ps1 - consistent PocketBase backup.
#
# Stops the server, copies pb_data at rest, restarts, then zips the copy.
# Copying pb_data while the server runs can capture SQLite -wal/-shm mid-write.
#
# Usage:  powershell -ExecutionPolicy Bypass -File .\backup_database.ps1
#
$ErrorActionPreference = 'Stop'

$root    = Split-Path -Parent $PSScriptRoot
$backend = Join-Path $root 'backend'
$src     = Join-Path $backend 'pb_data'
$stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$dest    = Join-Path $root "pb_backup_$stamp"
$port    = '8091'

if (-not (Test-Path -LiteralPath $src)) {
    throw "pb_data not found at $src"
}

$wasRunning = $false
$proc = Get-Process pocketbase -ErrorAction SilentlyContinue
if ($proc) {
    $wasRunning = $true
    Write-Host "Stopping PocketBase (pid $($proc.Id -join ',')) for an atomic snapshot..." -ForegroundColor Yellow
    $proc | Stop-Process -Force
    Start-Sleep -Seconds 3
} else {
    Write-Host 'PocketBase is not running - copying a clean snapshot.' -ForegroundColor DarkGreen
}

Copy-Item -LiteralPath $src -Destination $dest -Recurse -Force
Write-Host "Copied to $dest" -ForegroundColor Green

if ($wasRunning) {
    Start-Process -FilePath (Join-Path $backend 'pocketbase.exe') `
        -ArgumentList 'serve', "--http=0.0.0.0:$port" `
        -WorkingDirectory $backend -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $backend 'pb_out.log') `
        -RedirectStandardError  (Join-Path $backend 'pb_err.log')

    $up = $false
    for ($i = 0; $i -lt 15; $i++) {
        Start-Sleep -Seconds 2
        try {
            Invoke-WebRequest -Uri "http://127.0.0.1:$port/api/health" -TimeoutSec 2 | Out-Null
            $up = $true
            break
        } catch { }
    }
    if ($up) { Write-Host 'Server restarted.' -ForegroundColor Green }
    else { Write-Host "WARNING: server did not answer on port $port - start it manually." -ForegroundColor Red }
}

$zip = "$dest.zip"
Compress-Archive -Path $dest -DestinationPath $zip -CompressionLevel Optimal -Force
$mb = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 2)
Write-Host "Backup archive: $zip ($mb MB)" -ForegroundColor Green
Write-Host ''
Write-Host 'Restore: stop the server, replace backend\pb_data with the pb_data folder'
Write-Host 'from this archive, then start the server again.'
