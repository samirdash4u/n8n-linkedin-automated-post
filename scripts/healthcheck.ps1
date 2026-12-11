<#
One-shot status of every service the workflow depends on (Windows).
Checks run from inside the n8n container, i.e. the same network the workflow uses.
    powershell -ExecutionPolicy Bypass -File .\scripts\healthcheck.ps1
#>
Set-Location (Join-Path $PSScriptRoot '..')

$script:fails = 0
function Pass($m) { Write-Host "  [PASS] $m" -ForegroundColor Green }
function Bad($m)  { Write-Host "  [FAIL] $m" -ForegroundColor Red; $script:fails++ }

# Fetch a URL from inside the n8n container. Returns @{ Ok; Text }.
function Probe($url) {
    $js = "fetch(process.argv[1]).then(async r=>{const t=await r.text();if(!r.ok){console.error('HTTP '+r.status);process.exit(1)}process.stdout.write(t)}).catch(e=>{console.error(e.message);process.exit(1)})"
    $out = docker compose exec -T n8n node -e $js $url 2>&1 | Out-String
    @{ Ok = ($LASTEXITCODE -eq 0); Text = $out.Trim() }
}

Write-Host 'Containers:'
foreach ($svc in 'n8n', 'n8n-runners', 'ollama', 'comfyui') {
    $state = (docker compose ps --format '{{.State}} {{.Health}}' $svc 2>$null | Select-Object -First 1)
    if (-not $state) { Bad "${svc}: not created" }
    elseif ($state -match 'unhealthy') { Bad "${svc}: $state" }
    elseif ($state -match '^running') { Pass "${svc}: $state" }
    else { Bad "${svc}: $state" }
}

Write-Host 'Endpoints (from inside n8n):'
$r = Probe 'http://127.0.0.1:5678/healthz'
if ($r.Ok) { Pass 'n8n /healthz' } else { Bad "n8n /healthz: $($r.Text)" }

$r = Probe 'http://ollama:11434/api/tags'
if ($r.Ok) {
    Pass 'Ollama reachable at http://ollama:11434'
    $models = 'gemma4:e2b phi4-mini:latest qwen2.5:1.5b'
    $line = Get-Content .env -ErrorAction SilentlyContinue | Where-Object { $_ -match '^OLLAMA_MODELS=' } | Select-Object -First 1
    if ($line) { $models = ($line -replace '^OLLAMA_MODELS=', '').Trim('"') }
    foreach ($m in ($models -split '\s+' | Where-Object { $_ })) {
        if ($r.Text.Contains("""$m""")) { Pass "model $m" } else { Bad "model $m not pulled (run scripts\post-setup.ps1)" }
    }
} else { Bad "Ollama: $($r.Text)" }

$r = Probe 'http://comfyui:8188/object_info/CheckpointLoaderSimple'
if ($r.Ok) {
    if ($r.Text -match '\.safetensors|\.ckpt') { Pass 'ComfyUI reachable, checkpoint installed' }
    else { Bad 'ComfyUI reachable but no checkpoint in comfy\models\checkpoints' }
} else { Bad "ComfyUI at http://comfyui:8188: $($r.Text) (first boot can take several minutes)" }

Write-Host ''
if ($script:fails -eq 0) { Write-Host 'All checks passed.'; exit 0 }
Write-Host "$($script:fails) check(s) failed. See docs\troubleshooting.md."
exit 1
