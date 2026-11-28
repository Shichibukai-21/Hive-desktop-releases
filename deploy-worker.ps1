# Hive Worker deploy: run with the one line Claude gives you. Gets the newest code (main), deploys the Worker to
# Cloudflare, and leaves the folder on main. Firestore rules and the apps are untouched. Safe to run again.
param([string]$Branch = "main")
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

Say "Getting the newest Hive code"
git stash push --include-untracked -m "before worker deploy" 2>$null | Out-Null
git fetch origin $Branch
if ($LASTEXITCODE -ne 0) { Fail "Couldn't fetch $Branch. Copy the text above and send it to Claude." }
git checkout --detach FETCH_HEAD
if ($LASTEXITCODE -ne 0) { Fail "Couldn't switch to the newest code. Copy the text above and send it to Claude." }

Push-Location worker
Say "Deploying the Worker (sign in to Cloudflare if a page opens)"
npx --yes wrangler@3.99.0 deploy
$ok = $LASTEXITCODE -eq 0
Pop-Location
git checkout main 2>$null | Out-Null
if (-not $ok) { Fail "The Worker deploy failed. Copy the text above and send it to Claude." }
Done "`nWorker deployed. Tell Claude 'deployed'."
Read-Host "`nPress Enter to close"
