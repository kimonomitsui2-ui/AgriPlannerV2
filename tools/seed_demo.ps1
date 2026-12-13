$ErrorActionPreference = 'Stop'
$rb = 'http://127.0.0.1:8091'

$sfPw = $env:AGRI_SANDBOX_SUPERUSER_PASSWORD
$demoPw = $env:AGRI_DEMO_PASSWORD
if (-not $sfPw) { throw 'Set AGRI_SANDBOX_SUPERUSER_PASSWORD for the local sandbox superuser.' }
if (-not $demoPw) { throw 'Set AGRI_DEMO_PASSWORD for the demo account.' }
$sf = (Invoke-RestMethod -Uri "$rb/api/collections/_superusers/auth-with-password" -Method POST -ContentType 'application/json' -Body (@{identity='admin@agri.test';password=$sfPw} | ConvertTo-Json)).token
$sh = @{ Authorization = "Bearer $sf" }

function Post($col, $body) {
  $json = $body | ConvertTo-Json -Compress -Depth 6
  try {
    $r = Invoke-RestMethod -Uri "$rb/api/collections/$col/records" -Method POST -ContentType 'application/json' -Body $json -Headers $sh
    Write-Host "  OK  $col  $($r.id)"
    return $r
  } catch {
    Write-Host "  ERR $col  $($_.ErrorDetails.Message)"
    return $null
  }
}
function D($s) { "$s 00:00:00.000Z" }

Write-Host '--- users ---'
$demo = Post 'users' @{ email='demo@agri.test'; password=$demoPw; passwordConfirm=$demoPw }
$uid = $demo.id

Write-Host '--- farms ---'
$key = 'western visayas|negros occidental|escalante'
$farm = Post 'farms' @{
  user=$uid; name='Alfonso Hog Farm'; location='Western Visayas, Negros Occidental, Escalante'
  region='Western Visayas'; province='Negros Occidental'; city='Escalante'; currency='PHP'
}
$fid = $farm.id
if (-not $fid) { throw 'Farm not created - aborting' }

Write-Host '--- pigs ---'
$b101 = Post 'pigs' @{ farm=$fid; tag='B-101'; name='Berto'; breed='Landrace'; sex='male'; pigType='fattening'; birthDate=(D '2026-04-01'); pen='Pen 1'; status='active'; initialWeight=18; targetWeight=100; notes='Grower batch Q2' }
$dl001 = Post 'pigs' @{ farm=$fid; tag='DL-001'; name='Dalisay'; breed='Duroc'; sex='female'; pigType='fattening'; birthDate=(D '2026-04-05'); pen='Pen 2'; status='active'; initialWeight=20; targetWeight=95; notes='Grower batch Q2' }
$pikoy = Post 'pigs' @{ farm=$fid; tag='PK-001'; name='Pikoy'; breed='Native/Crossbred'; sex='male'; pigType='piglet'; birthDate=(D '2026-07-15'); pen='Nursery'; status='active'; initialWeight=5; targetWeight=80; notes='Weanling' }
$br207 = Post 'pigs' @{ farm=$fid; tag='BR-207'; name='Alfonso'; breed='Duroc'; sex='male'; pigType='breeder'; birthDate=(D '2024-01-10'); pen='Boar pen'; status='active'; initialWeight=118; targetWeight=180; notes='Herd sire' }

Write-Host '--- growth_records ---'
$g = @(
  @{ pig=$b101.id; date=(D '2026-06-01'); weight=18 }, @{ pig=$b101.id; date=(D '2026-06-21'); weight=35 },
  @{ pig=$b101.id; date=(D '2026-07-12'); weight=56 }, @{ pig=$b101.id; date=(D '2026-08-02'); weight=78 },
  @{ pig=$b101.id; date=(D '2026-08-23'); weight=94 }, @{ pig=$b101.id; date=(D '2026-09-20'); weight=102 },
  @{ pig=$dl001.id; date=(D '2026-06-05'); weight=20 }, @{ pig=$dl001.id; date=(D '2026-06-26'); weight=41 },
  @{ pig=$dl001.id; date=(D '2026-07-17'); weight=63 }, @{ pig=$dl001.id; date=(D '2026-08-07'); weight=86 },
  @{ pig=$dl001.id; date=(D '2026-09-18'); weight=93 },
  @{ pig=$pikoy.id; date=(D '2026-08-01'); weight=5 }, @{ pig=$pikoy.id; date=(D '2026-08-15'); weight=9 },
  @{ pig=$pikoy.id; date=(D '2026-08-29'); weight=13 },
  @{ pig=$br207.id; date=(D '2026-07-01'); weight=118 }, @{ pig=$br207.id; date=(D '2026-08-01'); weight=126 }
)
foreach ($x in $g) { Post 'growth_records' @{ farm=$fid; pig=$x.pig; date=$x.date; weight=$x.weight; notes='' } }

