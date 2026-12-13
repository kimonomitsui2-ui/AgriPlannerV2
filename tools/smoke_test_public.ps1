# smoke_test_public.ps1 - end-to-end check of a deployed Agri Planner server.
#
# Runs the same calls the app makes, as a normal farmer account:
#   health -> login -> read farm -> create/read/update/delete pig ->
#   create/delete growth record -> confirm counts are unchanged.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\smoke_test_public.ps1 `
#     -Server https://agriplanner-a1ab58.dockhold.app

param(
    [Parameter(Mandatory = $true)][string]$Server,
    [string]$Email = 'demo@agri.test',
    [string]$Password = $env:AGRI_DEMO_PASSWORD
)

$ErrorActionPreference = 'Stop'
if (-not $Password) { throw 'Pass -Password or set AGRI_DEMO_PASSWORD.' }
$base = $Server.TrimEnd('/')
$failures = @()

function Check([string]$name, [scriptblock]$test) {
    try {
        $result = & $test
        if ($result) {
            Write-Host ("PASS  {0}" -f $name)
        }
        else {
            Write-Host ("FAIL  {0}" -f $name)
            $script:failures += $name
        }
    }
    catch {
        $detail = $_.ErrorDetails.Message
        if (-not $detail) { $detail = $_.Exception.Message }
        Write-Host ("FAIL  {0}  {1}" -f $name, $detail)
        $script:failures += $name
    }
}

Write-Host "Testing $base as $Email"

Check 'GET /api/health' {
    $h = Invoke-RestMethod -Uri "$base/api/health" -TimeoutSec 20
    $h.code -eq 200
}

$auth = $null
Check 'login with password' {
    $body = @{ identity = $Email; password = $Password } | ConvertTo-Json
    $script:auth = Invoke-RestMethod -Uri "$base/api/collections/users/auth-with-password" `
        -Method POST -ContentType 'application/json' -Body $body -TimeoutSec 20
    [bool]$script:auth.token
}
if (-not $auth) {
    Write-Host "Cannot continue without a login."
    exit 1
}
$headers = @{ Authorization = "Bearer $($auth.token)" }

Check 'read own farm' {
    $farms = (Invoke-RestMethod -Uri "$base/api/collections/farms/records?perPage=10" -Headers $headers -TimeoutSec 20).items
    if ($farms.Count -lt 1) { return $false }
    $script:farm = $farms[0]
    Write-Host ("      farm: {0} ({1})" -f $farms[0].name, $farms[0].id)
    return $true
}

$before = 0
Check 'read pig list' {
    $r = Invoke-RestMethod -Uri "$base/api/collections/pigs/records?perPage=1" -Headers $headers -TimeoutSec 20
    $script:before = $r.totalItems
    Write-Host ("      pigs: {0}" -f $r.totalItems)
    $r.totalItems -ge 1
}

$tag = 'SMOKE-' + (Get-Date -Format 'yyyyMMddHHmmss')
$pig = $null
Check 'create pig' {
    $body = @{
        farm          = $farm.id
        tag           = $tag
        name          = 'Smoke Test'
        breed         = 'Landrace'
        sex           = 'female'
        pigType       = 'fattening'
        status        = 'active'
        initialWeight = 10
        targetWeight  = 90
    } | ConvertTo-Json
    $script:pig = Invoke-RestMethod -Uri "$base/api/collections/pigs/records" `
        -Method POST -ContentType 'application/json' -Body $body -Headers $headers -TimeoutSec 20
    Write-Host ("      pig id: {0}" -f $script:pig.id)
    [bool]$script:pig.id
}

Check 'read the new pig back' {
    $r = Invoke-RestMethod -Uri "$base/api/collections/pigs/records/$($pig.id)" -Headers $headers -TimeoutSec 20
    $r.tag -eq $tag
}

Check 'update the pig' {
    $body = @{ name = 'Smoke Test (edited)'; targetWeight = 95 } | ConvertTo-Json
    $r = Invoke-RestMethod -Uri "$base/api/collections/pigs/records/$($pig.id)" -Method PATCH `
        -ContentType 'application/json' -Body $body -Headers $headers -TimeoutSec 20
    ($r.name -eq 'Smoke Test (edited)') -and ($r.targetWeight -eq 95)
}

$growth = $null
Check 'create growth record' {
    $body = @{
        farm   = $farm.id
        pig    = $pig.id
        date   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd 00:00:00.000Z')
        weight = 42.5
    } | ConvertTo-Json
    $script:growth = Invoke-RestMethod -Uri "$base/api/collections/growth_records/records" `
        -Method POST -ContentType 'application/json' -Body $body -Headers $headers -TimeoutSec 20
    [bool]$script:growth.id
}

Check 'delete growth record' {
    Invoke-RestMethod -Uri "$base/api/collections/growth_records/records/$($growth.id)" `
        -Method DELETE -Headers $headers -TimeoutSec 20 | Out-Null
    $true
}

Check 'delete pig' {
    Invoke-RestMethod -Uri "$base/api/collections/pigs/records/$($pig.id)" `
        -Method DELETE -Headers $headers -TimeoutSec 20 | Out-Null
    $true
}

Check 'deleted pig is gone' {
    try {
        Invoke-RestMethod -Uri "$base/api/collections/pigs/records/$($pig.id)" -Headers $headers -TimeoutSec 20 | Out-Null
        return $false
    }
    catch {
        $status = $null
        try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        return ($status -eq 404)
    }
}

Check 'pig count unchanged' {
    $r = Invoke-RestMethod -Uri "$base/api/collections/pigs/records?perPage=1" -Headers $headers -TimeoutSec 20
    $r.totalItems -eq $before
}

Write-Host ''
if ($failures.Count -eq 0) {
    Write-Host "ALL CHECKS PASSED ($base)"
    exit 0
}
Write-Host ("FAILED: " + ($failures -join ', '))
exit 1
