# copy_demo_tenant.ps1 - copy the demo farm from the sandbox to a public server.
#
# A PocketBase backup is all-or-nothing: restoring the sandbox backup on a
# public host would also publish the other test accounts and the sandbox
# superuser. This script copies only what the demo account owns - one farm,
# its pigs and records, and its feed types - plus nothing else.
#
# It writes as the demo account itself (public signup + normal API rules), so
# it needs no superuser password for the target. The source is read as the
# sandbox superuser; that password is read from CREDENTIALS.md and never
# printed.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\copy_demo_tenant.ps1 `
#     -Target https://agriplanner-a1ab58.dockhold.app
#
# Re-running is refused once the target demo farm exists, unless -Force is
# passed (which then copies a second copy, so think twice).

param(
    [string]$Source = 'http://127.0.0.1:8091',
    [Parameter(Mandatory = $true)][string]$Target,
    [string]$CredentialsFile = '',
    [string]$DemoEmail = 'demo@agri.test',
    [string]$DemoPassword = $env:AGRI_DEMO_PASSWORD,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
if (-not $DemoPassword) { throw 'Pass -DemoPassword or set AGRI_DEMO_PASSWORD.' }
if (-not $CredentialsFile) {
    $CredentialsFile = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\CREDENTIALS.md'
}
$src = $Source.TrimEnd('/')
$tgt = $Target.TrimEnd('/')

# ---- source superuser (never printed) -------------------------------------
$row = Select-String -Path $CredentialsFile -Pattern 'PocketBase \*\*superuser\*\*' |
    Select-Object -First 1 -ExpandProperty Line
if (-not $row) { throw "No PocketBase superuser row found in $CredentialsFile" }
$vals = [regex]::Matches($row, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value }
if ($vals.Count -lt 2) { throw "Could not parse the superuser row in $CredentialsFile" }
$suBody = @{ identity = $vals[0]; password = $vals[1] } | ConvertTo-Json
$suAuth = Invoke-RestMethod -Uri "$src/api/collections/_superusers/auth-with-password" `
    -Method POST -ContentType 'application/json' -Body $suBody -TimeoutSec 20
$srcHeaders = @{ Authorization = "Bearer $($suAuth.token)" }

# ---- source: the demo account and its farm --------------------------------
$filter = "(email='$DemoEmail')"
$demoSrc = (Invoke-RestMethod -Uri "$src/api/collections/users/records?perPage=1&filter=$([uri]::EscapeDataString($filter))" `
    -Headers $srcHeaders -TimeoutSec 20).items
if (-not $demoSrc -or $demoSrc.Count -eq 0) { throw "$DemoEmail not found on $src" }
$demoSrc = $demoSrc[0]

$farmFilter = "(user='$($demoSrc.id)')"
$srcFarms = (Invoke-RestMethod -Uri "$src/api/collections/farms/records?perPage=50&filter=$([uri]::EscapeDataString($farmFilter))" `
    -Headers $srcHeaders -TimeoutSec 20).items
if (-not $srcFarms -or $srcFarms.Count -eq 0) { throw "$DemoEmail owns no farm on $src" }
if ($srcFarms.Count -gt 1) { throw "$DemoEmail owns $($srcFarms.Count) farms; this script copies exactly one." }
$srcFarm = $srcFarms[0]
$srcFarmId = $srcFarm.id

Write-Host "Source: $src  demo=$($demoSrc.id)  farm=$srcFarmId ($($srcFarm.name))"

# ---- source records scoped to that farm -----------------------------------
function Get-SourceRecords([string]$collection) {
    $f = [uri]::EscapeDataString("(farm='$srcFarmId')")
    $items = @()
    $page = 1
    do {
        $r = Invoke-RestMethod -Uri "$src/api/collections/$collection/records?perPage=200&page=$page&filter=$f" `
            -Headers $srcHeaders -TimeoutSec 30
        $items += $r.items
        $page++
    } while ($page -le $r.totalPages)
    return , $items
}

$srcFeedTypes = Get-SourceRecords 'feed_types'
$srcPigs = Get-SourceRecords 'pigs'
$srcGrowth = Get-SourceRecords 'growth_records'
$srcHealth = Get-SourceRecords 'pig_health_events'
$srcBreeding = Get-SourceRecords 'breeding_events'
$srcSales = Get-SourceRecords 'sales'
$srcExpenses = Get-SourceRecords 'expenses'
$srcBudgets = Get-SourceRecords 'budgets'
$srcStock = Get-SourceRecords 'stock_movements'

