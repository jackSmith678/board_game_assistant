import type { Snapshot } from './lobby.ts'

export function countdown(s: Snapshot, now: number) {
  const left =
    s.status === 'paused' ? (s.remainingMs ?? 0) : (s.deadline ?? 0) - now - (s.serverOffsetMs ?? 0)
  return Math.max(0, Math.ceil(left / 1000))
}
