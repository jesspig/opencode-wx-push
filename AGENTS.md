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
- **API**: direct HTTPS calls to `qyapi.weixin.qq.com` via axios, zero WeChat SDKs
- **Config**: loaded from `process.env` at plugin init; `dotenv.config()` first tries `.env` in the plugin's own directory (for deployed installs), then falls back to `process.cwd()` (for development convenience)

## Type quirks

`Event` and `Permission` types exist in `@opencode-ai/sdk` but are **not re-exported** by `@opencode-ai/plugin`. The plugin defines minimal inline interfaces for the discriminated union shapes it consumes (`SessionStatusEvent`, `PermissionEvent`), casting through `unknown` where needed.

## Deployment

Plugin file goes to `~/.config/opencode/plugins/opencode-wx-push.ts` (global) or `.opencode/plugins/opencode-wx-push.ts` (per-project). Dependencies (`axios`, `dotenv`) must be declared in the config directory's `package.json` — OpenCode runs `bun install` at startup. The `install.sh` / `install.ps1` scripts offer this choice interactively.

## Env vars

| Variable | Required | Default |
|---|---|---|
| `WX_CORP_ID` | yes | — |
| `WX_CORP_SECRET` | yes | — |
| `WX_AGENT_ID` | yes | — |
| `WX_TO_USER` | no | `@all` |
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
