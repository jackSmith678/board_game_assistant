import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { Script } from 'node:vm'

const source = readFileSync(new URL('../games/number_bomb/server/main.js', import.meta.url), 'utf8')
const rule = new Script('"use strict";\n' + source + '\nstep(event)')

function game(count = 3, seed = 42, mode = 'player') {
  const players = Array.from({ length: count }, (_, i) => 'p' + i)
  let last
  function send(kind, data) {
    const event = structuredClone({ now: 0, kind, state: last?.state, phase: last?.phase, ...data })
    const raw = rule.runInNewContext({ event }, { timeout: 500 })
    assert.ok(raw, 'step must return a transition')
    const out = JSON.parse(JSON.stringify(raw))
    if (!out.error) last = out
    return out
  }
  send('start', { players, seed, mode })
  return {
    get now() {
      return last
    },
    send,
    guess: (number, playerId = last.public.turn) =>
      send('play', { playerId, type: 'guess', params: { number } }),
  }
}

test('the opening view reveals neither the bomb nor its seed to any seat', () => {
  const a = game()
  const b = game(3, 43, 'spectator')
  assert.notEqual(a.now.state.bomb, b.now.state.bomb)
  assert.deepEqual(a.now.public, b.now.public)
  assert.deepEqual(a.now.private, {})
  assert.equal(a.now.result, null)
  assert.equal(a.now.durationMs, 20000)
  assert.deepEqual(a.now.public, {
    players: ['p0', 'p1', 'p2'],
    turn: 'p0',
    low: 1,
    high: 100,
    history: [],
  })
})

test('only the current player can submit exactly one in-range integer', () => {
  const g = game()
  assert.equal(g.guess(33, 'p1').error, 'NOT_YOUR_TURN')
  assert.equal(g.guess(33, 'visitor').error, 'NOT_YOUR_TURN')
  for (const number of [0, 101, 1.5, '33', null, undefined]) {
    assert.equal(g.guess(number).error, 'INVALID_ACTION')
  }
  for (const params of [null, [], { number: 33, auto: true }]) {
    assert.equal(g.send('play', { playerId: 'p0', type: 'guess', params }).error, 'INVALID_ACTION')
  }
  assert.equal(g.send('play', { playerId: 'p0', type: 'pass', params: {} }).error, 'INVALID_ACTION')
  assert.equal(g.guess(20).public.turn, 'p1')
  assert.equal(g.guess(21, 'p0').error, 'NOT_YOUR_TURN')
  assert.equal(g.guess(20).error, 'INVALID_ACTION')
  assert.equal(g.guess(80).public.turn, 'p2')
  assert.equal(g.guess(81).error, 'INVALID_ACTION')
  assert.equal(g.now.public.history.length, 2)
})

test('both bounds shrink past a miss, then the next player must take the final number', () => {
  const g = game(3, 242)
  assert.equal(g.now.public.turn, 'p2')
  const first = g.guess(42)
  assert.equal(first.public.low, 43)
  assert.equal(first.public.high, 100)
  assert.equal(first.public.turn, 'p0')
  const last = g.guess(44)
  assert.equal(last.public.low, 43)
  assert.equal(last.public.high, 43)
  assert.equal(last.durationMs, 5000)
  assert.deepEqual(last.public.history, [
    { id: 'p2', number: 42, hint: 'low', auto: false },
    { id: 'p0', number: 44, hint: 'high', auto: false },
  ])
  const hit = g.guess(43)
  assert.equal(hit.phase, 'result')
  assert.equal(hit.public.turn, null)
  assert.equal(hit.durationMs, null)
  assert.deepEqual(hit.result, { bomb: 43, loserId: 'p1', winnerIds: ['p0', 'p2'] })
  assert.equal(hit.public.history.at(-1).hint, 'hit')
})

test('timeouts choose the lower midpoint and can lose even on the first turn', () => {
  const g = game(2, 49)
  const out = g.send('timeout')
  assert.deepEqual(out.public.history, [{ id: 'p0', number: 50, hint: 'hit', auto: true }])
  assert.deepEqual(out.result, { bomb: 50, loserId: 'p0', winnerIds: ['p1'] })
})

test('all 100 bombs resolve by timeout within seven guesses, including the endpoints', () => {
  const bombs = new Set()
  for (let i = 0; i < 100; i++) {
    const g = game(2 + (i % 9), i, 'spectator')
    for (let step = 0; !g.now.result; step++) {
      assert.ok(step < 7)
      const { low, high } = g.now.public
      assert.ok(low <= g.now.state.bomb && high >= g.now.state.bomb)
      assert.equal(g.now.public.bomb, undefined)
      assert.equal(g.now.result, null)
      assert.deepEqual(g.now.private, {})
      assert.notEqual(g.send('timeout').nextPhase, false)
    }
    assert.equal(g.now.result.bomb, g.now.public.history.at(-1).number)
    assert.equal(g.now.result.winnerIds.length, 1 + (i % 9))
    bombs.add(g.now.result.bomb)
  }
  assert.equal(bombs.size, 100)
})

test('departures preserve other turns and skip multiple missing seats in order', () => {
  const g = game(6, 442)
  assert.equal(g.send('depart', { ids: ['p2'] }).nextPhase, false)
  assert.equal(g.now.public.turn, 'p4')
  const next = g.send('depart', { ids: ['p4', 'p5', 'p0'] })
  assert.notEqual(next.nextPhase, false)
  assert.equal(next.public.turn, 'p1')
  assert.deepEqual(next.public.players, ['p1', 'p3'])
  assert.equal(g.guess(12).public.turn, 'p3')
  assert.deepEqual(g.guess(43).result.winnerIds, ['p1'])
})

test('last player wins by departure, while an empty table or a host stop has no loser', () => {
  const g = game(2)
  const out = g.send('depart', { ids: ['p0'] })
  assert.deepEqual(out.result, { winnerIds: ['p1'] })
  assert.equal(out.public.turn, null)
  assert.deepEqual(game(2).send('depart', { ids: ['p0', 'p1'] }).result, { aborted: true })
  assert.deepEqual(game().send('end').result, { aborted: true })
})
