function step(e) {
  const words = ['海浪', '烟火', '白猫', '山风', '橘子', '纸飞机']
  const state = e.kind === 'start'
    ? { ids: e.players, word: words[e.seed % words.length], picks: {} }
    : e.state
  const { ids, word, picks } = state
  let result = null

  if (e.kind === 'play') {
    const { playerId, params } = e
    if (e.phase !== 'choose' || e.type !== 'pick' ||
        !ids.includes(playerId) || picks[playerId] ||
        Object.keys(params).length !== 1 ||
        !['sun', 'moon'].includes(params.choice)) {
      return { error: 'INVALID_ACTION' }
    }
    picks[playerId] = params.choice
    if (ids.every(id => picks[id])) {
      result = { matched: picks[ids[0]] === picks[ids[1]] }
    }
  } else if (['timeout', 'depart', 'end'].includes(e.kind)) {
    result = { aborted: true, reason: e.kind }
  }

  const personal = {}
  if (!result) {
    for (const id of ids) personal[id] = { choice: picks[id] || null }
  }
  return {
    state,
    phase: result ? 'result' : 'choose',
    durationMs: result ? null : 30000,
    nextPhase: e.kind !== 'play' || result !== null,
    public: { word, count: Object.keys(picks).length },
    private: personal,
    result,
  }
}
