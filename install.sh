#!/usr/bin/env bash
set -euo pipefail

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/jesspig/opencode-wx-push/master}"
PLUGIN_NAME="opencode-wx-push.ts"

echo "=========================================="
echo "  opencode-wx-push 一键安装"
echo "=========================================="
echo ""

# ---- Install scope ----
echo "选择安装范围:"
echo "  1) 全局 — 所有项目可用 (~/.config/opencode/plugins/)"
echo "  2) 项目 — 仅当前项目可用 (.opencode/plugins/)"
read -rp "请输入 (1/2，默认 1): " SCOPE
SCOPE="${SCOPE:-1}"

if [ "$SCOPE" = "2" ]; then
  CONFIG_DIR="$(pwd)/.opencode"
  echo ""
  echo "  项目安装: $CONFIG_DIR"
else
  CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
  echo ""
  echo "  全局安装: $CONFIG_DIR"
fi

PLUGINS_DIR="$CONFIG_DIR/plugins"

# ---- Interactive config ----
echo ""
echo "企业微信推送配置（直接回车跳过，后续可修改）"
echo ""

echo "   CorpID: 我的企业 → 企业信息 → 企业ID"
read -rp "企业 CorpID [WX_CORP_ID]: " WX_CORP_ID
echo ""

echo "   AgentId: 应用管理 → 自建应用 → 点进应用"
read -rp "应用 AgentId [WX_AGENT_ID]: " WX_AGENT_ID
echo ""

echo "   Secret:  应用管理 → 自建应用 → 点进应用"
read -rp "应用 Secret [WX_CORP_SECRET]: " WX_CORP_SECRET
read -rp "接收成员 UserID，默认 @all: " WX_TO_USER
WX_TO_USER="${WX_TO_USER:-@all}"

# ---- Install ----
echo ""
echo "==> 创建插件目录..."
mkdir -p "$PLUGINS_DIR"

echo "==> 下载插件..."
curl -fsSL "$REPO_RAW/src/index.ts" -o "$PLUGINS_DIR/$PLUGIN_NAME"
echo "    插件文件: $PLUGINS_DIR/$PLUGIN_NAME"

echo "==> 写入配置..."
cat > "$PLUGINS_DIR/.env" << EOF
WX_CORP_ID=${WX_CORP_ID}
WX_CORP_SECRET=${WX_CORP_SECRET}
WX_AGENT_ID=${WX_AGENT_ID}
WX_TO_USER=${WX_TO_USER}
WX_COOLDOWN_MS=60000
WX_PUSH_ENABLED=true
EOF
echo "    配置文件: $PLUGINS_DIR/.env"

echo "==> 检查依赖..."
PKG="$CONFIG_DIR/package.json"
NEEDS_INSTALL=false
if [ ! -f "$PKG" ]; then
  echo '{"dependencies":{}}' > "$PKG"
  NEEDS_INSTALL=true
fi

CHANGED=$(node -e "
const fs = require('fs');
const pkg = JSON.parse(fs.readFileSync('$PKG', 'utf-8'));
pkg.dependencies = pkg.dependencies || {};
const deps = { axios: '^1.18.0', dotenv: '^17.4.2' };
let changed = false;
for (const [k, v] of Object.entries(deps)) {
  if (!pkg.dependencies[k]) {
    pkg.dependencies[k] = v;
    changed = true;
  }
}
if (changed) {
  fs.writeFileSync('$PKG', JSON.stringify(pkg, null, 2) + '\n');
  console.log('changed');
}
" 2>/dev/null)

if [ "$CHANGED" = "changed" ]; then
  NEEDS_INSTALL=true
fi

if [ "$NEEDS_INSTALL" = true ]; then
  echo "==> 安装依赖 (axios, dotenv)..."
  cd "$CONFIG_DIR"
  if command -v bun &>/dev/null; then
    bun add axios dotenv
  elif command -v npm &>/dev/null; then
    npm install axios dotenv
  else
    echo "⚠️  未找到 bun 或 npm，请手动安装依赖: cd $CONFIG_DIR && npm install axios dotenv"
  fi
else
  echo "    依赖已就绪，跳过安装"
fi

echo ""
echo "  ✅ 安装完成！"
echo "     插件文件: $PLUGINS_DIR/$PLUGIN_NAME"
echo "     配置文件: $PLUGINS_DIR/.env"
echo "     重启 opencode 后生效。"
