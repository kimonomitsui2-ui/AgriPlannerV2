# backup_pb.ps1 - snapshot the PocketBase data on the sandbox (or live) server.
#
# Usage:  powershell -ExecutionPolicy Bypass -File tools\backup_pb.ps1
#
# Notes:
#   * Copies the whole pb_data directory (schema + data.db + hooks state),
#     not just data.db - safest restorable unit.
#   * SQLite WAL files are copied as-is. For a fully consistent backup stop the
#     server first (the script pauses and warns); otherwise the copy is
#     good-enough for dev/tester snapshots.
#
$ErrorActionPreference = 'Stop'

$root     = Split-Path -Parent $PSScriptRoot
$backend  = Join-Path $root 'backend'
$src      = Join-Path $backend 'pb_data'
$stamp    = Get-Date -Format 'yyyyMMdd_HHmmss'
$dest     = Join-Path $backend ("pb_backup_$stamp")

if (-not (Test-Path -LiteralPath $src)) {
    Write-Error "pb_data not found at $src"
}

$health = 'http://127.0.0.1:8091/api/health'
try {
    $r = Invoke-RestMethod -Uri $health -TimeoutSec 3
    Write-Host "Server on the sandbox port is up: $($r.code) - skipping a fully-atomic snapshot." -ForegroundColor Yellow
    Write-Host 'For an atomic backup: stop pocketbase.exe (or use -Pause). Copying anyway...'
} catch {
    Write-Host "No server responding on $health - copying clean snapshot." -ForegroundColor DarkGreen
}

if ($args -contains '-Pause') {
    Write-Host 'Stopping/pausing traffic is recommended. Press ENTER to continue...' -ForegroundColor Yellow
    Read-Host | Out-Null
}

Copy-Item -LiteralPath $src -Destination $dest -Recurse -Force
Write-Host "Backed up to: $dest" -ForegroundColor Green
Write-Host ("Size: {0:N1} MB" -f ((Get-ChildItem -LiteralPath $dest -Recurse -File | Measure-Object Length -Sum).Sum / 1MB))
Write-Host 'Restore: stop the server, replace backend\pb_data with this folder, restart.'