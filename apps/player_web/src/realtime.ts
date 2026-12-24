import { acceptSnapshot, requestId, timing } from './lobby.ts'
import type { Envelope, Identity, Snapshot, Timing } from './lobby.ts'

export class ApiError extends Error {
  code: string
  constructor(code: string, message: string) {
    super(message)
    this.code = code
  }
}

// Only used before the first reply (including tabs saved by version 0.2).
const defaults: Timing = {
  handshakeMs: 5000,
  heartbeatMs: 10000,
  timeoutMs: 30000,
  reconnectWindowMs: 125 * 60 * 1000,
  retryBaseMs: 1000,
  retryMaxMs: 8000,
}
const maxBytes = 128 * 1024
const encoder = new TextEncoder()
function record(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value)
}
function integer(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0
}

function validMatch(p: Record<string, unknown>) {
  if (p.status !== 'playing' && p.status !== 'paused' && p.status !== 'finished') return true
  return (
    typeof p.matchId === 'string' &&
    p.matchId.length > 0 &&
    typeof p.phaseId === 'string' &&
    p.phaseId.length > 0 &&
    [p.phase, p.gameId, p.gameVersion, p.contentVersion].every(
      (v) => v === undefined || typeof v === 'string',
    ) &&
    [p.deadline, p.remainingMs].every((v) => v == null || integer(v)) &&
    (p.departedIds === undefined ||
      (Array.isArray(p.departedIds) && p.departedIds.every((id) => typeof id === 'string')))
  )
}

function validPayload(type: string, p: Record<string, unknown>) {
  switch (type) {
    case 'session.accepted':
      return typeof p.playerId === 'string' && !!timing(p)
    case 'room.snapshot':
      return (
        Array.isArray(p.players) &&
        integer(p.maxPlayers) &&
        p.maxPlayers <= 10 &&
        p.players.length <= p.maxPlayers &&
        typeof p.isLocked === 'boolean' &&
        typeof p.status === 'string' &&
        (p.hostMode === 'player' || p.hostMode === 'spectator') &&
        p.hostViewState === null &&
        validMatch(p) &&
        p.players.every(
          (player) =>
            record(player) &&
            typeof player.playerId === 'string' &&
            typeof player.nickname === 'string' &&
            typeof player.avatarId === 'string' &&
            integer(player.seatIndex) &&
            typeof player.isReady === 'boolean' &&
            (player.connectionStatus === 'connected' || player.connectionStatus === 'disconnected'),
        )
      )
    case 'session.pong':
      return integer(p.serverTime)
    case 'session.error':
      return typeof p.errorCode === 'string' && typeof p.message === 'string'
    case 'room.closed':
    case 'session.reconnect_required':
    case 'session.ended':
      return typeof p.reason === 'string'
    case 'room.action_result':
    case 'game.action_result':
      return typeof p.applied === 'boolean' && integer(p.stateVersion)
    case 'game.public_state':
    case 'game.private_state':
    case 'game.host_view_state':
      return typeof p.matchId === 'string' && typeof p.phaseId === 'string' && 'view' in p
    default:
      return false
  }
}

export function decodeServer(raw: unknown, room: string): Envelope | null {
  if (typeof raw !== 'string' || raw.length > maxBytes || encoder.encode(raw).length > maxBytes)
    return null
  try {
    const m = JSON.parse(raw)
    if (
      !record(m) ||
      m.protocolVersion !== 1 ||
      m.roomId !== room ||
      !integer(m.stateVersion) ||
      !integer(m.timestamp) ||
      typeof m.type !== 'string' ||
      !(m.requestId === null || typeof m.requestId === 'string') ||
      !record(m.payload) ||
      !validPayload(m.type, m.payload)
    )
      return null
    return m as Envelope
  } catch {
    return null
  }
}

type Hooks = {
  open: () => WebSocket
  recover: (version: number) => Promise<Partial<Timing> & { playerId: string; roomId: string }>
  state: (s: { lobby: Snapshot | null; connected: boolean; pending: boolean; note: string }) => void
  end: (message: string) => void
}
type Timer = ReturnType<typeof setTimeout>

const expired = '席位恢复已过期，请重新扫码或输入加入凭证。'
function terminal(code: string) {
  switch (code) {
    case 'SESSION_REPLACED':
      return '已在其他页面连接。'
    case 'PLAYER_KICKED':
      return '你已被房主移出房间。'
    case 'ROOM_CLOSED':
      return '房主已关闭房间'
    case 'UNSUPPORTED_PROTOCOL':
      return '版本不匹配，请刷新页面或重新扫码。'
    case 'ROOM_NOT_FOUND':
    case 'SESSION_EXPIRED':
      return expired
  }
}

