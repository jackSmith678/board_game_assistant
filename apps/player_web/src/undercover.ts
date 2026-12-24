import type { Snapshot } from './lobby.ts'

export type Card = { role: 'civilian' | 'spy'; word: string; actions: string[]; targets: string[] }
type Tally = {
  round: number
  runoff: boolean
  counts: Record<string, number>
  abstained: number
  eliminatedId: string | null
}
export type PublicBoard = {
  round: number
  aliveIds: string[]
  speakerId: string | null
  clues: Record<string, string | null>
  candidateIds: string[]
  submitted: number
  tallies: Tally[]
}
export type Outcome = {
  winner: 'civilian' | 'spy' | 'draw' | 'aborted'
  reason: string
  spyId?: string
  commonWord?: string
  spyWord?: string
}

export function myCard(s: Snapshot, connected: boolean): Card | null {
  const card = s.privateState as Partial<Card> | null
  if (!connected || s.status !== 'playing' || !card || !s.matchId || !s.phaseId) return null
  if (
    (card.role !== 'spy' && card.role !== 'civilian') ||
    typeof card.word !== 'string' ||
    !Array.isArray(card.actions) ||
    !Array.isArray(card.targets)
  )
    return null
  return card as Card
}

export function canDescribe(card: Card | null, text: string) {
  return !!card?.actions.includes('describe') && !!text.trim() && Array.from(text).length <= 80
}

export function countdown(s: Snapshot, now: number) {
  const left =
    s.status === 'paused' ? (s.remainingMs ?? 0) : (s.deadline ?? 0) - now - (s.serverOffsetMs ?? 0)
  return Math.max(0, Math.ceil(left / 1000))
}
