<#
Pre-install checks and one-time setup for Windows (Docker Desktop).
Run from PowerShell in the repo folder:
    powershell -ExecutionPolicy Bypass -File .\scripts\pre-setup.ps1
  1st run: checks Docker, creates folders, creates .env with generated secrets.
  2nd run (after you edit .env): validates .env and the Compose file.
#>
# 'Continue', not 'Stop': in Windows PowerShell 5.1, 'Stop' turns any stderr line from
# docker into a terminating error. Exit codes are checked with $LASTEXITCODE instead.
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..')

function Ok($m)   { Write-Host "  [OK]   $m" -ForegroundColor Green }
function Warn($m) { Write-Host "  [WARN] $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host "  [FAIL] $m" -ForegroundColor Red; exit 1 }

function New-Secret {
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

Write-Host 'Checking host...'
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Fail 'Docker is not installed. Install Docker Desktop: https://docs.docker.com/desktop/setup/install/windows-install/' }
docker info *> $null
if ($LASTEXITCODE -ne 0) { Fail 'Docker is not running. Start Docker Desktop and wait until it says "Engine running".' }
docker compose version *> $null
if ($LASTEXITCODE -ne 0) { Fail 'Docker Compose v2 is missing. Update Docker Desktop.' }
$osType = docker info --format '{{.OSType}}'
if ($osType -ne 'linux') { Fail "Docker is in Windows containers mode ($osType). Right-click the Docker tray icon and choose 'Switch to Linux containers'." }
Ok ("Docker " + (docker version --format '{{.Server.Version}}') + ", Compose " + (docker compose version --short))

# Memory available to Docker (the WSL2 / Docker Desktop VM), not the whole PC.
$memGb = [math]::Round([double](docker info --format '{{.MemTotal}}') / 1GB)
if ($memGb -ge 15) { Ok "$memGb GB RAM available to Docker" }
else { Warn "$memGb GB RAM available to Docker; 16 GB recommended. Raise it in .wslconfig (memory=16GB) or Docker Desktop > Settings > Resources." }

$drive = Get-PSDrive -Name ((Get-Location).Path.Substring(0, 1))
$freeGb = [math]::Floor($drive.Free / 1GB)
if ($freeGb -ge 20) { Ok "$freeGb GB free on drive $($drive.Name):" }
else { Warn "$freeGb GB free on drive $($drive.Name):; 20 GB recommended (models + images)" }

Write-Host 'Creating folders...'
'n8n', 'ollama', 'searxng', 'sandboxtls', 'comfy\workspace', 'comfy\models\checkpoints', 'comfy\output' |
    ForEach-Object { New-Item -ItemType Directory -Force -Path $_ | Out-Null }
Ok 'n8n\ ollama\ searxng\ sandboxtls\ comfy\{workspace,models\checkpoints,output}'

# Shell scripts mounted into Linux containers must keep LF line endings.
$sup = 'comfy\supervisor-comfyui.sh'
if ((Test-Path $sup) -and ([IO.File]::ReadAllText((Resolve-Path $sup)) -match "`r`n")) {
    $text = [IO.File]::ReadAllText((Resolve-Path $sup)) -replace "`r`n", "`n"
    [IO.File]::WriteAllText((Resolve-Path $sup), $text)
    Warn "$sup had Windows line endings; converted to LF (ComfyUI would not start otherwise)"
}

if (-not (Test-Path .env)) {
    Write-Host 'Creating .env...'
    $lines = Get-Content .env.example
    foreach ($v in 'N8N_ENCRYPTION_KEY', 'N8N_RUNNERS_AUTH_TOKEN', 'SEARXNG_SECRET') {
        $lines = $lines -replace "^$v=.*", "$v=$(New-Secret)"
    }
    # Docker Desktop publishes ports on localhost, so that is the default public URL.
    $lines = $lines -replace '^N8N_HOST=.*', 'N8N_HOST=localhost'
    $lines = $lines -replace '^N8N_PUBLIC_URL=.*', 'N8N_PUBLIC_URL=http://localhost:5678'
    # Write without BOM and with LF, so Compose reads the first variable correctly.
    [IO.File]::WriteAllText((Join-Path (Get-Location) '.env'), (($lines -join "`n") + "`n"))
    Ok '.env created with generated secrets (back up N8N_ENCRYPTION_KEY somewhere safe)'
    Ok 'N8N_PUBLIC_URL set to http://localhost:5678. Change it in .env only if you open n8n from another machine.'
    Write-Host ''
    Write-Host 'Next: review .env, then run this script again.'
    exit 0
}

Write-Host 'Validating .env...'
$bad = Get-Content .env | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '<' }
if ($bad) {
    $bad | ForEach-Object { Write-Host ('    ' + ($_ -replace '=.*', '=<placeholder>')) }
    Fail '.env still contains <placeholders>; replace them'
}
docker compose config -q
if ($LASTEXITCODE -ne 0) { Fail 'docker compose config failed; see the error above' }
Ok '.env and docker-compose.yaml are valid'

Write-Host ''
Write-Host 'Pre-setup complete. Next:'
Write-Host '  docker compose up -d'
Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\post-setup.ps1'
