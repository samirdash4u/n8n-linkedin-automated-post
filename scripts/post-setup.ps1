<#
Post-install for Windows: download the Ollama models and the ComfyUI checkpoint
the workflow needs, then run the health check. Safe to re-run.
    powershell -ExecutionPolicy Bypass -File .\scripts\post-setup.ps1
#>
# 'Continue', not 'Stop': in Windows PowerShell 5.1, 'Stop' turns any stderr line from
# docker into a terminating error. Exit codes are checked with $LASTEXITCODE instead.
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..')

$models = 'gemma4:e2b phi4-mini:latest qwen2.5:1.5b'
if (Test-Path .env) {
    $line = Get-Content .env | Where-Object { $_ -match '^OLLAMA_MODELS=' } | Select-Object -First 1
    if ($line) { $models = ($line -replace '^OLLAMA_MODELS=', '').Trim('"') }
}

$ckptUrl = 'https://huggingface.co/Comfy-Org/stable-diffusion-v1-5-archive/resolve/main/v1-5-pruned-emaonly-fp16.safetensors'
$ckpt = 'comfy\models\checkpoints\v1-5-pruned-emaonly-fp16.safetensors'

Write-Host 'Waiting for Ollama to be ready...'
$ready = $false
for ($i = 0; $i -lt 60; $i++) {
    docker compose exec -T ollama ollama list *> $null
    if ($LASTEXITCODE -eq 0) { $ready = $true; break }
    Start-Sleep -Seconds 5
}
if (-not $ready) { Write-Host 'Ollama did not become ready; check: docker compose logs ollama' -ForegroundColor Red; exit 1 }

foreach ($m in ($models -split '\s+' | Where-Object { $_ })) {
    Write-Host "Pulling Ollama model $m..."
    docker compose exec -T ollama ollama pull $m
    if ($LASTEXITCODE -ne 0) { Write-Host "Failed to pull $m" -ForegroundColor Red; exit 1 }
}

New-Item -ItemType Directory -Force -Path (Split-Path $ckpt) | Out-Null
if ((Test-Path $ckpt) -and (Get-Item $ckpt).Length -gt 0) {
    Write-Host "ComfyUI checkpoint already present: $ckpt"
} else {
    Write-Host 'Downloading ComfyUI checkpoint (about 2 GB)...'
    # curl.exe ships with Windows 10 1803+ and can resume (-C -); Invoke-WebRequest cannot.
    curl.exe -fL -C - -o "$ckpt.part" $ckptUrl
    if ($LASTEXITCODE -ne 0) { Write-Host 'Download failed; re-run this script to resume.' -ForegroundColor Red; exit 1 }
    Move-Item -Force "$ckpt.part" $ckpt
}

Write-Host ''
& (Join-Path $PSScriptRoot 'healthcheck.ps1')
exit $LASTEXITCODE