Write-Host ("Source counts: feed_types={0} pigs={1} growth={2} health={3} breeding={4} sales={5} expenses={6} budgets={7} stock={8}" -f `
        $srcFeedTypes.Count, $srcPigs.Count, $srcGrowth.Count, $srcHealth.Count, $srcBreeding.Count,
        $srcSales.Count, $srcExpenses.Count, $srcBudgets.Count, $srcStock.Count)

# ---- target: sign the demo account in, or create it -----------------------
function Get-TargetToken {
    $body = @{ identity = $DemoEmail; password = $DemoPassword } | ConvertTo-Json
    try {
        $a = Invoke-RestMethod -Uri "$tgt/api/collections/users/auth-with-password" `
            -Method POST -ContentType 'application/json' -Body $body -TimeoutSec 20
        Write-Host "Target: $DemoEmail already exists"
        return @{ token = $a.token; id = $a.record.id }
    }
    catch {
        $status = $null
        try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        if ($status -ne 400) { throw }
    }
    $signup = @{
        email           = $DemoEmail
        password        = $DemoPassword
        passwordConfirm = $DemoPassword
        name            = 'Demo'
    } | ConvertTo-Json
    $created = Invoke-RestMethod -Uri "$tgt/api/collections/users/records" `
        -Method POST -ContentType 'application/json' -Body $signup -TimeoutSec 20
    Write-Host "Target: created $DemoEmail ($($created.id))"
    $body = @{ identity = $DemoEmail; password = $DemoPassword } | ConvertTo-Json
    $a = Invoke-RestMethod -Uri "$tgt/api/collections/users/auth-with-password" `
        -Method POST -ContentType 'application/json' -Body $body -TimeoutSec 20
    return @{ token = $a.token; id = $a.record.id }
}

$tgtAuth = Get-TargetToken
$tgtToken = $tgtAuth.token
$tgtHeaders = @{ Authorization = "Bearer $tgtToken" }

# Refuse to duplicate an existing copy.
$existing = (Invoke-RestMethod -Uri "$tgt/api/collections/farms/records?perPage=50" `
    -Headers $tgtHeaders -TimeoutSec 20).items
if ($existing.Count -gt 0 -and -not $Force) {
    throw "The target demo account already owns $($existing.Count) farm(s). Use -Force only if a second copy is really wanted."
}

# ---- generic record copier ------------------------------------------------
$systemFields = @('id', 'collectionId', 'collectionName', 'created', 'updated', 'expand')

function New-TargetRecord([string]$collection, $record, [hashtable]$relations) {
    $body = @{}
    foreach ($p in $record.PSObject.Properties) {
        if ($systemFields -contains $p.Name) { continue }
        $value = $p.Value
        if ($relations.ContainsKey($p.Name)) { $value = $relations[$p.Name] }
        $body[$p.Name] = $value
    }
    $json = $body | ConvertTo-Json -Compress -Depth 8
    try {
        return Invoke-RestMethod -Uri "$tgt/api/collections/$collection/records" `
            -Method POST -ContentType 'application/json' -Body $json -Headers $tgtHeaders -TimeoutSec 30
    }
    catch {
        $detail = $_.ErrorDetails.Message
        throw "POST $collection failed: $detail"
    }
}

