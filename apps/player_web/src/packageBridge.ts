import type { Snapshot } from './lobby'

const forbidden = new Set([
  'playerId',
  'actorId',
  'role',
  'seatIndex',
  'isHost',
  'permissions',
  'hostId',
])
export function packageAction(s: Snapshot, data: unknown) {
  if (s.status !== 'playing' || !data || typeof data !== 'object' || Object.keys(data).length !== 5)
    return
  const { kind, matchId, phaseId, type, params } = data as Record<string, unknown>
  if (
    kind !== 'play' ||
    !s.matchId ||
    !s.phaseId ||
    matchId !== s.matchId ||
    phaseId !== s.phaseId ||
    typeof type !== 'string' ||
    !/^[a-zA-Z][a-zA-Z0-9_]{0,47}$/.test(type) ||
    !params ||
    Array.isArray(params) ||
    typeof params !== 'object' ||
    Object.keys(params).some((k) => forbidden.has(k))
  )
    return
  try {
    const json = JSON.stringify(params)
    if (new TextEncoder().encode(json).length > 8192) return
    const parsed = JSON.parse(json)
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed))
      return { type, params: parsed }
  } catch {
    return
  }
}

export function packageSnapshot(s: Snapshot, me: string, pending: boolean) {
  const {
    matchId,
    phaseId,
    status,
    phase,
    deadline,
    remainingMs,
    serverOffsetMs,
    players,
    publicState,
    privateState,
    result,
    departedIds,
  } = s
  return {
    kind: 'snapshot',
    me,
    pending,
    matchId,
    phaseId,
    status,
    phase,
    deadline,
    remainingMs,
    serverOffsetMs,
    players,
    publicState,
    privateState,
    result,
    departedIds,
  }
}
