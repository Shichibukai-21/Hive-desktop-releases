# Checks the Hive Worker's Drive login and fixes it: photos, files, voice notes and profile photos all go through it.
# Run with the one line Claude gives you. It finds the Hive folder, checks the login, renews it if it's dead
# (a Google page opens: pick shichibukai.om@gmail.com and allow), puts the new login on the Worker and deploys the Worker.
$ErrorActionPreference = "Continue"
function Say($t) { Write-Host "`n== $t" -ForegroundColor Yellow }
function Done($t) { Write-Host $t -ForegroundColor Green }
function Fail($t) { Write-Host "`n$t" -ForegroundColor Red; Read-Host "`nPress Enter to close"; exit 1 }

$home_ = $env:USERPROFILE
$env:Path = "$home_\Android\gh\bin;$env:ProgramFiles\nodejs;$env:ProgramFiles\Git\cmd;$env:Path"
foreach ($t in @("git", "node", "npx")) { if (-not (Get-Command $t -ErrorAction SilentlyContinue)) { Fail "$t isn't on this PC." } }

Say "Finding the Hive folder"
$isRepo = { param($d) Test-Path (Join-Path $d "worker\wrangler.toml") }
$repo = @("$home_\Hive", "$home_\Documents\Hive", "$home_\Desktop\Hive", "$home_\source\repos\Hive", "$home_\Documents\GitHub\Hive", "C:\Hive", "D:\Hive") |
  Where-Object { & $isRepo $_ } | Select-Object -First 1
if (-not $repo) { Fail "No Hive folder found. Run the PC release line once first; it downloads it." }
Set-Location $repo
Done "Hive is at $repo"

Say "Getting the newest code"
git fetch origin main
git checkout main 2>$null
git merge --ff-only origin/main
if (-not (Test-Path "drive-client.json")) { Fail "drive-client.json is missing from $repo. Copy it from the other PC." }

# The check is carried inside this script, so it works whichever version of Hive the folder has.
$checker = Join-Path $env:TEMP "hive-drive-check.mjs"
[IO.File]::WriteAllText($checker, @'
// Checks the Worker's Drive login (drive-token.json) the way the Worker uses it, and how full that Drive is.
// Usage: node tools/drive-check.mjs   Prints one line; exit code 0 = fine, 2 = login dead, 3 = Drive full, 1 = other.
import { readFileSync } from 'node:fs';

let t;
try { t = JSON.parse(readFileSync('drive-token.json', 'utf8')); } catch { console.log('NO-TOKEN-FILE'); process.exit(2); }
const r = await fetch('https://oauth2.googleapis.com/token', {
  method: 'POST',
  body: new URLSearchParams({ client_id: t.client_id, client_secret: t.client_secret, refresh_token: t.refresh_token, grant_type: 'refresh_token' }),
});
const j = await r.json();
if (!j.access_token) { console.log(`LOGIN-DEAD ${j.error || ''} ${j.error_description || ''}`.trim()); process.exit(2); }
const a = await (await fetch('https://www.googleapis.com/drive/v3/about?fields=storageQuota,user(emailAddress)', { headers: { authorization: `Bearer ${j.access_token}` } })).json();
const q = a.storageQuota || {};
const gb = (n) => (Number(n) / 1e9).toFixed(1);
if (q.limit && Number(q.usage) >= Number(q.limit) * 0.98) { console.log(`DRIVE-FULL ${gb(q.usage)} of ${gb(q.limit)} GB (${a.user?.emailAddress || ''})`); process.exit(3); }
console.log(`OK ${gb(q.usage || 0)}${q.limit ? ` of ${gb(q.limit)}` : ''} GB used (${a.user?.emailAddress || ''})`);

'@)
Say "Checking the Worker's Drive login"
$check = node $checker
Write-Host $check
if ($check -like "OK*") {
  Done "The Drive login works and there's room. The problem is elsewhere: send this window's text to Claude."
} elseif ($check -like "DRIVE-FULL*") {
  Fail "The Drive is full. Free space in shichibukai.om@gmail.com's Drive (or add storage), then try sending again."
} else {
  Say "Renewing it: a Google page opens. Pick shichibukai.om@gmail.com and press Allow."
  node tools/drive-token.mjs
  if ($LASTEXITCODE -ne 0) { Fail "Google didn't give a new login. Copy the text above and send it to Claude." }
  $check = node $checker
  Write-Host $check
  if (-not ($check -like "OK*")) { Fail "The new login doesn't work either. Copy the text above and send it to Claude." }
  Say "Putting the new login on the Worker (sign in to Cloudflare if it asks)"
  $token = (Get-Content "drive-token.json" -Raw | ConvertFrom-Json).refresh_token
  Push-Location worker
  $token | npx --yes wrangler@3.99.0 secret put DRIVE_REFRESH_TOKEN
  if ($LASTEXITCODE -ne 0) { Pop-Location; Fail "Cloudflare didn't take the new login. Copy the text above and send it to Claude." }
  Pop-Location
  Done "The Worker has the new Drive login."
}

if (-not (Select-String -Path "worker\src\index.js" -Pattern "driveHealth" -Quiet)) {
  Done "Done. Photos, files and voice notes should work again; open Hive and try. (The Worker update comes with Hive 4.0.1.)"
  Read-Host "`nPress Enter to close"; exit 0
}
Say "Deploying the Worker (4.0.1: clear error messages and an hourly Drive check)"
Push-Location worker
npx --yes wrangler@3.99.0 deploy
$ok = $LASTEXITCODE -eq 0
Pop-Location
if (-not $ok) { Fail "The Worker deploy failed. Copy the text above and send it to Claude." }
Done "Done. Photos, files and voice notes should work again; open Hive and try."
Read-Host "`nPress Enter to close"
