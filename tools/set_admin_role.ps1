# set_admin_role.ps1 - bootstrap the first admin account on a PocketBase server.
#
# An app admin can only be created by another admin, so the very first one has
# to be minted with superuser credentials. After that, admins create further
# admins from the in-app Admin Console.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\set_admin_role.ps1 `
#     -Server http://127.0.0.1:8091 `
#     -SuperuserEmail 'admin@agri.test' -SuperuserPassword '***' `
#     -Email 'owner@agri.test' -Password '***' -Name 'System Owner'
#
# Creates the account if it does not exist, otherwise promotes it in place.

param(
    [string]$Server = 'http://127.0.0.1:8091',
    [string]$SuperuserEmail = 'admin@agri.test',
    [Parameter(Mandatory = $true)][string]$SuperuserPassword,
    [Parameter(Mandatory = $true)][string]$Email,
    [Parameter(Mandatory = $true)][string]$Password,
    [string]$Name = ''
)

$ErrorActionPreference = 'Stop'
$base = $Server.TrimEnd('/')

Write-Host "Authenticating as PocketBase superuser '$SuperuserEmail' ..." -ForegroundColor Cyan
$suBody = @{ identity = $SuperuserEmail; password = $SuperuserPassword } | ConvertTo-Json
$su = Invoke-RestMethod -Uri "$base/api/collections/_superusers/auth-with-password" `
    -Method Post -ContentType 'application/json' -Body $suBody

$headers = @{ Authorization = $su.token }

# Superusers bypass collection rules, so this creates the record directly.
# NOTE: bodies are written to a temp file and sent with curl.exe --data-binary.
# PowerShell's Invoke-RestMethod mangles JSON bodies on this machine (the
# quotes get stripped, which PocketBase reports as
# "jsontext: invalid character ..."), so we avoid it for writes.
$payload = @{
    email           = $Email
    password        = $Password
    passwordConfirm = $Password
    role            = 'admin'
}
if ($Name) { $payload['name'] = $Name }
$json = $payload | ConvertTo-Json

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("agri_admin_{0}.json" -f ([guid]::NewGuid().ToString('N')))
Set-Content -LiteralPath $tmp -Value $json -Encoding ascii

function Invoke-CurlJson {
    param([string]$Method, [string]$Uri, [string]$Token, [string]$BodyFile)
    $out = Join-Path ([System.IO.Path]::GetTempPath()) ("agri_resp_{0}.json" -f ([guid]::NewGuid().ToString('N')))
    $status = & curl.exe -s -o $out -w '%{http_code}' -X $Method `
        -H "Authorization: $Token" -H 'Content-Type: application/json' `
        --data-binary "@$BodyFile" $Uri
    $text = if (Test-Path $out) { Get-Content $out -Raw } else { '' }
    Remove-Item -Force $out -ErrorAction SilentlyContinue
    return @{ Status = $status; Body = $text }
}

try {
    $res = Invoke-CurlJson -Method 'POST' -Uri "$base/api/collections/users/records" -Token $su.token -BodyFile $tmp
    if ($res.Status -eq '200') {
        $created = $res.Body | ConvertFrom-Json
        Write-Host "Created admin '$($created.email)' (id $($created.id))" -ForegroundColor Green
    }
    else { throw $res.Body }
}
catch {
    # Already exists -> promote instead.
    Write-Host "Create failed ($($_.Exception.Message)); promoting the existing account ..." -ForegroundColor Yellow
    $list = Invoke-RestMethod -Uri "$base/api/collections/users/records?perPage=200" -Headers $headers
    $existing = $list.items | Where-Object { $_.email -eq $Email } | Select-Object -First 1
    if (-not $existing) { throw "No account '$Email' to promote and create failed." }

    $patchFile = Join-Path ([System.IO.Path]::GetTempPath()) ("agri_role_{0}.json" -f ([guid]::NewGuid().ToString('N')))
    Set-Content -LiteralPath $patchFile -Value '{"role":"admin"}' -Encoding ascii
    $res = Invoke-CurlJson -Method 'PATCH' -Uri "$base/api/collections/users/records/$($existing.id)" -Token $su.token -BodyFile $patchFile
    Remove-Item -Force $patchFile -ErrorAction SilentlyContinue
    if ($res.Status -ne '200') { throw "Promote failed: $($res.Body)" }
    Write-Host "Promoted '$Email' to admin (id $($existing.id))" -ForegroundColor Green
}
finally {
    Remove-Item -Force $tmp -ErrorAction SilentlyContinue
}

Write-Host "Done. Sign in to the app with '$Email' to reach the Admin Console." -ForegroundColor Green