export class Realtime {
  private identity: Identity
  private hooks: Hooks
  private policy: Timing
  private generation = 0
  private stopped = false
  private socket?: WebSocket
  private version = 0
  private lobby: Snapshot | null = null
  private connected = false
  private hello = ''
  private accepted = false
  private pending = ''
  private retryCount = 0
  private expires = 0
  private hidden = false
  private lastSignal = 0
  private cutoff?: Timer
  private retry?: Timer
  private heartbeat?: Timer
  private watchdog?: Timer
  private action?: Timer
  private sync?: Timer
  private ping = ''

  constructor(identity: Identity, hooks: Hooks) {
    this.identity = identity
    this.hooks = hooks
    this.policy = identity.timing ?? defaults
  }

  private emit(note = '') {
    this.hooks.state({
      lobby: this.lobby,
      connected: this.connected,
      pending: !!this.pending,
      note,
    })
  }

  private clearPrivate() {
    if (this.lobby?.privateState != null) this.lobby = { ...this.lobby, privateState: null }
  }

  private detach() {
    this.clearPrivate()
    ++this.generation
    clearTimeout(this.retry)
    clearInterval(this.heartbeat)
    clearTimeout(this.watchdog)
    clearTimeout(this.action)
    clearTimeout(this.sync)
    this.sync = undefined
    this.accepted = this.connected = false
    this.pending = this.ping = this.hello = ''
    const ws = this.socket
    this.socket = undefined
    ws?.close()
  }

  stop() {
    this.stopped = true
    this.detach()
    clearTimeout(this.cutoff)
    this.lobby = null
  }

  private end(message: string) {
    if (this.stopped) return
    this.stop()
    this.hooks.end(message)
  }

  private recoveryDeadline() {
    if (this.expires) return
    this.expires = Date.now() + this.policy.reconnectWindowMs
    this.cutoff = setTimeout(() => this.end(expired), this.policy.reconnectWindowMs)
  }

  offline() {
    if (this.connected || this.socket) this.lost()
  }

  visibility(hidden: boolean) {
    const wasHidden = this.hidden
    this.hidden = hidden
    if (this.stopped) return
    if (hidden) {
      if (this.lobby?.privateState != null) {
        this.clearPrivate()
        this.emit()
      }
      clearTimeout(this.retry)
      return
    }
    // A suspended browser may still report OPEN before queued close/timeout events run.
    if (!this.connected || Date.now() - this.lastSignal >= this.policy.timeoutMs) {
      return this.start(true)
    }
    if (wasHidden && this.lobby?.matchId && this.lobby.status !== 'finished') this.requestSync()
  }

  private lost() {
    if (this.stopped) return
    this.detach()
    this.recoveryDeadline()
    const left = this.expires - Date.now()
    if (left <= 0) return this.end(expired)
    if (this.hidden) {
      this.emit('连接中断，返回页面后将自动恢复原席位。')
      return
    }
    const wait = Math.min(this.policy.retryBaseMs * 2 ** this.retryCount, this.policy.retryMaxMs)
    this.retryCount++
    if (wait >= left) {
      this.emit('连接中断，恢复期限即将结束，请立即重试。')
      return
    }
    this.emit(
      `连接中断，${wait / 1000} 秒后第 ${this.retryCount} 次重连。请检查网络和房主是否在前台。`,
    )
    this.retry = setTimeout(() => this.start(true), wait)
  }

  async start(recover: boolean) {
    if (this.stopped) return
    if (this.expires && this.expires <= Date.now()) return this.end(expired)
    this.detach()
    const attempt = this.generation
    this.emit(recover ? '正在恢复原席位…' : '')
    try {
      if (recover) {
        this.recoveryDeadline()
        const reply = await this.hooks.recover(this.version)
        if (attempt !== this.generation) return
        if (reply.playerId !== this.identity.playerId || reply.roomId !== this.identity.roomId)
          return this.end(expired)
        this.policy = timing(reply) ?? this.policy
      }
      const ws = this.hooks.open()
      this.socket = ws
      this.watchdog = setTimeout(() => this.lost(), this.policy.handshakeMs)
      ws.onopen = () => {
        if (this.socket !== ws) return
        this.hello = requestId()
        this.send(
          'session.hello',
          { sessionToken: this.identity.sessionToken, lastStateVersion: this.version },
          this.hello,
        )
      }
      ws.onmessage = (event) => {
        if (this.socket !== ws) return
        const message = decodeServer(event.data, this.identity.roomId)
        if (message) this.receive(message)
      }
      ws.onclose = () => {
        if (this.socket === ws) this.lost()
      }
      ws.onerror = () => {
        if (this.socket === ws) this.lost()
      }
    } catch (e) {
      if (attempt !== this.generation) return
      const reason = e instanceof ApiError && terminal(e.code)
      if (reason) this.end(reason)
      else this.lost()
    }
  }

