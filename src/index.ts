import type { Plugin } from "@opencode-ai/plugin"
import axios from "axios"
import dotenv from "dotenv"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"

const pluginDir = dirname(fileURLToPath(import.meta.url))
dotenv.config({ path: join(pluginDir, ".env") })
dotenv.config()

// --- Minimal inline types (not exported from @opencode-ai/plugin) ---

interface SessionStatusEvent {
  type: "session.status"
  properties: { sessionID: string; status: string }
}

interface PermissionEvent {
  id: string
  type: string
  pattern?: string | string[]
  sessionID: string
  messageID: string
  callID?: string
  title: string
  metadata: Record<string, unknown>
  time: { created: number }
}

// --- Config ---

interface Config {
  corpId: string
  corpSecret: string
  agentId: number
  toUser: string
  enabled: boolean
  cooldownMs: number
}

function loadConfig(): Config | null {
  const corpId = process.env.WX_CORP_ID
  const corpSecret = process.env.WX_CORP_SECRET
  const agentId = process.env.WX_AGENT_ID
  if (!corpId || !corpSecret || !agentId) return null
  return {
    corpId,
    corpSecret,
    agentId: Number(agentId),
    toUser: process.env.WX_TO_USER || "@all",
    enabled: process.env.WX_PUSH_ENABLED !== "false",
    cooldownMs: Number(process.env.WX_COOLDOWN_MS) || 60000,
  }
}

// --- WeCom API ---

interface TokenCache {
  token: string
  expiresAt: number
}

let tokenCache: TokenCache | null = null

async function getAccessToken(config: Config): Promise<string> {
  if (tokenCache && Date.now() < tokenCache.expiresAt - 300_000) {
    return tokenCache.token
  }
  const res = await axios.get("https://qyapi.weixin.qq.com/cgi-bin/gettoken", {
    params: { corpid: config.corpId, corpsecret: config.corpSecret },
  })
  if (res.data.errcode) {
    throw new Error(`gettoken 失败: ${res.data.errmsg}`)
  }
  tokenCache = {
    token: res.data.access_token,
    expiresAt: Date.now() + res.data.expires_in * 1000,
  }
  return res.data.access_token
}

async function sendMessage(config: Config, content: string, msgtype: "text" | "markdown" = "markdown") {
  if (!config.enabled) return
  try {
    const token = await getAccessToken(config)
    const res = await axios.post(
      `https://qyapi.weixin.qq.com/cgi-bin/message/send?access_token=${token}`,
      {
        touser: config.toUser,
        msgtype,
        agentid: config.agentId,
        safe: 0,
        [msgtype]: { content },
      },
    )
    if (res.data.errcode) {
      console.error(`[wx-push] 推送失败 errcode=${res.data.errcode} errmsg=${res.data.errmsg}`)
    }
  } catch (err: any) {
    console.error(`[wx-push] 推送异常: ${err?.message ?? err}`)
  }
}

// --- State tracking ---

interface ToolRecord {
  tool: string
  args: any
  title: string
  time: number
}

interface SessionState {
  status: string
  activities: ToolRecord[]
  notifiedAt: number
}

const sessions = new Map<string, SessionState>()

function sessionState(id: string): SessionState {
  let s = sessions.get(id)
  if (!s) {
    s = { status: "idle", activities: [], notifiedAt: 0 }
    sessions.set(id, s)
  }
  return s
}

function summaryLines(activities: ToolRecord[]): string[] {
  if (!activities.length) return []
  const lines: string[] = []
  for (const a of activities) {
    const fp = a.args?.filePath
    const cmd = a.args?.command
    if (fp) {
      lines.push(`- 编辑 \`${fp}\``)
    } else if (cmd) {
      const short = String(cmd).length > 60 ? String(cmd).substring(0, 60) + "…" : String(cmd)
      lines.push(`- 执行 \`${short}\``)
    } else {
      lines.push(`- 使用 \`${a.tool}\``)
    }
  }
  return lines
}

// --- Plugin ---

export const WxPushPlugin: Plugin = async () => {
  const config = loadConfig()
  if (!config) {
    console.warn("[wx-push] 环境变量 WX_CORP_ID / WX_CORP_SECRET / WX_AGENT_ID 未设置，插件跳过")
    return {}
  }

  console.log("[wx-push] 企业微信推送插件已加载")

  return {
    "permission.ask": async (input, output) => {
      const p = input as unknown as PermissionEvent
      const content = [
        `**🔑 OpenCode 需要你确认权限**`,
        ``,
        `> **工具**: \`${p.type}\``,
        `> **内容**: ${p.title}`,
        `> **会话**: #${p.sessionID.substring(0, 8)}`,
        ``,
        `请在终端中操作确认。`,
      ].join("\n")

      await sendMessage(config, content)
    },

    event: async (input) => {
      const ev = input.event as unknown as SessionStatusEvent
      if (ev.type !== "session.status" || !ev.properties) return
      const { sessionID, status } = ev.properties
      if (!sessionID || !status) return

      const state = sessionState(sessionID)
      const prev = state.status
      state.status = status

      if (prev === "busy" && status === "idle") {
        const now = Date.now()
        if (now - state.notifiedAt < config.cooldownMs) return
        state.notifiedAt = now

        const items = summaryLines(state.activities)
        const lines: string[] = [`**✅ OpenCode 任务完成**`]
        if (items.length) {
          lines.push("", "📝 **操作摘要**:", ...items)
        }
        lines.push("", `> 会话 #${sessionID.substring(0, 8)}`)
        await sendMessage(config, lines.join("\n"))
        state.activities = []
      }
    },

    "tool.execute.after": async (input, output) => {
      const state = sessionState(input.sessionID)
      state.activities.push({
        tool: input.tool,
        args: input.args,
        title: output.title,
        time: Date.now(),
      })
    },
  }
}

export default WxPushPlugin
