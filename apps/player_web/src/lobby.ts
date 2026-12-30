export type Timing = {
  handshakeMs: number
  heartbeatMs: number
  timeoutMs: number
  reconnectWindowMs: number
  retryBaseMs: number
  retryMaxMs: number
}
export function timing(v: Partial<Timing>): Timing | undefined {
  const { handshakeMs, heartbeatMs, timeoutMs, reconnectWindowMs, retryBaseMs, retryMaxMs } = v
  const values = { handshakeMs, heartbeatMs, timeoutMs, reconnectWindowMs, retryBaseMs, retryMaxMs }
  if (
    !Object.values(values).every(
      (n) => typeof n === 'number' && Number.isSafeInteger(n) && n > 0 && n <= 2147483647,
    )
  )
    return
  if (timeoutMs! <= heartbeatMs! || retryBaseMs! > retryMaxMs!) return
  return values as Timing
}
export type Identity = {
  timing?: Timing
  roomId: string
  playerId: string
  roomCode: string
  sessionToken: string
}
export type Player = {
  playerId: string
  nickname: string
  seatIndex: number
  avatarId: string
  isReady: boolean
  connectionStatus: 'connected' | 'disconnected'
}
export type Snapshot = {
  players: Player[]
  maxPlayers: number
  isLocked: boolean
  hostMode: 'player' | 'spectator'
  status: string
  gameId?: string | null
  gameName?: string
  gameRules?: string
  minPlayers?: number
  gameVersion?: string
  contentVersion?: string
  phase?: string
  serverOffsetMs?: number
  deadline?: number | null
  remainingMs?: number | null
  departedIds?: string[]
  result?: unknown
  matchId: string | null
  phaseId: string | null
  publicState: unknown
  privateState: unknown
  hostViewState: null
}
export type Envelope = {
  protocolVersion: number
  requestId: string | null
  type: string
  roomId: string
  stateVersion: number
  timestamp: number
  payload: Record<string, unknown>
}

export const avatars: Record<string, string> = {
  leaf: '🌿',
  sun: '☀️',
  wave: '🌊',
  star: '⭐',
  moon: '🌙',
  fire: '🔥',
}
export function invitation(input: string, origin: string): string {
  let key = input.trim()
  if (/^[0-9]{6}$/.test(key)) return key
  if (key.includes('#')) {
    try {
      const link = new URL(key, origin)
      if (
        link.origin !== origin ||
        link.username ||
        link.password ||
        link.search ||
        link.pathname !== '/'
      )
        return ''
      key = new URLSearchParams(link.hash.slice(1)).get('join') ?? ''
    } catch {
      return ''
    }
  }
  return /^[\w-]{22}$/.test(key) ? key : ''
}
export function readSeat(value: string | null): Identity | null {
  try {
    const { roomId, playerId, sessionToken, roomCode, timing: stored } = JSON.parse(value ?? 'null')
    if (
      typeof roomCode === 'string' &&
      /^[0-9]{6}$/.test(roomCode) &&
      [roomId, playerId, sessionToken].every((v) => typeof v === 'string' && /^[\w-]+$/.test(v))
    ) {
      const policy = stored && timing(stored)
      return {
        roomId,
        playerId,
        sessionToken,
        roomCode,
        ...(policy ? { timing: policy } : {}),
      }
    }
  } catch {
    /* An empty or damaged record cannot grant an identity. */
  }
  return null
}
export function acceptSnapshot(msg: Envelope, room: string, version: number) {
  return (
    msg.type === 'room.snapshot' &&
    msg.protocolVersion === 1 &&
    msg.roomId === room &&
    Number.isSafeInteger(msg.stateVersion) &&
    msg.stateVersion >= version &&
    Array.isArray(msg.payload?.players)
  )
}
export function requestId() {
  return Array.from(crypto.getRandomValues(new Uint8Array(16)), (v) =>
    v.toString(16).padStart(2, '0'),
  ).join('')
}