# ---- farm -----------------------------------------------------------------
$farmBody = @{
    user     = $tgtAuth.id
    name     = $srcFarm.name
    location = $srcFarm.location
    currency = $srcFarm.currency
    region   = $srcFarm.region
    province = $srcFarm.province
    city     = $srcFarm.city
}
$tgtFarm = Invoke-RestMethod -Uri "$tgt/api/collections/farms/records" -Method POST `
    -ContentType 'application/json' -Body ($farmBody | ConvertTo-Json) -Headers $tgtHeaders -TimeoutSec 30
Write-Host "Created farm $($tgtFarm.id) ($($tgtFarm.name))"

# ---- feed types (stock movements refer to them) ---------------------------
$feedMap = @{}
foreach ($ft in $srcFeedTypes) {
    $new = New-TargetRecord 'feed_types' $ft @{ farm = $tgtFarm.id }
    $feedMap[$ft.id] = $new.id
}
Write-Host "Copied feed_types: $($feedMap.Count)"

# ---- pigs -----------------------------------------------------------------
$pigMap = @{}
foreach ($pig in $srcPigs) {
    $new = New-TargetRecord 'pigs' $pig @{ farm = $tgtFarm.id }
    $pigMap[$pig.id] = $new.id
}
Write-Host "Copied pigs: $($pigMap.Count)"

# ---- pig-linked records ---------------------------------------------------
foreach ($g in $srcGrowth) {
    $rel = @{ farm = $tgtFarm.id }
    if ($pigMap.ContainsKey($g.pig)) { $rel['pig'] = $pigMap[$g.pig] }
    New-TargetRecord 'growth_records' $g $rel | Out-Null
}
Write-Host "Copied growth_records: $($srcGrowth.Count)"

foreach ($h in $srcHealth) {
    $rel = @{ farm = $tgtFarm.id }
    if ($pigMap.ContainsKey($h.pig)) { $rel['pig'] = $pigMap[$h.pig] }
    New-TargetRecord 'pig_health_events' $h $rel | Out-Null
}
Write-Host "Copied pig_health_events: $($srcHealth.Count)"

foreach ($b in $srcBreeding) {
    $rel = @{ farm = $tgtFarm.id }
    if ($pigMap.ContainsKey($b.sowPig)) { $rel['sowPig'] = $pigMap[$b.sowPig] }
    if ($pigMap.ContainsKey($b.boarPig)) { $rel['boarPig'] = $pigMap[$b.boarPig] }
    New-TargetRecord 'breeding_events' $b $rel | Out-Null
}
Write-Host "Copied breeding_events: $($srcBreeding.Count)"

foreach ($s in $srcSales) {
    $rel = @{ farm = $tgtFarm.id }
    if ($pigMap.ContainsKey($s.pig)) { $rel['pig'] = $pigMap[$s.pig] }
    New-TargetRecord 'sales' $s $rel | Out-Null
}
Write-Host "Copied sales: $($srcSales.Count)"

foreach ($e in $srcExpenses) {
    New-TargetRecord 'expenses' $e @{ farm = $tgtFarm.id } | Out-Null
}
Write-Host "Copied expenses: $($srcExpenses.Count)"

foreach ($b in $srcBudgets) {
    New-TargetRecord 'budgets' $b @{ farm = $tgtFarm.id } | Out-Null
}
Write-Host "Copied budgets: $($srcBudgets.Count)"

foreach ($m in $srcStock) {
    $rel = @{ farm = $tgtFarm.id }
    if ($feedMap.ContainsKey($m.feed)) { $rel['feed'] = $feedMap[$m.feed] }
    New-TargetRecord 'stock_movements' $m $rel | Out-Null
}
Write-Host "Copied stock_movements: $($srcStock.Count)"

# ---- verify ---------------------------------------------------------------
$expected = @{
    pigs               = $srcPigs.Count
    growth_records     = $srcGrowth.Count
    pig_health_events  = $srcHealth.Count
    breeding_events    = $srcBreeding.Count
    sales              = $srcSales.Count
    expenses           = $srcExpenses.Count
    budgets            = $srcBudgets.Count
    stock_movements    = $srcStock.Count
    feed_types         = $srcFeedTypes.Count
}
$failed = @()
foreach ($name in $expected.Keys) {
    $total = (Invoke-RestMethod -Uri "$tgt/api/collections/$name/records?perPage=1" `
        -Headers $tgtHeaders -TimeoutSec 20).totalItems
    $ok = ($total -eq $expected[$name])
    if (-not $ok) { $failed += "$name expected=$($expected[$name]) actual=$total" }
    "{0,-18} {1,3} / {2,3}  {3}" -f $name, $total, $expected[$name], $(if ($ok) { 'OK' } else { 'MISMATCH' })
}
if ($failed.Count -gt 0) {
    throw ("Verification failed: " + ($failed -join '; '))
}
Write-Host "Copy verified. Demo farm: $($tgtFarm.name) ($($tgtFarm.id)) on $tgt"
