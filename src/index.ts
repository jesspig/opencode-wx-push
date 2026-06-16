import type { Plugin } from "@opencode-ai/plugin"
import dotenv from "dotenv"
import WebSocket from "ws"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"
import { randomUUID } from "node:crypto"
import { readFileSync, writeFileSync, existsSync } from "node:fs"

const pluginDir = dirname(fileURLToPath(import.meta.url))
dotenv.config({ path: join(pluginDir, "..", ".env") })
dotenv.config()

// --- Minimal inline types (not exported from @opencode-ai/plugin) ---

type SessionStatus =
  | { type: "idle" }
  | { type: "busy" }
  | { type: "retry"; attempt: number; message: string; next: number }

interface SessionStatusEvent {
  type: "session.status"
  properties: { sessionID: string; status: SessionStatus }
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
  botId: string
  botSecret: string
  toUser: string
  enabled: boolean
  cooldownMs: number
}

function loadConfig(): Config | null {
  const botId = process.env.WX_BOT_ID
  const botSecret = process.env.WX_BOT_SECRET
  if (!botId || !botSecret) return null
  return {
    botId,
    botSecret,
    toUser: process.env.WX_TO_USER || "me",
    enabled: process.env.WX_PUSH_ENABLED !== "false",
    cooldownMs: Number(process.env.WX_COOLDOWN_MS) || 60000,
  }
}

// --- WebSocket Bot Client ---

class WxBotClient {
  private ws: WebSocket | null = null
  private config: Config
  private authenticated = false
  private closed = false
  private reconnectTimer: ReturnType<typeof setTimeout> | null = null
  private heartbeatTimer: ReturnType<typeof setInterval> | null = null
  private messageQueue: Array<{ chatid: string; body: unknown }> = []
  private retryCount = 0
  private connectResolve: (() => void) | null = null
  private connectTimer: ReturnType<typeof setTimeout> | null = null
  private targetUser = ""
  private onUserMessage: ((userid: string) => void) | null = null

  constructor(config: Config, initialUser = "", onUserMessage?: (userid: string) => void) {
    this.config = config
    this.targetUser = initialUser
    this.onUserMessage = onUserMessage ?? null
  }

  connect(): void {
    this.closed = false
    this.ws = new WebSocket("wss://openws.work.weixin.qq.com")

    this.ws.on("open", () => {
      this.send({
        cmd: "aibot_subscribe",
        headers: { req_id: randomUUID() },
        body: {
          bot_id: this.config.botId,
          secret: this.config.botSecret,
        },
      })
    })

    this.ws.on("message", (data, isBinary) => {
      let text: string
      if (data instanceof Buffer) {
        text = data.toString()
      } else if (data instanceof ArrayBuffer) {
        text = new TextDecoder().decode(data)
      } else if (Array.isArray(data)) {
        text = Buffer.concat(data).toString()
      } else {
        text = String(data)
      }
      if (text === "pong") return

      try {
        const msg = JSON.parse(text)
        if (msg.errcode === 0) {
          if (!this.authenticated) {
            this.authenticated = true
            this.retryCount = 0
            this.startHeartbeat()
            if (this.targetUser) this.flushQueue()
            if (this.connectResolve) this.connectResolve()
          }
        } else if (msg.cmd === "aibot_msg_callback") {
          const userid = msg.body?.from?.userid
          if (userid) {
            this.targetUser = userid
            this.onUserMessage?.(userid)
            this.flushQueue()
          }
        } else {
          console.error(`[wx-push] WS 错误: ${JSON.stringify(msg)}`)
        }
      } catch (e) {
        console.error(`[wx-push] WS 消息解析失败: ${text.substring(0, 200)}`, e)
      }
    })

    this.ws.on("close", () => {
      this.authenticated = false
      this.stopHeartbeat()
      if (!this.closed) this.scheduleReconnect()
    })

    this.ws.on("error", (err) => {
      console.error(`[wx-push] WS 连接错误: ${err.message}`)
    })

    this.connectTimer = setTimeout(() => {
      if (!this.authenticated && this.connectResolve) this.connectResolve()
    }, 8000)
  }

  async waitReady(): Promise<void> {
    if (this.authenticated) return
    return new Promise((resolve) => {
      this.connectResolve = resolve
    })
  }

  private send(data: unknown): void {
    if (this.ws?.readyState === WebSocket.OPEN) {
      this.ws.send(JSON.stringify(data))
    }
  }

