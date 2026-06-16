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

# ---- Interactive config ----
Write-Host ""
Write-Host "企业微信推送配置（直接回车跳过，后续可修改）" -ForegroundColor Yellow
Write-Host ""

Write-Host "   CorpID: 我的企业 → 企业信息 → 企业ID" -ForegroundColor DarkGray
$WX_CORP_ID = if ($env:WX_CORP_ID) { $env:WX_CORP_ID } else { Read-Host "企业 CorpID [WX_CORP_ID]" }
Write-Host ""

Write-Host "   AgentId: 应用管理 → 自建应用 → 点进应用" -ForegroundColor DarkGray
$WX_AGENT_ID = if ($env:WX_AGENT_ID) { $env:WX_AGENT_ID } else { Read-Host "应用 AgentId [WX_AGENT_ID]" }
Write-Host ""

Write-Host "   Secret:   应用管理 → 自建应用 → 点进应用" -ForegroundColor DarkGray
$WX_CORP_SECRET = if ($env:WX_CORP_SECRET) { $env:WX_CORP_SECRET } else { Read-Host "应用 Secret [WX_CORP_SECRET]" }
$WX_TO_USER = Read-Host "接收成员 UserID，默认 @all"
if (-not $WX_TO_USER) { $WX_TO_USER = "@all" }

# ---- Install ----
Write-Host ""
Write-Host "==> 创建插件目录..." -ForegroundColor Cyan
New-Item -ItemType Directory -Path $PluginsDir -Force | Out-Null

Write-Host "==> 下载插件..." -ForegroundColor Cyan
$PluginPath = Join-Path $PluginsDir $PluginName
Invoke-WebRequest -Uri "$RepoRaw/src/index.ts" -OutFile $PluginPath
Write-Host "    插件文件: $PluginPath"

Write-Host "==> 写入配置..." -ForegroundColor Cyan
$EnvPath = Join-Path $PluginsDir ".env"
@"
WX_CORP_ID=$WX_CORP_ID
WX_CORP_SECRET=$WX_CORP_SECRET
WX_AGENT_ID=$WX_AGENT_ID
WX_TO_USER=$WX_TO_USER
WX_COOLDOWN_MS=60000
WX_PUSH_ENABLED=true
"@ | Set-Content $EnvPath -Encoding UTF8
Write-Host "    配置文件: $EnvPath"

Write-Host "==> 检查依赖..." -ForegroundColor Cyan
$PkgPath = Join-Path $ConfigDir "package.json"
$DepsToAdd = @{ axios = "^1.18.0"; dotenv = "^17.4.2" }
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
  Write-Host "==> 安装依赖 (axios, dotenv)..." -ForegroundColor Cyan
  Push-Location $ConfigDir
  try {
    if (Get-Command bun -ErrorAction SilentlyContinue) {
      bun add axios dotenv
    }
    elseif (Get-Command npm -ErrorAction SilentlyContinue) {
      npm install axios dotenv
    }
    else {
      Write-Host "⚠️  未找到 bun 或 npm，请手动安装依赖: cd $ConfigDir; npm install axios dotenv" -ForegroundColor Yellow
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
Write-Host "     配置文件: $EnvPath"
Write-Host "     重启 opencode 后生效。"
