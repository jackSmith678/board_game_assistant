function step(e) {
  const s =
    e.kind === 'start'
      ? {
          players: e.players,
          turn: e.players[Math.floor(e.seed / 100) % e.players.length],
          bomb: 1 + (e.seed % 100),
          low: 1,
          high: 100,
          history: [],
        }
      : e.state
  let result = null
  let nextPhase = true
  if (e.kind === 'play' || e.kind === 'timeout') {
    const auto = e.kind === 'timeout'
    if (!auto && e.playerId !== s.turn) return { error: 'NOT_YOUR_TURN' }
    const number = auto ? Math.floor((s.low + s.high) / 2) : e.params?.number
    if (
      !Number.isInteger(number) ||
      number < s.low ||
      number > s.high ||
      (!auto && (e.type !== 'guess' || Object.keys(e.params).length !== 1))
    )
      return { error: 'INVALID_ACTION' }

    const hint = number < s.bomb ? 'low' : number > s.bomb ? 'high' : 'hit'
    s.history.push({ id: s.turn, number, hint, auto })
    if (hint === 'hit') {
      result = {
        bomb: s.bomb,
        loserId: s.turn,
        winnerIds: s.players.filter((id) => id !== s.turn),
      }
    } else {
      if (hint === 'low') s.low = number + 1
      else s.high = number - 1
      s.turn = s.players[(s.players.indexOf(s.turn) + 1) % s.players.length]
    }
  } else if (e.kind === 'depart') {
    const seats = s.players
    s.players = seats.filter((id) => !e.ids.includes(id))
    if (s.players.length < 2) {
      result = s.players.length ? { winnerIds: s.players } : { aborted: true }
    } else if (s.players.includes(s.turn)) {
      nextPhase = false
    } else {
      const after = seats.slice(seats.indexOf(s.turn) + 1)
      s.turn = after.find((id) => s.players.includes(id)) ?? s.players[0]
    }
  } else if (e.kind === 'end') {
    result = { aborted: true }
  }

  if (result) s.turn = null
  const { players, turn, low, high, history } = s
  return {
    state: s,
    phase: result ? 'result' : 'guess',
    nextPhase,
    durationMs: result ? null : low === high ? 5000 : 20000,
    public: { players, turn, low, high, history },
    private: {},
    result,
  }
}
