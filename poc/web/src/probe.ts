export function replyMatches(raw: string, seq: number): boolean {
  try {
    const reply = JSON.parse(raw)
    return reply?.type === 'probe' && reply.seq === seq
  } catch {
    return false
  }
}