  private send(type: string, payload: object, id = requestId()) {
    if (this.socket?.readyState !== 1) return this.lost()
    try {
      this.socket.send(
        JSON.stringify({
          protocolVersion: 1,
          requestId: id,
          roomId: this.identity.roomId,
          timestamp: Date.now(),
          type,
          payload,
        }),
      )
    } catch {
      this.lost()
    }
  }

  ready(value: boolean) {
    if (this.lobby?.status === 'waiting') this.write('player.ready', { isReady: value })
  }

  play(actionType: string, params: Record<string, unknown>) {
    const current = this.lobby
    if (this.hidden || current?.status !== 'playing' || !current.matchId || !current.phaseId) return
    this.write('game.action', {
      matchId: current.matchId,
      phaseId: current.phaseId,
      actionType,
      params,
    })
  }

  private write(type: string, payload: object) {
    if (!this.connected || this.pending) return
    this.pending = requestId()
    this.action = setTimeout(() => this.lost(), this.policy.handshakeMs)
    this.emit()
    this.send(type, payload, this.pending)
  }

  private watch() {
    this.lastSignal = Date.now()
    clearTimeout(this.watchdog)
    this.watchdog = setTimeout(() => this.lost(), this.policy.timeoutMs)
  }

  private requestSync() {
    if (this.sync !== undefined) return
    this.sync = setTimeout(() => this.lost(), this.policy.handshakeMs)
    this.send('room.sync', { lastStateVersion: this.version })
  }

  private receive(m: Envelope) {
    const p = m.payload
    switch (m.type) {
      case 'room.closed':
        return this.end('房主已关闭房间')
      case 'session.ended':
        return this.end(terminal(String(p.reason)) ?? expired)
      case 'session.reconnect_required':
        return this.lost()
      case 'session.error': {
        const message = terminal(String(p.errorCode))
        if (message) return this.end(message)
        if (!this.accepted) return this.lost()
        if (this.pending && m.requestId === this.pending) {
          this.pending = ''
          clearTimeout(this.action)
        }
        return this.emit(String(p.message))
      }
      case 'session.accepted':
        if (this.accepted || !this.hello || m.requestId !== this.hello) return
        if (p.playerId !== this.identity.playerId) return this.end(expired)
        this.policy = timing(p)!
        this.accepted = true
        return
    }
    if (!this.accepted) return
    if (acceptSnapshot(m, this.identity.roomId, this.version)) {
      const snapshot = p as Snapshot
      if (!snapshot.players.some((player) => player.playerId === this.identity.playerId))
        return this.end(expired)
      if (
        this.lobby?.matchId !== snapshot.matchId ||
        this.lobby?.phaseId !== snapshot.phaseId ||
        snapshot.status === 'finished'
      ) {
        this.pending = ''
        clearTimeout(this.action)
      }
      if (this.hidden || snapshot.status === 'finished') snapshot.privateState = null
      this.version = m.stateVersion
      if (snapshot.matchId) snapshot.serverOffsetMs = m.timestamp - Date.now()
      this.lobby = snapshot
      clearTimeout(this.sync)
      this.sync = undefined
      if (!this.connected) {
        clearTimeout(this.cutoff)
        this.expires = this.retryCount = 0
        this.connected = true
        this.watch()
        this.heartbeat = setInterval(() => {
          this.ping = requestId()
          this.send('session.ping', {}, this.ping)
        }, this.policy.heartbeatMs)
      }
      return this.emit()
    }
    if (!this.connected) return
    if (m.type === 'session.pong' && this.ping && m.requestId === this.ping) {
      this.ping = ''
      this.watch()
      if (m.stateVersion > this.version) this.requestSync()
      return
    }
    if (
      (m.type === 'room.action_result' || m.type === 'game.action_result') &&
      this.pending &&
      m.requestId === this.pending
    ) {
      clearTimeout(this.action)
      this.pending = ''
      // The subsequent snapshot commits the version. An acknowledgement alone never does.
      this.emit()
      return
    }
    if (m.type !== 'game.public_state' && m.type !== 'game.private_state') return
    if (m.stateVersion > this.version) return this.requestSync()
    if (
      !this.lobby ||
      this.lobby.status === 'finished' ||
      (this.hidden && m.type === 'game.private_state') ||
      !this.lobby.matchId ||
      m.stateVersion !== this.version ||
      p.matchId !== this.lobby.matchId ||
      p.phaseId !== this.lobby.phaseId
    )
      return
    this.lobby = {
      ...this.lobby,
      [m.type === 'game.public_state' ? 'publicState' : 'privateState']: p.view,
    }
    this.emit()
  }
}
