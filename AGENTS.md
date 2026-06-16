# opencode-wx-push

This is an [OpenCode plugin](https://opencode.ai/docs/plugins/) — a single-file TypeScript module loaded by OpenCode's plugin system. It is NOT a standalone application.

## Commands

```bash
pnpm typecheck   # tsc --noEmit, the only verification step
pnpm install     # first setup after clone
```

No test runner, no build step, no dev server. TypeScript checking is the full CI.

## Architecture

- **Entrypoint**: `src/index.ts` — exports `WxPushPlugin` as named + default export
- **Hooks used**: `permission.ask`, `event` (session.status), `tool.execute.after`
- **API**: WebSocket long-connection to `wss://openws.work.weixin.qq.com`, using 企业微信智能机器人 API 模式 with `aibot_send_msg` for proactive push. Zero HTTP polling.
- **Config**: loaded from `process.env` at plugin init; `dotenv.config()` first tries `.env` in the OpenCode config root (parent of `plugins/`, i.e. `~/.config/opencode/` or `<project>/.opencode/`), then falls back to `process.cwd()` (for development convenience)
- **Auto-user persistence**: when a user sends a message to the bot, the plugin saves `from.userid` to `.wx-push-user` in the config root. On next startup, it reads this file if `WX_TO_USER` is unset.

## Type quirks

`Event` and `Permission` types exist in `@opencode-ai/sdk` but are **not re-exported** by `@opencode-ai/plugin`. The plugin defines minimal inline interfaces for the discriminated union shapes it consumes (`SessionStatusEvent`, `PermissionEvent`), casting through `unknown` where needed.

`session.status` event's `status` field is a **`SessionStatus` object** (`{ type: "idle" }` / `{ type: "busy" }`), **not a string**. Comparing it against `"idle"` directly will always fail — use `status.type`.

## Protocol gotchas

- **Subscribe field name**: the body field is `secret`, **not** `bot_secret`. Using `bot_secret` yields `errcode: 600015`.
- **Success indicator**: the WS protocol uses `errcode: 0` for success, **not** `status: 200`.
- **Bun compatibility**: `ws` on Bun passes `ArrayBuffer` in the `message` event, not `Buffer`. Use `instanceof ArrayBuffer` — do NOT use `String(data)` which produces `"[object ArrayBuffer]"`.
- **Heartbeat**: send `"ping"` every 30s over the WS; server replies with `"pong"`.

## Deployment

Plugin file goes to `~/.config/opencode/plugins/opencode-wx-push.ts` (global) or `.opencode/plugins/opencode-wx-push.ts` (per-project). Dependencies (`ws`, `dotenv`) must be declared in the config directory's `package.json` — OpenCode runs `bun install` at startup. The `install.sh` / `install.ps1` scripts offer this choice interactively.

## Env vars

| Variable | Required | Default |
|---|---|---|
| `WX_BOT_ID` | yes | — |
| `WX_BOT_SECRET` | yes | — |
| `WX_TO_USER` | no | auto-detected from `.wx-push-user` or incoming message |
| `WX_COOLDOWN_MS` | no | `60000` |
| `WX_PUSH_ENABLED` | no | `true` |

## Repo structure

```
src/index.ts       # plugin source (single file)
install.sh         # Linux/macOS deploy script
install.ps1        # Windows deploy script
.env.example       # env template (copy to .env)
```

Changes to plugin logic go in `src/index.ts` only. The install scripts and README are documentation artifacts.