Write-Host '--- feed_types ---'
$feedGrower = Post 'feed_types' @{ farm=$fid; name='Grower Pellets'; unit='sack'; unitWeightKg=50; stockUnits=40; reorderLevel=10; unitCost=1250; notes='16% protein grower' }
$feedStarter = Post 'feed_types' @{ farm=$fid; name='Starter Mash'; unit='sack'; unitWeightKg=50; stockUnits=12; reorderLevel=5; unitCost=1350; notes='Piglet starter' }
$feedRice = Post 'feed_types' @{ farm=$fid; name='Rice Bran'; unit='bag'; unitWeightKg=25; stockUnits=8; reorderLevel=5; unitCost=450; notes='Local bran' }

Write-Host '--- stock_movements ---'
Post 'stock_movements' @{ farm=$fid; feed=$feedGrower.id; date=(D '2026-08-03'); movementType='in'; quantity=10; costPerUnit=1250; notes='Purchased 10 sacks' }
Post 'stock_movements' @{ farm=$fid; feed=$feedGrower.id; date=(D '2026-08-17'); movementType='in'; quantity=9; costPerUnit=1180; notes='Purchased 9 sacks' }
Post 'stock_movements' @{ farm=$fid; feed=$feedGrower.id; date=(D '2026-08-05'); movementType='out'; quantity=4; costPerUnit=0; notes='Fed grower pen' }
Post 'stock_movements' @{ farm=$fid; feed=$feedStarter.id; date=(D '2026-08-10'); movementType='in'; quantity=5; costPerUnit=1350; notes='Purchased for nursery' }
Post 'stock_movements' @{ farm=$fid; feed=$feedStarter.id; date=(D '2026-08-22'); movementType='out'; quantity=2; costPerUnit=0; notes='Fed nursery piglets' }
Post 'stock_movements' @{ farm=$fid; feed=$feedRice.id; date=(D '2026-08-25'); movementType='in'; quantity=6; costPerUnit=450; notes='Local bran restock' }

Write-Host '--- breeding_events ---'
Post 'breeding_events' @{ farm=$fid; sowPig=$dl001.id; boarPig=$br207.id; eventType='mating'; date=(D '2026-09-25'); expectedDate=(D '2027-01-17'); outcome='successful'; notes='First service, Duroc boar' }
Post 'breeding_events' @{ farm=$fid; sowPig=$dl001.id; eventType='heat'; date=(D '2026-09-20'); outcome='planned'; notes='Standing heat observed' }
Post 'breeding_events' @{ farm=$fid; sowPig=$dl001.id; eventType='farrowing'; date=(D '2027-01-17'); expectedDate=(D '2027-01-17'); outcome='planned'; notes='Expected litter 8-10' }

Write-Host '--- expenses ---'
$e = @(
  @{ category='feed'; date=(D '2026-08-03'); amount=12500; description='Grower pellets 10 sacks' },
  @{ category='veterinary'; date=(D '2026-08-10'); amount=3200; description='Iron injection + deworming' },
  @{ category='labor'; date=(D '2026-08-31'); amount=8000; description='Farmhand salary' },
  @{ category='utilities'; date=(D '2026-08-31'); amount=2650; description='Water and power' },
  @{ category='transport'; date=(D '2026-08-24'); amount=1800; description='Hog delivery to Escalante market' },
  @{ category='breeding'; date=(D '2026-09-15'); amount=1500; description='AI service fee' }
)
foreach ($x in $e) { Post 'expenses' @{ farm=$fid; date=$x.date; category=$x.category; amount=$x.amount; description=$x.description } }

Write-Host '--- budgets ---'
Post 'budgets' @{ farm=$fid; name='Q4 Feed Budget'; startDate=(D '2026-10-01'); endDate=(D '2026-12-31'); amount=90000 }
Post 'budgets' @{ farm=$fid; name='Q4 Operating Budget'; startDate=(D '2026-10-01'); endDate=(D '2026-12-31'); amount=35000 }

