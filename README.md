# opencode-wx-push

OpenCode 企业微信推送插件。监控 OpenCode 的任务状态，当任务完成或需要权限确认时，通过企业微信应用推送消息到个人微信。

## 如何工作

```
OpenCode ──→ wx-push 插件 ──→ 企业微信 API ──→ 微信插件 ──→ 个人微信
```

插件通过 OpenCode 的 Hook 系统监听三个事件：

| 事件 | 触发时机 | 推送内容 |
|---|---|---|
| `permission.ask` | 需要权限确认 | 工具名 + 请求内容 |
| `session.status` (busy→idle) | 任务执行完成 | 操作摘要（编辑的文件、执行的命令） |
| `tool.execute.after` | 累积操作记录 | 用于生成完成摘要 |

## 安装

### 交互式安装（推荐）

安装过程会提示输入企业微信凭证，自动写入插件目录下的 `.env` 文件。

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
npm install axios dotenv
```

重启 OpenCode 后插件自动加载。

## 配置

### 企业微信准备

1. 注册企业微信（[work.weixin.qq.com](https://work.weixin.qq.com/)）
2. 创建自建应用（应用管理 → 自建 → 创建应用）
3. 获取企业 ID（我的企业 → 企业信息）
4. 获取应用的 AgentId 和 Secret（应用管理 → 点击应用）
5. 配置微信插件（我的企业 → 微信插件 → 邀请关注）

> 员工扫码关注微信插件后，应用消息会同步到个人微信。

### 环境变量

复制 `.env.example` 为 `.env` 并填写：

```bash
cp .env.example .env
```

| 变量 | 说明 | 必需 |
|---|---|---|
| `WX_CORP_ID` | 企业微信企业 ID | ✅ |
| `WX_CORP_SECRET` | 自建应用 Secret | ✅ |
| `WX_AGENT_ID` | 自建应用 AgentId | ✅ |
| `WX_TO_USER` | 接收人，默认 `@all` | ❌ |
| `WX_COOLDOWN_MS` | 完成通知冷却时间(ms)，默认 `60000` | ❌ |
| `WX_PUSH_ENABLED` | 总开关，默认 `true` | ❌ |

插件启动时自动从插件目录下的 `.env` 或工作目录的 `.env` 读取配置。

## 从源码开发

```bash
git clone https://github.com/jesspig/opencode-wx-push.git
cd opencode-wx-push
pnpm install
pnpm typecheck
```

## 技术栈

- [OpenCode Plugin API](https://opencode.ai/docs/plugins/)
- 企业微信服务端 API（`cgi-bin/message/send`）
- TypeScript / axios / dotenv
- 零微信第三方 SDK，直接调用官方 API

## License

MIT
