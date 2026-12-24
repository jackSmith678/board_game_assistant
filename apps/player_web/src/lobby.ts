export type Identity = { roomId: string; playerId: string; roomCode: string; sessionToken: string }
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
}
export type Envelope = {
  protocolVersion: number
  requestId: string | null
  type: string
  roomId: string
  stateVersion: number
  payload: Snapshot & { errorCode?: string; reason?: string; message?: string; playerId?: string }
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
    const { roomId, playerId, sessionToken, roomCode } = JSON.parse(value ?? 'null')
    if (
      [roomId, playerId, sessionToken, roomCode].every((v) => typeof v === 'string' && v.length > 0)
    ) {
      return { roomId, playerId, sessionToken, roomCode }
    }
  } catch {
    /* An empty or damaged tab store cannot grant an identity. */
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
