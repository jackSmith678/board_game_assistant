import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { Script } from 'node:vm'
const file = (n) => readFileSync(new URL('../games/sichuan_mahjong/' + n, import.meta.url), 'utf8')
const code = file('server/main.js')
const rule = new Script('"use strict";' + code + ';step(event)')
const ids = ['a', 'b', 'c', 'd']
const start = (seed) => run({ kind: 'start', seed, players: ids, mode: 'player' })
function run(event) {
  const out = JSON.parse(
    JSON.stringify(rule.runInNewContext({ event: structuredClone(event) }, { timeout: 500 })),
  )
  assert.ok(JSON.stringify(out).length < 96000)
  return out
}
const send = (g, kind, data = {}) => run({ kind, state: g.state, phase: g.phase, ...data })
const play = (g, i, type, params = {}) => send(g, 'play', { playerId: ids[i], type, params })
const timeout = (g) => send(g, 'timeout')
const wait = [0, 1, 2, 3, 4, 5, 9, 10, 11, 12, 13, 14, 7]
function fixture() {
  const g = timeout(timeout(start(42)))
  g.state.turn = 0
  g.state.drawn = 7
  for (const [i, p] of g.state.seats.entries()) {
    p.lack = 2
    p.hand = i === 0 ? [...wait, 7] : [0, 2, 4, 6, 8, 9, 11, 13, 15, 17, 18, 19, 20]
  }
  return g
}
test('private deal, legal exchange, hidden lack choices and forced discard', () => {
  new Function(file('web/index.html').match(/<script>([\s\S]+)<\/script>/)[1])
  let g = start(42)
  assert.equal(g.state.wall.length, 55)
  assert.ok(!JSON.stringify(g.public).includes('hand'))
  assert.equal(play(g, 0, 'exchange', { tiles: [0, 10, 20] }).error, 'INVALID_ACTION')
  const h = g.private.a.hand
  const tiles = [0, 1, 2]
    .map((s) => h.filter((t) => Math.floor(t / 9) === s))
    .find((a) => a.length >= 3)
    .slice(0, 3)
  g = play(g, 0, 'exchange', { tiles })
  assert.equal(g.nextPhase, false)
  assert.equal(play(g, 0, 'exchange', { tiles }).error, 'NOT_YOUR_TURN')
  assert.equal(g.private.b.selected, null)
  g = timeout(g)
  assert.deepEqual(g.private[ids[g.state.direction]].received, tiles)
  const i = g.state.turn
  const t = g.state.seats[i].hand[0]
  g = play(g, i, 'lack', { suit: Math.floor(t / 9) })
  assert.equal(g.public.seats[i].lack, null)
  g = timeout(g)
  assert.equal(g.phase, 'discard')
  const wrong = g.state.seats[i].hand.find((x) => Math.floor(x / 9) !== Math.floor(t / 9))
  assert.equal(play(g, i, 'discard', { tile: wrong }).error, 'INVALID_ACTION')
  assert.equal(play(g, (i + 1) % 4, 'discard', { tile: t }).error, 'NOT_YOUR_TURN')
  assert.ok(!play(g, i, 'discard', { tile: t }).error)
  assert.ok(send(g, 'depart', { ids: ['a'] }).result.aborted)
})
test('valid standard, seven pairs, roots, all triples and illegal suit', () => {
  const score = new Function(code + ';return score')()
  const hu = (hand, lack = 2) => score({ hand, lack, melds: [] })
  assert.equal(hu([...wait, 7]).points, 1)
  assert.equal(hu([...wait, 7], 0), null)
  assert.equal(hu([...wait, 8]), null)
  assert.equal(hu([0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5]).points, 16)
  assert.equal(hu([1, 1, 1, 2, 2, 2, 9, 9, 9, 10, 10, 10, 11, 11]).points, 2)
})
test('multiple wins beat a pung, winners skip turns and third win ends play', () => {
  let g = fixture()
  g.state.seats[1].hand = wait
  g.state.seats[2].hand = wait
  g.state.seats[3].hand = [7, 7, 18, 18, 20, 20, 1, 1, 3, 3, 5, 5, 8]
  g = play(g, 0, 'discard', { tile: 7 })
  assert.ok(g.private.b.choices.includes('hu'))
  g = play(g, 3, 'peng')
  assert.equal(g.nextPhase, false)
  g = play(g, 2, 'hu')
  assert.equal(g.public.seats[2].win, null)
  g = play(g, 1, 'hu')
  assert.deepEqual(g.state.order, [1, 2])
  assert.equal(g.state.turn, 3)
  assert.equal(g.public.seats[3].melds.length, 0)
  assert.equal(g.public.seats[0].points, -2)
  assert.equal(send(g, 'depart', { ids: ['b'] }).nextPhase, false)
  g.state.seats[3].hand = [...wait, 7]
  g.state.drawn = 7
  g = play(g, 3, 'hu')
  assert.equal(g.result.reason, '三家已胡')
  assert.equal(g.public.seats[0].points, -4)
  assert.deepEqual(g.private, {})
})
test('rob added kong before charging fees', () => {
  let g = fixture()
  g.state.seats[0].hand = [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 7]
  g.state.seats[0].melds = [{ kind: 'peng', tile: 7, from: 3 }]
  g.state.seats[1].hand = wait
  g = play(g, 0, 'gang', { tile: 7 })
  assert.equal(g.public.claim.rob, true)
  g = play(g, 1, 'hu')
  assert.equal(g.public.seats[0].melds[0].kind, 'peng')
  assert.equal(g.public.seats[1].win.amount, 2)
  assert.equal(g.state.ledger.length, 1)
})
test('concealed kong stays private, subsequent discard transfers fees', () => {
  let g = fixture()
  g.state.seats[0].hand = [0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11]
  g.state.seats[1].hand = wait
  g.state.wall.push(7)
  g = play(g, 0, 'gang', { tile: 0 })
  assert.equal(g.public.seats[0].melds[0].tile, undefined)
  assert.equal(g.private.a.melds[0].tile, 0)
  assert.equal(g.public.seats[0].points, 6)
  g = play(g, 0, 'discard', { tile: 7 })
  g = play(g, 1, 'hu')
  assert.equal(g.state.ledger.at(-1).reason, '呼叫转移')
  assert.equal(g.state.ledger.at(-1).amount, 6)
  assert.equal(g.public.seats[1].points, 6)
})
test('wall exhaustion: flower pig, ready payments and kong refunds', () => {
  const g = fixture()
  g.state.wall = []
  g.state.seats[1].hand = [0, 2, 4, 5, 7, 8, 9, 10, 11, 13, 14, 15, 17]
  g.state.seats[1].points = 2
  g.state.seats[0].points = -2
  g.state.ledger = [{ from: 0, to: 1, amount: 2, reason: '直杠' }]
  const end = play(g, 0, 'discard', { tile: 7 })
  assert.equal(end.result.reason, '牌墙摸完')
  assert.equal(end.public.seats[0].ready, 1)
  assert.equal(end.public.seats[2].pig, true)
  assert.equal(end.public.seats[1].points, 31)
  assert.equal(
    end.result.ranking.reduce((v, r) => v + r.points, 0),
    0,
  )
})
test('full games conserve tiles and scores across timeouts and claims', () => {
  for (let seed = 1; seed <= 12; seed++) {
    let g = start(seed),
      n = 0
    while (!g.result) {
      assert.ok(++n < 260)
      const s = g.state
      const tiles = [...s.wall]
      const won = new Set()
      for (const p of s.seats) {
        tiles.push(...p.hand, ...p.river)
        for (const m of p.melds) tiles.push(...Array(m.kind === 'peng' ? 3 : 4).fill(m.tile))
        if (p.win && !p.win.self && !won.has(p.win.rank)) {
          const prev = s.seats[s.order[p.win.rank - 2]]?.win
          if (!prev || prev.from !== p.win.from || prev.tile !== p.win.tile) tiles.push(p.win.tile)
          won.add(p.win.rank)
        }
      }
      assert.deepEqual(
        Array.from({ length: 27 }, (_, t) => tiles.filter((x) => x === t).length),
        Array(27).fill(4),
      )
      assert.equal(
        s.seats.reduce((v, p) => v + p.points, 0),
        0,
      )
      if (seed % 2 === 0 && g.phase === 'claim') {
        const i = ids.findIndex((id) => g.private[id].choices)
        g = play(g, i, g.private[ids[i]].choices[0])
      } else g = timeout(g)
    }
    assert.equal(
      g.result.ranking.reduce((v, r) => v + r.points, 0),
      0,
    )
  }
})
test('pung requires discard, open kong charges only discarder, added kong charges live seats', () => {
  const g = fixture()
  g.state.seats[0].hand = [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 7]
  g.state.seats[1].hand = [7, 7, 7, 18, 18, 20, 20, 1, 1, 3, 3, 5, 5]
  const offered = play(g, 0, 'discard', { tile: 7 })
  const pong = play(offered, 1, 'peng')
  assert.equal(pong.state.turn, 1)
  assert.equal(pong.state.drawn, null)
  assert.deepEqual(pong.private.b.kongs, [])
  assert.equal(pong.public.seats[0].river.length, 0)
  const open = play(offered, 1, 'gang')
  assert.deepEqual(
    open.public.seats.map((p) => p.points),
    [-2, 2, 0, 0],
  )
  assert.equal(open.public.remaining, g.public.remaining - 1)
  pong.state.drawn = 7
  const added = play(pong, 1, 'gang', { tile: 7 })
  assert.deepEqual(
    added.public.seats.map((p) => p.points),
    [-1, 3, -1, -1],
  )
  assert.equal(added.public.seats[1].melds[0].kind, 'added')
})
test('all three responders can win on one discard, including timeout responses', () => {
  const g = fixture()
  for (const i of [1, 2, 3]) g.state.seats[i].hand = wait
  const offer = play(g, 0, 'discard', { tile: 7 })
  const end = timeout(play(offer, 2, 'hu'))
  assert.deepEqual(
    end.public.seats.map((p) => p.points),
    [-3, 1, 1, 1],
  )
  assert.deepEqual(end.result.winnerIds, ['b', 'c', 'd'])
})
