# Hive 4.0.5 server side: run with the one line Claude gives you, BEFORE the phone and PC updates go out.
# 1. Gets the 4.0.5 code (the work branch), 2. asks for the new Cloudflare keys that aren't set yet (pasted here, on
# this PC, straight into Cloudflare; Enter skips one), 3. deploys the Worker, 4. publishes the Firestore rules,
# 5. goes back to main. Nothing reaches phones until the app update itself is released.
param([string]$Branch = "ccr-91d65b85-j77yh3")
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
if (-not (Test-Path "firebase-admin.json")) { Fail "firebase-admin.json is missing from $repo. Copy it from the other PC (it publishes the rules)." }

Say "Getting the 4.0.5 code"
git stash push --include-untracked -m "before 4.0.5 deploy" 2>$null | Out-Null
git fetch origin $Branch
if ($LASTEXITCODE -ne 0) { Fail "Couldn't fetch $Branch. Copy the text above and send it to Claude." }
git checkout --detach FETCH_HEAD
if ($LASTEXITCODE -ne 0) { Fail "Couldn't switch to the 4.0.5 code. Copy the text above and send it to Claude." }

Push-Location worker
Say "Checking the Worker's keys (sign in to Cloudflare if a page opens)"
$have = (npx --yes wrangler@3.99.0 secret list 2>$null) -join "`n"
$asks = @(
  @{ n = "DRIVE_WEB_CLIENT_ID";     t = "Google Cloud > APIs & Services > Credentials > the Web client you made: Client ID" },
  @{ n = "DRIVE_WEB_CLIENT_SECRET"; t = "the same Web client: Client secret" },
  @{ n = "REALTIME_APP_ID";         t = "Cloudflare dashboard > Realtime > SFU > your app: App ID" },
  @{ n = "REALTIME_APP_TOKEN";      t = "the same Realtime app: App token (API token)" }
)
foreach ($a in $asks) {
  if ($have -match "`"$($a.n)`"") { Done "$($a.n) is set."; continue }
  $v = Read-Host "Paste $($a.n) ($($a.t)), or press Enter to skip"
  if ([string]::IsNullOrWhiteSpace($v)) { Write-Host "Skipped $($a.n)."; continue }
  $v.Trim() | npx --yes wrangler@3.99.0 secret put $a.n
  if ($LASTEXITCODE -ne 0) { Pop-Location; Fail "Cloudflare didn't take $($a.n). Copy the text above and send it to Claude." }
}

Say "Deploying the Worker"
npx --yes wrangler@3.99.0 deploy
$ok = $LASTEXITCODE -eq 0
Pop-Location
if (-not $ok) { Fail "The Worker deploy failed. Copy the text above and send it to Claude." }
Done "Worker deployed."

Say "Publishing the Firestore rules"
node tools/deploy-rules.mjs
if ($LASTEXITCODE -ne 0) { Fail "The rules didn't publish. Copy the text above and send it to Claude." }
Done "Rules published."

git checkout main 2>$null | Out-Null
Done "`nAll done. Tell Claude 'deployed' and the 4.0.5 updates can go out."
Read-Host "`nPress Enter to close"