  private sendMsg(chatid: string, body: unknown): void {
    this.send({
      cmd: "aibot_send_msg",
      headers: { req_id: randomUUID() },
      body: { chatid, chat_type: 1, ...(body as Record<string, unknown>) },
    })
  }

  async sendMessage(chatid: string, body: unknown): Promise<void> {
    const target = chatid || this.targetUser
    if (!target) return
    if (!this.authenticated) {
      this.messageQueue.push({ chatid: target, body })
      return
    }
    this.sendMsg(target, body)
  }

  private flushQueue(): void {
    for (const q of this.messageQueue) {
      this.sendMsg(q.chatid, q.body)
    }
    this.messageQueue = []
  }

  private startHeartbeat(): void {
    this.stopHeartbeat()
    this.heartbeatTimer = setInterval(() => {
      if (this.ws?.readyState === WebSocket.OPEN) this.ws.send("ping")
    }, 30000)
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimer) {
      clearInterval(this.heartbeatTimer)
      this.heartbeatTimer = null
    }
  }

  private scheduleReconnect(): void {
    const delay = Math.min(1000 * 2 ** this.retryCount, 30000)
    this.retryCount++
    console.log(`[wx-push] ${delay}ms 后重连...`)
    this.reconnectTimer = setTimeout(() => this.connect(), delay)
  }

  disconnect(): void {
    this.closed = true
    this.stopHeartbeat()
    if (this.reconnectTimer) clearTimeout(this.reconnectTimer)
    if (this.connectTimer) clearTimeout(this.connectTimer)
    this.ws?.close()
  }
}

// --- State tracking ---

interface ToolRecord {
  tool: string
  args: unknown
  title: string
  time: number
}

interface SessionState {
  status: SessionStatus
  activities: ToolRecord[]
  notifiedAt: number
}

const sessions = new Map<string, SessionState>()

function sessionState(id: string): SessionState {
  let s = sessions.get(id)
  if (!s) {
    s = { status: { type: "idle" }, activities: [], notifiedAt: 0 }
    sessions.set(id, s)
  }
  return s
}

function summaryLines(activities: ToolRecord[]): string[] {
  if (!activities.length) return []
  const lines: string[] = []
  for (const a of activities) {
    const fp = (a.args as Record<string, unknown>)?.filePath
    const cmd = (a.args as Record<string, unknown>)?.command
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
    console.warn("[wx-push] 环境变量 WX_BOT_ID / WX_BOT_SECRET 未设置，插件跳过")
    return {}
  }

  console.log("[wx-push] 企业微信智能机器人推送插件已加载")

  const cfg: Config = config
  const configRoot = join(pluginDir, "..")
  const userFile = join(configRoot, ".wx-push-user")

  // Load persisted userid if not explicitly configured
  let autoUser = ""
  if (!cfg.toUser || cfg.toUser === "me") {
    try {
      if (existsSync(userFile)) autoUser = readFileSync(userFile, "utf-8").trim()
    } catch { /* ignore */ }
  }

  const client = new WxBotClient(cfg, autoUser || cfg.toUser, (userid) => {
    try { writeFileSync(userFile, userid, "utf-8") } catch { /* ignore */ }
    console.log(`[wx-push] 已自动识别用户: ${userid}`)
  })

  // Start connection (non-blocking)
  client.connect()

  function send(content: string) {
    if (!cfg.enabled) return
    client.sendMessage("", {
      msgtype: "markdown",
      markdown: { content },
    }).catch((err: unknown) => {
      console.error(`[wx-push] 推送失败: ${(err as Error)?.message ?? err}`)
    })
  }

  return {
    "permission.ask": async (input) => {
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
      send(content)
    },

    event: async (input) => {
      const ev = input.event as unknown as SessionStatusEvent
      if (ev.type !== "session.status" || !ev.properties) return
      const { sessionID, status } = ev.properties
      if (!sessionID || !status) return

      const state = sessionState(sessionID)
      const prev = state.status
      state.status = status

      if (prev?.type === "busy" && status?.type === "idle") {
        const now = Date.now()
        if (now - state.notifiedAt < cfg.cooldownMs) return
        state.notifiedAt = now

        const items = summaryLines(state.activities)
        const lines: string[] = [`**✅ OpenCode 任务完成**`]
        if (items.length) lines.push("", "📝 **操作摘要**:", ...items)
        lines.push("", `> 会话 #${sessionID.substring(0, 8)}`)
        send(lines.join("\n"))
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
