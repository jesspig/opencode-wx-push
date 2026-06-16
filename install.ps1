param(
  [string]$RepoRaw = "https://raw.githubusercontent.com/jesspig/opencode-wx-push/main"
)

$ErrorActionPreference = "Stop"

$ConfigDir = "$env:USERPROFILE\.config\opencode"
$PluginsDir = "$ConfigDir\plugins"

Write-Host "==> Creating plugin directory..." -ForegroundColor Cyan
New-Item -ItemType Directory -Path $PluginsDir -Force | Out-Null

Write-Host "==> Installing push.ts..." -ForegroundColor Cyan
Invoke-WebRequest -Uri "$RepoRaw/src/index.ts" -OutFile "$PluginsDir\push.ts"

Write-Host "==> Installing dependencies (axios, dotenv)..." -ForegroundColor Cyan
Push-Location $ConfigDir
try {
  if (Get-Command bun -ErrorAction SilentlyContinue) {
    bun add axios dotenv
  }
  elseif (Get-Command npm -ErrorAction SilentlyContinue) {
    npm install axios dotenv
  }
  else {
    Write-Host "ERROR: Neither bun nor npm found. Install dependencies manually." -ForegroundColor Red
    exit 1
  }
}
finally {
  Pop-Location
}

Write-Host ""
Write-Host "  ✅ opencode-wx-push 安装完成！" -ForegroundColor Green
Write-Host "     插件文件: $PluginsDir\push.ts"
Write-Host "     重启 opencode 后生效"
Write-Host ""
Write-Host "     首次使用前配置环境变量:"
Write-Host "     cp .env.example .env  # 编辑填入企业微信凭证"
