import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { Script } from 'node:vm'

const code = readFileSync(new URL('../games/bay_tycoon/server/main.js', import.meta.url), 'utf8')
const rule = new Script('"use strict";\n' + code + '\nstep(event)')
function game(count, seed = 1) {
  const players = Array.from({ length: count }, (_, i) => 'p' + i)
  let last
  function send(kind, more = {}) {
    const event = structuredClone({ kind, now: 0, state: last?.state, phase: last?.phase, ...more })
    const out = JSON.parse(JSON.stringify(rule.runInNewContext({ event }, { timeout: 500 })))
    if (!out.error) last = out
    return out
  }
  send('start', { players, seed, mode: 'spectator' })
  return {
    get now() {
      return last
    },
    send,
    play: (type, playerId = last.public.turn, params = {}) =>
      send('play', { type, playerId, params }),
  }
}
test('turn checks, fixed boat fare, shop purchase, rent and upgrade', () => {
  const g = game(2)
  assert.equal(g.play('roll', 'p1').error, 'NOT_YOUR_TURN')
  assert.equal(g.play('roll', 'p0', { steps: 5 }).error, 'INVALID_ACTION')
  assert.equal(g.play('invest').error, 'INVALID_ACTION')
  assert.equal(g.play('boat').phase, 'invest')
  assert.equal(g.play('roll').error, 'INVALID_ACTION')
  assert.equal(g.play('invest').public.seats[0].cash, 600)
  const r = g.play('boat')
  assert.equal(r.public.seats[0].cash, 664)
  assert.equal(r.public.seats[1].cash, 696)
  assert.equal(r.public.round, 2)
  r.state.seats[0].pos = 0
  g.play('boat')
  const upgraded = g.play('invest')
  assert.equal(upgraded.public.tiles[2].rent, 128)
  assert.equal(upgraded.public.seats[0].total, 784)
})
test('auto liquidation, bankruptcy and winner', () => {
  const g = game(2)
  g.play('boat')
  g.play('invest')
  g.now.state.lots[1] = { owner: 'p1', level: 1 }
  g.now.state.seats[1].cash = 40
  const end = g.play('boat')
  assert.equal(end.public.tiles[1].owner, null)
  assert.equal(end.public.seats[0].cash, 660)
  assert.equal(end.public.seats[1].out, '破产')
  assert.deepEqual(end.result.winnerIds, ['p0'])
})
test('timeout, departure during investment and early settlement', () => {
  const g = game(4)
  g.play('boat')
  assert.equal(g.send('depart', { ids: ['p3'] }).nextPhase, false)
  assert.equal(g.send('timeout').public.turn, 'p1')
  g.play('boat')
  assert.equal(g.send('depart', { ids: ['p1'] }).public.turn, 'p2')
  assert.equal(g.send('end').result.ranking.length, 2)
  assert.equal(game(2).send('depart', { ids: ['p0', 'p1'] }).result.aborted, true)
  assert.deepEqual(game(2).send('end').result.winnerIds, ['p0', 'p1'])
})
test('2 to 6 seats finish within 12 rounds with correct asset values', () => {
  for (let n = 2; n <= 6; n++) {
    for (const seed of [1, 438, 2147483647]) {
      const g = game(n, seed)
      let steps = 0
      while (!g.now.result) {
        const p = g.now.public
        assert.ok(++steps <= 24 * n)
        assert.ok(p.round <= 12)
        assert.equal(p.seed, undefined)
        for (const seat of p.seats) {
          assert.ok(seat.cash >= 0)
          const owned = p.tiles.filter((t) => t.owner === seat.id)
          assert.equal(
            seat.total,
            seat.cash + owned.reduce((sum, t) => sum + (t.price * (t.level + 1)) / 2, 0),
          )
        }
        if (seed === 1) g.send('timeout')
        else g.play(g.now.phase === 'move' ? 'roll' : 'invest')
      }
      assert.ok(g.now.result.winnerIds.length)
      if (seed === 1) assert.equal(g.now.public.round, 12)
    }
  }
})
