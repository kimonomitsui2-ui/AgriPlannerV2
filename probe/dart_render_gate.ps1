$ErrorActionPreference = 'Stop'
$f = "C:\Users\thebl\agri_planner\app\lib\screens\news\news_screen.dart"
$L = Get-Content $f

# The phone shows the leaked placeholder ("62"-class) via the Latest StatTile.
# We gate the RENDER (not just ingest): anything below PRICE_FLOOR (the real
# PH floor, 170) is never shown as a number -- the tile renders
# "Awaiting live price" instead. This works city-agnostically and even if a
# stale stored row already exists in the DB.
$old = 'value: peso(latest.pricePerKg),'
$new = 'value: latest.pricePerKg < PRICE_FLOORErrorActionPreference ? ''Awaiting live price'' : peso(latest.pricePerKg),'
$n = $new.Replace('PRICE_FLOORErrorActionPreference', '170')
$ok = $false
for ($i=0; $i -lt $L.Count; $i++) {
  if ($L[$i].Trim() -eq $old) { $L[$i] = $n; $ok = $true; Write-Output ("Replaced L{0}" -f ($i+1)); break }
}
if (-not $ok) { Write-Output "OLDSTRING NOT FOUND - aborting, no write"; exit 1 }
Set-Content -Path $f -Value $L -Encoding UTF8

# derive the dart-analyze compile subset quickly
Write-Output ""
Write-Output "=== a) verify the edit is visible + the PRICE_FLOOR constant exists in the app ==="
$NL = Get-Content $f
for ($i=0; $i -lt $NL.Count; $i++) {
  if ($NL[$i] -match 'Awaiting live price|pricePerKg < 170|peso\(latest') {
    Write-Output ("  L{0}: {1}" -f ($i+1), $NL[$i].Trim())
  }
}
Write-Output ""
Write-Output "=== b) is PRICE_FLOOR imported/declared in the app already? (grep lib for the literal) ==="
$lib = "C:\Users\thebl\agri_planner\app\lib"
Get-ChildItem $lib -Recurse -Filter *.dart | ForEach-Object {
  $hits = Select-String -Path $_.FullName -Pattern 'PRICE_FLOOR' -ErrorAction SilentlyContinue
  if ($hits) { foreach ($h in $hits) { Write-Output ("  {0}:{1}: {2}" -f $_.FullName.Replace($lib+'\',''), $h.LineNumber, $h.Line.Trim()) } }
}
Write-Output ""
Write-Output "=== c) analyze just this file (flutter analyze on the lib is slow; run dart analyze on the single edit zone via flutter analyze - this is OS/normal ==="
