#!/usr/bin/env bash
set -euo pipefail

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/jesspig/opencode-wx-push/main}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
PLUGINS_DIR="$CONFIG_DIR/plugins"

echo "==> Creating plugin directory..."
mkdir -p "$PLUGINS_DIR"

echo "==> Installing push.ts..."
curl -fsSL "$REPO_RAW/src/index.ts" -o "$PLUGINS_DIR/push.ts"

echo "==> Installing dependencies (axios, dotenv)..."
cd "$CONFIG_DIR"
if command -v bun &>/dev/null; then
  bun add axios dotenv
elif command -v npm &>/dev/null; then
  npm install axios dotenv
else
  echo "ERROR: Neither bun nor npm found. Install dependencies manually."
  exit 1
fi

echo ""
echo "  ✅ opencode-wx-push 安装完成！"
echo "     插件文件: $PLUGINS_DIR/push.ts"
echo "     重启 opencode 后生效"
echo ""
echo "     首次使用前配置环境变量:"
echo "     cp .env.example .env  # 编辑填入企业微信凭证"
