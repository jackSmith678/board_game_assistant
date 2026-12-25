import type { Snapshot } from './lobby.ts'

export type QuizBoard = {
  number: number
  total: number
  prompt: string
  choices: string[]
  correctIndex?: number
  submitted: number
  scores: Record<string, number>
}
export type QuizCard = { selected: number | null; actions: string[] }
export type QuizResult = { winner?: 'aborted'; best?: number; winnerIds?: string[] }

export function canAnswer(s: Snapshot, connected: boolean, pending: boolean) {
  const card = s.privateState as Partial<QuizCard> | null
  return !!(
    connected &&
    !pending &&
    s.matchId &&
    s.phaseId &&
    s.status === 'playing' &&
    s.phase === 'question' &&
    card?.selected === null &&
    Array.isArray(card.actions) &&
    card.actions.includes('answer')
  )
}
export function ranking(scores: Record<string, number>) {
  return Object.entries(scores).sort((a, b) => b[1] - a[1])
}