Write-Host '--- market_prices ---'
# Created with the DEMO USER token: the market_prices hook stamps
# isManual=true + createdBy=<demo user>, so prices are owned + editable by
# the demo account (superuser-created rows would fail the createdBy relation).
$ud = (Invoke-RestMethod -Uri "$rb/api/collections/users/auth-with-password" -Method POST -ContentType 'application/json' -Body (@{identity='demo@agri.test';password=$demoPw} | ConvertTo-Json))
$uh = @{ Authorization = "Bearer $($ud.token)" }
$prices = @(
  @{ date='2026-09-20'; price=190; commodity='Slaughter hog (live)'; source='DA Price Watch'; notes='Escalante wet market' },
  @{ date='2026-09-18'; price=188; commodity='Slaughter hog (live)'; source='DA Price Watch'; notes='' },
  @{ date='2026-09-15'; price=186; commodity='Slaughter hog (live)'; source='DA Price Watch'; notes='' },
  @{ date='2026-09-12'; price=185; commodity='Slaughter hog (live)'; source='DA Price Watch'; notes='' },
  @{ date='2026-09-20'; price=210; commodity='Pork (kasim pata)'; source='Local market survey'; notes='' },
  @{ date='2026-09-14'; price=210; commodity='Pork (kasim)'; source='DA Price Watch'; notes='' },
  @{ date='2026-09-19'; price=195; commodity='Slaughter hog (petkara)'; source='Daily monitor'; notes='' },
  @{ date='2026-09-22'; price=192; commodity='Slaughter hog (live)'; source='DA Price Watch'; notes='Upcoming Humabon fiesta demand' }
)
foreach ($p in $prices) {
  $dk = "$key|$($p.date)|$($p.price)"
  $json = (@{ locationKey=$key; region='Western Visayas'; province='Negros Occidental'; city='Escalante'; date=(D $p.date); pricePerKg=$p.price; commodity=$p.commodity; source=$p.source; dedupeKey=$dk; notes=$p.notes } | ConvertTo-Json -Compress -Depth 6)
  try {
    $r = Invoke-RestMethod -Uri "$rb/api/collections/market_prices/records" -Method POST -ContentType 'application/json' -Body $json -Headers $uh
    Write-Host "  OK  market_prices  $($r.id)  isManual=$($r.isManual) createdBy=$($r.createdBy)"
  } catch {
    Write-Host "  ERR market_prices  $($_.ErrorDetails.Message)"
  }
}

Write-Host '--- news_items ---'
$news = @(
  @{ title='DA projects stable pork prices ahead of fiesta season'; source='Philippine Star'; url='https://www.philstar.com/business'; category='market_price'; date='2026-09-21'; summary='Supply remains adequate as backyard farms ramp up production.' },
  @{ title='Govt hog farm loan program opens for backyard raisers'; source='DA News'; url='https://www.da.gov.ph'; category='general'; date='2026-09-18'; summary='Low-interest loans for feed and biosecurity upgrades.' },
  @{ title='ASF monitoring intensified in Negros Occidental'; source='SunStar Bacolod'; url='https://www.sunstar.com.ph'; category='disease'; date='2026-09-16'; summary='Checkpoints and vaccination drive continue.' },
  @{ title='Fattening feed cost down 4% as corn harvest arrives'; source='Manila Bulletin'; url='https://mb.com.ph'; category='market_price'; date='2026-09-14'; summary='Cheaper feed may lift margins for smallholders.' },
  @{ title='Vet reminder: deworm sows before farrowing'; source='DA Advisory'; url='https://www.da.gov.ph'; category='general'; date='2026-09-12'; summary='Schedule parasite control 3 weeks before expected farrowing.' },
  @{ title='Escalante market vendors report steady hog demand'; source='Local Monitor'; url=''; category='market_price'; date='2026-09-10'; summary='Buyers favor 90-100kg slaughter hogs.' }
)
foreach ($n in $news) {
  $dk = ($n.source + '|' + $n.title).ToLowerInvariant()
  Post 'news_items' @{ title=$n.title; url=$n.url; source=$n.source; summary=$n.summary; category=$n.category; locationKey=$key; locationLabel='Western Visayas, Negros Occidental, Escalante'; region='Western Visayas'; province='Negros Occidental'; city='Escalante'; publishedDate=(D $n.date); dedupeKey=$dk }
}

Write-Host "DONE. demo user=$uid farm=$fid"