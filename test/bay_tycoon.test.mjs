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
test('2 to 6 seats finish within 18 rounds with correct asset values', () => {
  for (let n = 2; n <= 6; n++) {
    for (const seed of [1, 438, 2147483647]) {
      const g = game(n, seed)
      let steps = 0
      while (!g.now.result) {
        const p = g.now.public
        assert.ok(++steps <= 36 * n)
        assert.ok(p.round <= 18)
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
      if (seed === 1) assert.equal(g.now.public.round, 18)
    }
  }
})
test('28 spaces, six districts, sailing choices and lap reward', () => {
  const g = game(2)
  assert.equal(g.now.public.tiles.length, 28)
  const shops = g.now.public.tiles.filter((t) => t.price)
  assert.equal(shops.length, 18)
  assert.equal(new Set(shops.map((t) => t.district)).size, 6)
  for (const steps of [0, 7, 2.5, '3'])
    assert.equal(g.play('sail', 'p0', { steps }).error, 'INVALID_ACTION')
  g.now.state.seats[0].pos = 26
  const r = g.play('sail', 'p0', { steps: 3 })
  assert.equal(r.public.seats[0].pos, 1)
  assert.equal(r.public.seats[0].cash, 1000)
  assert.equal(r.public.seats[0].tickets, 0)
  assert.equal(g.play('sail', 'p0', { steps: 1 }).error, 'INVALID_ACTION')
  g.play('pass')
  g.play('boat')
  g.play('pass')
  assert.equal(g.play('sail', 'p0', { steps: 1 }).error, 'INVALID_ACTION')
  g.now.state.seats[0].pos = 6
  assert.equal(g.play('boat').public.seats[0].tickets, 1)
})
test('district bonus follows current ownership and affects actual rent', () => {
  const g = game(2)
  g.now.state.lots[1] = { owner: 'p0', level: 1 }
  const land = g.play('boat')
  assert.equal(land.public.tiles[2].nextRent, 80)
  const buy = g.play('invest')
  assert.equal(buy.public.tiles[1].rent, 60)
  assert.equal(buy.public.tiles[2].bonus, 25)
  buy.state.lots[3] = { owner: 'p0', level: 1 }
  const paid = g.play('boat')
  assert.equal(paid.public.tiles[2].rent, 96)
  assert.equal(paid.public.seats[0].cash, 696)
  assert.equal(paid.public.seats[1].cash, 664)
  paid.state.lots[1] = { owner: null, level: 0 }
  assert.equal(g.send('end').public.tiles[2].rent, 80)
})
test('shield blocks rent once and chamber dividend scales with stores', () => {
  const g = game(2)
  g.now.state.seats[0].pos = 7
  g.now.state.lots[2] = { owner: 'p1', level: 2 }
  assert.equal(g.play('boat').public.seats[0].shields, 1)
  g.now.state.seats[1].pos = 12
  const bonus = g.play('boat')
  assert.equal(bonus.public.seats[1].cash, 880)
  bonus.state.seats[0].pos = 0
  const shield = g.play('boat')
  assert.equal(shield.public.seats[0].cash, 720)
  assert.equal(shield.public.seats[0].shields, 0)
  assert.equal(shield.public.seats[1].cash, 880)
})
