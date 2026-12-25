// SDK 1.0. Only the host executes this file. Each call gets a fresh JS heap.
function step(event) {
  const state = event.kind === 'start' ? { order: event.players, count: 0 } : event.state
  const { order } = state
  if (event.kind === 'play') {
    if (event.type !== 'tap' || Object.keys(event.params).length) return { error: 'INVALID_ACTION' }
    if (order[state.count] !== event.playerId) return { error: 'NOT_YOUR_TURN' }
    state.count++
  }
  const aborted = ['end', 'depart', 'timeout'].includes(event.kind)
  const done = aborted || state.count === order.length
  return {
    state,
    phase: done ? 'result' : 'pass',
    durationMs: done ? null : 20000,
    public: { count: state.count, total: order.length, current: done ? null : order[state.count] },
    private: done ? {} : { [order[state.count]]: { canTap: true } },
    result: done ? { aborted } : null,
  }
}
