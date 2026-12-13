# live_e2e.ps1 — end-to-end smoke test of the sandbox backend on 127.0.0.1:8091.
#
# Usage:  powershell -ExecutionPolicy Bypass -File tools\live_e2e.ps1
# Password comes from -Password or the AGRI_DEMO_PASSWORD environment variable.
#
# Checks (in order):
#   1) /api/health
#   2) App-user email/password login (users collection)
#   3) Farm lookup for that user
#   4) Each core collection returns records for the user (or ≥0 rows for shared ones)
#
param(
    [string]$Server   = 'http://127.0.0.1:8091',
    [string]$Email    = 'demo@agri.test',
    [string]$Password = $env:AGRI_DEMO_PASSWORD
)

$ErrorActionPreference = 'Stop'
if (-not $Password) { throw 'Pass -Password or set AGRI_DEMO_PASSWORD.' }
$fail = $false

function Check([string]$name, [scriptblock]$block) {
    try {
        & $block
        Write-Host "[PASS] $name" -ForegroundColor Green
    } catch {
        $script:fail = $true
        Write-Host "[FAIL] $name : $($_.Exception.Message)" -ForegroundColor Red
    }
}

# 1) health
Check 'health' {
    $r = Invoke-RestMethod -Uri "$Server/api/health" -TimeoutSec 5
    if ($r.code -ne 200) { throw "health code=$($r.code)" }
}

# 2) login
$token = $null
Check 'login (password auth)' {
    $body = @{ identity = $Email; password = $Password } | ConvertTo-Json
    $r = Invoke-RestMethod -Uri "$Server/api/collections/users/auth-with-password" `
        -Method Post -ContentType 'application/json' -Body $body -TimeoutSec 10
    if (-not $r.token) { throw 'no token returned' }
    $script:token = $r.token
}

# 3) farm + collections
Check 'farm lookup' {
    $h = @{ Authorization = "Bearer $token" }
    $f = Invoke-RestMethod -Uri "$Server/api/collections/farms/records?perPage=1" -Headers $h -TimeoutSec 10
    if ($f.items.Count -lt 1) { throw 'no farm found for demo user' }
}

$collections = @('pigs','feed_types','stock_movements','breeding_events','expenses','budgets','sales','pig_health_events','growth_records','market_prices','news_items')
foreach ($c in $collections) {
    Check "collection '$c' reachable" {
        $h = @{ Authorization = "Bearer $token" }
        $r = Invoke-RestMethod -Uri "$Server/api/collections/$c/records?perPage=50" -Headers $h -TimeoutSec 10
        Write-Host ("      [$c] {0} rows" -f $r.items.Count) -ForegroundColor Gray
    }
}

if ($fail) { Write-Host "`nE2E SMOKE: FAILURES PRESENT" -ForegroundColor Red; exit 1 }
Write-Host "`nE2E SMOKE: ALL GREEN on $Server" -ForegroundColor Green