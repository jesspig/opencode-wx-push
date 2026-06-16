# opencode-wx-push

OpenCode 企业微信推送插件。监控 OpenCode 的任务状态，当任务完成或需要权限确认时，通过企业微信智能机器人推送消息到个人微信。

## 如何工作

```
OpenCode ──→ wx-push 插件 ──→ 智能机器人 WebSocket ──→ 微信插件 ──→ 个人微信
```

插件通过 OpenCode 的 Hook 系统监听三个事件：

| 事件 | 触发时机 | 推送内容 |
|---|---|---|
| `permission.ask` | 需要权限确认 | 工具名 + 请求内容 |
| `session.status` (busy→idle) | 任务执行完成 | 操作摘要（编辑的文件、执行的命令） |
| `tool.execute.after` | 累积操作记录 | 用于生成完成摘要 |

底层使用企业微信智能机器人 API 模式（WebSocket 长连接），不依赖 IP 白名单，无需公网服务器。

## 安装

### 交互式安装（推荐）

安装过程会提示输入 BotID 和 Secret，自动写入 OpenCode 配置根目录下的 `.env` 文件。

```bash
# macOS / Linux
curl -fsSL https://raw.githubusercontent.com/jesspig/opencode-wx-push/master/install.sh | bash

# Windows PowerShell
irm https://raw.githubusercontent.com/jesspig/opencode-wx-push/master/install.ps1 | iex
```

### 手动安装

```bash
# 1. 复制插件文件
mkdir -p ~/.config/opencode/plugins
cp src/index.ts ~/.config/opencode/plugins/opencode-wx-push.ts

# 2. 安装依赖
cd ~/.config/opencode
npm install ws dotenv
```

重启 OpenCode 后插件自动加载。

## 配置

### 企业微信准备

1. 注册企业微信（[work.weixin.qq.com](https://work.weixin.qq.com/)）
2. 创建智能机器人（管理后台 → 智能机器人 → API 模式 → 长连接）
3. 获取 BotID 和 Secret
4. 配置微信插件（我的企业 → 微信插件 → 邀请关注）

> 员工扫码关注微信插件后，可在个人微信中与机器人对话并接收推送。

### 使用前须知

- 用户需先在微信中**给机器人发至少一条消息**，之后机器人才能主动推送
- 插件启动后会自动识别发送消息的用户并保存，后续重启无需重复配置

### 环境变量

复制 `.env.example` 到 OpenCode 配置根目录（`~/.config/opencode/.env` 或 `.opencode/.env`）：

| 变量 | 说明 | 必需 |
|---|---|---|
| `WX_BOT_ID` | 智能机器人 BotID | ✅ |
| `WX_BOT_SECRET` | 智能机器人 Secret | ✅ |
| `WX_TO_USER` | 接收人 UserID，留空则自动识别 | ❌ |
| `WX_COOLDOWN_MS` | 完成通知冷却时间(ms)，默认 `60000` | ❌ |
| `WX_PUSH_ENABLED` | 总开关，默认 `true` | ❌ |

插件启动时优先从 OpenCode 配置根目录加载 `.env`，其次从工作目录加载。

## 从源码开发

```bash
git clone https://github.com/jesspig/opencode-wx-push.git
cd opencode-wx-push
pnpm install
pnpm typecheck
```

## 技术栈

- [OpenCode Plugin API](https://opencode.ai/docs/plugins/)
- 企业微信智能机器人 WebSocket API（`aibot_send_msg`）
- TypeScript / ws / dotenv
- 零 HTTP 轮询，纯 WebSocket 长连接

## License

MIT
