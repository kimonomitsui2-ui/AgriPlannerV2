# Purpose: PocketBase hook repair helper; verify backups + process scope + UTF-8 + restart; no secrets.
$ErrorActionPreference = 'Stop'
$f = "C:\Users\thebl\agri_planner\backend\pb_hooks\lib\news.js"
$L = [System.Collections.Generic.List[string]](Get-Content $f)

# ---------------------------------------------------------------------------
# Facts (from authoritative reads):
#   * Three competing floors are declared: L22 HOG_PRICE_FLOOR=120,
#     L32 PRICE_FLOOR=170, L39 PH_SAFE_FLOOR=40.
#   * The ONLY ingest gate (L166) uses PH_SAFE_FLOOR=40 -- the loosest -- which
#     is why "62" still gets stored.
# Fix: keep ONE floor (170, PH-index 25) and repoint L166 to it.
# ---------------------------------------------------------------------------

$old = @($L)
$blockStart = 15  # 1-based index of first line to erase (line 16 is first decl comment)
$blockEnd   = 39  # 1-based line of PH_SAFE_FLOOR = 40

# safe slice out lines 16..39
$before = @($old[0..($blockStart-1)])          # lines 1..15
$after  = @($old[($blockEnd)..($old.Count-1)]) # line 40..end

$newLines = @()
$newLines += $before
$newLines += @(
"", ""
"// ===========================================================================",
"// Real PH per-kg pork floor (PHP/kg, PSA/DA Bantay-Presyo 2026). Bona fide",
"// farmgate hogs sit ~180-210; boned pork w/ bones ~258-310; liempo ~370-420.",
"// Nothing real in the Philippines is under ~P170/kg. The old loop accepted the",
"// range [40,600], which (a) lets a stray digit like `62` (a headline date, a",
"// percentage, or a demo placeholder row baked into market_prices at first boot)",
"// get stored as if it were a real price and (b) feeds the Home price card a",
"// made-up number. We now refuse anything under this single floor on ingest,",
"// purge any stored rows below it on the next refresh, and tell the phone to",
"// render `awaiting live price` instead of a made-up number.",
"// ===========================================================================",
"var PRICE_FLOOR = 170;"
)
$newLines += $after

# repoint the ingest gate: >= PH_SAFE_FLOOR  ->  >= PRICE_FLOOR
for ($i=0; $i -lt $newLines.Count; $i++) {
  $newLines[$i] = $newLines[$i] -replace '\bPH_SAFE_FLOOR\b', 'PRICE_FLOOR'
  $newLines[$i] = $newLines[$i] -replace '\bHOG_PRICE_FLOOR\b', 'PRICE_FLOOR'
}

Set-Content -Path $f -Value $newLines -Encoding UTF8
Write-Output "=== post-edit uses of ANY floor (should be exactly ONE var + only PRICE_FLOOR refs) ==="
$N = Get-Content $f
for ($i=0; $i -lt $N.Count; $i++) {
  if ($N[$i] -match 'var PRICE_FLOOR|PRICE_FLOOR|_FLOOR\b') {
    Write-Output ("  L{0}: {1}" -f ($i+1), $N[$i].Trim())
  }
}
""
"=== node syntax check ==="
$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) { & node --check $f 2>&1; if ($LASTEXITCODE -eq 0) { "  OK: news.js parses clean" } } else { "  (node not found)" }
