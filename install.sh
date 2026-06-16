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
ENV_FILE="$CONFIG_DIR/.env"

# ---- Interactive config ----
echo ""
echo "企业微信智能机器人推送配置（直接回车跳过，后续可修改）"
echo ""
echo "  在企业微信管理后台 → 智能机器人 → API模式 → 长连接 获取"
echo ""

read -rp "BotID [WX_BOT_ID]: " WX_BOT_ID
read -rp "BotSecret [WX_BOT_SECRET]: " WX_BOT_SECRET
read -rp "接收成员 UserID（需先给机器人发过消息，默认当前系统用户名）: " WX_TO_USER
WX_TO_USER="${WX_TO_USER:-$USER}"

# ---- Install ----
echo ""
echo "==> 创建插件目录..."
mkdir -p "$PLUGINS_DIR"

echo "==> 下载插件..."
curl -fsSL "$REPO_RAW/src/index.ts" -o "$PLUGINS_DIR/$PLUGIN_NAME"
echo "    插件文件: $PLUGINS_DIR/$PLUGIN_NAME"

echo "==> 写入配置 ($ENV_FILE)..."

# Merge: remove old entries for managed vars, keep everything else
MANAGED="^(WX_BOT_ID|WX_BOT_SECRET|WX_TO_USER|WX_COOLDOWN_MS|WX_PUSH_ENABLED)="
if [ -f "$ENV_FILE" ]; then
  grep -v -E "$MANAGED" "$ENV_FILE" > "${ENV_FILE}.tmp" 2>/dev/null || true
  mv "${ENV_FILE}.tmp" "$ENV_FILE"
else
  touch "$ENV_FILE"
fi

# Append user values (skip empty)
[ -n "$WX_BOT_ID" ]     && echo "WX_BOT_ID=${WX_BOT_ID}" >> "$ENV_FILE"
[ -n "$WX_BOT_SECRET" ] && echo "WX_BOT_SECRET=${WX_BOT_SECRET}" >> "$ENV_FILE"
echo "WX_TO_USER=${WX_TO_USER}" >> "$ENV_FILE"
echo "WX_COOLDOWN_MS=60000"    >> "$ENV_FILE"
echo "WX_PUSH_ENABLED=true"    >> "$ENV_FILE"

echo "    配置文件: $ENV_FILE"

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
const deps = { ws: '^8.18.2', dotenv: '^17.4.2' };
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
  echo "==> 安装依赖 (ws, dotenv)..."
  cd "$CONFIG_DIR"
  if command -v bun &>/dev/null; then
    bun add ws dotenv
  elif command -v npm &>/dev/null; then
    npm install ws dotenv
  else
    echo "⚠️  未找到 bun 或 npm，请手动安装依赖: cd $CONFIG_DIR && npm install ws dotenv"
  fi
else
  echo "    依赖已就绪，跳过安装"
fi

echo ""
echo "  ✅ 安装完成！"
echo "     插件文件: $PLUGINS_DIR/$PLUGIN_NAME"
echo "     配置文件: $ENV_FILE"
echo ""
echo "  ⚠️  使用前需先在微信中给智能机器人发一条消息，之后即可接收推送"
echo "     重启 opencode 后生效。"
