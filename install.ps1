param()

$ErrorActionPreference = "Stop"

$RepoRaw = "https://raw.githubusercontent.com/jesspig/opencode-wx-push/master"
$PluginName = "opencode-wx-push.ts"

Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "  opencode-wx-push 一键安装" -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""

# ---- Install scope ----
Write-Host "选择安装范围:"
Write-Host "  1) 全局 — 所有项目可用"
Write-Host "  2) 项目 — 仅当前项目可用"
$scope = Read-Host "请输入 (1/2，默认 1)"
if ($scope -eq "2") {
  $ConfigDir = Join-Path (Get-Location) ".opencode"
  Write-Host ""
  Write-Host "  项目安装: $ConfigDir" -ForegroundColor Yellow
} else {
  $ConfigDir = "$env:USERPROFILE\.config\opencode"
  Write-Host ""
  Write-Host "  全局安装: $ConfigDir" -ForegroundColor Yellow
}

$PluginsDir = Join-Path $ConfigDir "plugins"
$EnvFile = Join-Path $ConfigDir ".env"

# ---- Interactive config ----
Write-Host ""
Write-Host "企业微信智能机器人推送配置（直接回车跳过，后续可修改）" -ForegroundColor Yellow
Write-Host ""
Write-Host "  在企业微信管理后台 → 智能机器人 → API模式 → 长连接 获取" -ForegroundColor DarkGray
Write-Host ""

$WX_BOT_ID = Read-Host "BotID [WX_BOT_ID]"
$WX_BOT_SECRET = Read-Host "BotSecret [WX_BOT_SECRET]"
$WX_TO_USER = Read-Host "接收成员 UserID（需先给机器人发过消息，默认当前用户名）"
if (-not $WX_TO_USER) { $WX_TO_USER = $env:USERNAME }

# ---- Install ----
Write-Host ""
Write-Host "==> 创建插件目录..." -ForegroundColor Cyan
New-Item -ItemType Directory -Path $PluginsDir -Force | Out-Null

Write-Host "==> 下载插件..." -ForegroundColor Cyan
$PluginPath = Join-Path $PluginsDir $PluginName
Invoke-WebRequest -Uri "$RepoRaw/src/index.ts" -OutFile $PluginPath
Write-Host "    插件文件: $PluginPath"

Write-Host "==> 写入配置 ($EnvFile)..." -ForegroundColor Cyan

# Merge: keep non-managed lines, replace managed vars
$ManagedVars = @("WX_BOT_ID", "WX_BOT_SECRET", "WX_TO_USER", "WX_COOLDOWN_MS", "WX_PUSH_ENABLED")
$Lines = if (Test-Path $EnvFile) { Get-Content $EnvFile } else { @() }
$Lines = $Lines | Where-Object {
  $key = ($_ -split '=', 2)[0].Trim()
  $key -notin $ManagedVars -and $_ -ne ""
}
$NewLines = @()
if ($WX_BOT_ID)     { $NewLines += "WX_BOT_ID=$WX_BOT_ID" }
if ($WX_BOT_SECRET) { $NewLines += "WX_BOT_SECRET=$WX_BOT_SECRET" }
$NewLines += "WX_TO_USER=$WX_TO_USER"
$NewLines += "WX_COOLDOWN_MS=60000"
$NewLines += "WX_PUSH_ENABLED=true"
($Lines + $NewLines) | Set-Content $EnvFile -Encoding UTF8

Write-Host "    配置文件: $EnvFile"

Write-Host "==> 检查依赖..." -ForegroundColor Cyan
$PkgPath = Join-Path $ConfigDir "package.json"
$DepsToAdd = @{ ws = "^8.18.2"; dotenv = "^17.4.2" }
$NeedsInstall = $false

if (-not (Test-Path $PkgPath)) {
  @{ dependencies = @{} } | ConvertTo-Json -Depth 10 | Set-Content $PkgPath -Encoding UTF8
  $NeedsInstall = $true
}

$Pkg = Get-Content $PkgPath -Raw | ConvertFrom-Json
if (-not $Pkg.dependencies) { $Pkg.dependencies = @{} }
foreach ($dep in $DepsToAdd.Keys) {
  if (-not $Pkg.dependencies.$dep) {
    $Pkg.dependencies | Add-Member -NotePropertyName $dep -NotePropertyValue $DepsToAdd[$dep]
    $NeedsInstall = $true
  }
}
if ($NeedsInstall) {
  $Pkg | ConvertTo-Json -Depth 10 | Set-Content $PkgPath -Encoding UTF8
  Write-Host "==> 安装依赖 (ws, dotenv)..." -ForegroundColor Cyan
  Push-Location $ConfigDir
  try {
    if (Get-Command bun -ErrorAction SilentlyContinue) {
      bun add ws dotenv
    }
    elseif (Get-Command npm -ErrorAction SilentlyContinue) {
      npm install ws dotenv
    }
    else {
      Write-Host "⚠️  未找到 bun 或 npm，请手动安装依赖: cd $ConfigDir; npm install ws dotenv" -ForegroundColor Yellow
    }
  }
  finally {
    Pop-Location
  }
}
else {
  Write-Host "    依赖已就绪，跳过安装" -ForegroundColor Gray
}

Write-Host ""
Write-Host "  ✅ 安装完成！" -ForegroundColor Green
Write-Host "     插件文件: $PluginPath"
Write-Host "     配置文件: $EnvFile"
Write-Host ""
Write-Host "  ⚠️  使用前需先在微信中给智能机器人发一条消息，之后即可接收推送" -ForegroundColor Yellow
Write-Host "     重启 opencode 后生效。" -ForegroundColor Gray
