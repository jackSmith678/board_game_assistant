import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { Script } from 'node:vm'

const source = (path) =>
  readFileSync(new URL('../games/jiang_feng/' + path, import.meta.url), 'utf8')
const rule = new Script('"use strict";\n' + source('server/main.js') + '\nstep(event)')

function game(n = 4, seed = 104, mode = 'player') {
  const players = Array.from({ length: n }, (_, i) => 'p' + i)
  let last
  function send(kind, data = {}) {
    const event = structuredClone({ kind, state: last?.state, phase: last?.phase, now: 0, ...data })
    const json = JSON.stringify(rule.runInNewContext({ event }, { timeout: 500 }))
    assert.ok(Buffer.byteLength(json) <= 96 * 1024)
    const out = JSON.parse(json)
    if (!out.error) last = out
    return out
  }
  send('start', { players, seed, mode })
  return {
    players,
    send,
    get now() {
      return last
    },
    get state() {
      return last.state
    },
    play: (playerId, type, params = {}) => send('play', { playerId, type, params }),
    leave: (...ids) => send('depart', { ids }),
    timeout: () => send('timeout'),
  }
}

function battle(n = 4) {
  const g = game(n)
  g.timeout()
  const [a, b, c] = g.state.order.map((i) => g.state.seats[i])
  return { g, a, b, c, use: (index = 0, target = b.i) => g.play(a.id, 'use', { index, target }) }
}

test('SDK 1.0 manifest, inline assets and standalone client syntax', () => {
  const manifest = JSON.parse(source('manifest.json'))
  assert.equal(manifest.sdkVersion, '1.0')
  assert.deepEqual([manifest.minPlayers, manifest.maxPlayers], [2, 8])
  const page = source(manifest.entry.web)
  assert.ok(Buffer.byteLength(page) < 1024 * 1024)
  assert.ok(Buffer.byteLength(source(manifest.entry.server)) < 256 * 1024)
  assert.equal(page.match(/data:image\/webp;base64,/g).length, 3)
  assert.doesNotMatch(page, /(?:src=|url\(["']?https?:)/)
  new Script(page.match(/<script>([\s\S]+)<\/script>/)[1])
})

test('draft is deterministic and private, with two unique options and one shared deadline', () => {
  const g = game(8)
  assert.deepEqual(g.now, game(8, 104, 'spectator').now)
  assert.notDeepEqual(g.now.private, game(8, 105).now.private)
  assert.equal(new Set(Object.values(g.now.private).flatMap((p) => p.options)).size, 16)
  assert.equal(g.now.durationMs, 35000)
  const general = g.now.private.p0.options[1]
  assert.equal(
    g.play('p0', 'pick', { general: g.now.private.p1.options[0] }).error,
    'INVALID_ACTION',
  )
  assert.equal(g.play('p0', 'pick', { general }).nextPhase, false)
  assert.equal(g.play('p0', 'pick', { general }).error, 'NOT_YOUR_TURN')
  assert.equal(g.now.public.seats[0].ready, true)
  assert.equal(g.now.private.p0.general, general)
  for (const p of g.now.public.seats) {
    assert.equal(p.general, null)
    assert.equal(p.camp, null)
    for (const field of ['options', 'hand', 'seen', 'intel', 'moves']) assert.ok(!(field in p))
  }
  for (const id of g.players.slice(1)) g.play(id, 'pick', { general: g.now.private[id].options[0] })
  assert.equal(g.now.public.seats[0].general, general)
  assert.ok(g.now.nextPhase)
  assert.equal(g.now.phase, 'act')
  assert.equal(g.now.durationMs, 25000)
  assert.equal(g.now.public.ap, 2)
  assert.ok(g.now.public.seats.every((p) => p.count === 5 && !p.camp))
  assert.ok(
    Object.values(g.now.private).every((p) => p.hand.length === 5 && p.intel.every((x) => !x)),
  )
  assert.equal(g.now.public.seed, undefined)
  assert.equal(typeof g.now.public.deck, 'number')
})

test('reject wrong actor, fake cards, malformed payloads, duplicate lights and overspending', () => {
  const { g, a, b, use } = battle()
  a.hand = [0, 2, 3]
  assert.equal(g.play('guest', 'endTurn').error, 'NOT_YOUR_TURN')
  assert.equal(g.play(b.id, 'endTurn').error, 'NOT_YOUR_TURN')
  for (const params of [
    null,
    [],
    {},
    { index: '0' },
    { index: 0, damage: 10 },
    { index: 0, type: 'pass' },
    { index: 0.1 },
  ]) {
    assert.equal(g.play(a.id, 'light', params).error, 'INVALID_ACTION')
  }
  assert.equal(use(0, a.i).error, 'INVALID_ACTION')
  assert.equal(use(2).error, 'INVALID_ACTION')
  assert.equal(use(99).error, 'INVALID_ACTION')
  assert.equal(g.play(a.id, 'light', { index: 0 }).public.seats[a.i].fires, 1)
  assert.equal(g.play(a.id, 'light', { index: 1 }).error, 'INVALID_ACTION')
  assert.equal(use().error, 'INVALID_ACTION')
  assert.equal(g.now.public.ap, 1)
})

test('guard phase belongs to the target and consumes only one response', () => {
  const { g, a, b, use } = battle()
  b.hand = [8, 0]
  assert.equal(use().phase, 'guard')
  assert.equal(g.now.durationMs, 12000)
  assert.equal(g.play(a.id, 'endTurn').error, 'NOT_YOUR_TURN')
  assert.equal(g.play(b.id, 'block', { index: 1 }).error, 'INVALID_ACTION')
  assert.equal(g.play(b.id, 'block', { index: 0 }).phase, 'act')
  assert.equal(g.now.public.turn, a.i)
  assert.equal(g.now.public.ap, 1)
  assert.equal(g.now.private[a.id].hand.length, 3)
  assert.equal(g.now.public.seats[b.i].hp, 4)
  assert.equal(g.play(b.id, 'pass').error, 'NOT_YOUR_TURN')
})

test('camps share beacons, while a scout report is private to its owner', () => {
  const { g, a, b, c, use } = battle(5)
  a.hand = [6, 4]
  const out = use()
  assert.equal(out.private[a.id].intel[b.i], b.camp)
  assert.equal(out.private[c.id].intel[b.i], null)
  assert.equal(out.public.seats[b.i].camp, null)
  assert.equal(out.public.seats[b.i].count, 4)
  assert.equal(out.public.seats[a.i].count, 2)
  assert.equal(out.private[a.id].goal, a.camp === '孤舟' ? 4 : 6)
  const team = g.state.seats.filter((p) => p.camp === a.camp)
  team.at(-1).fires = out.private[a.id].goal - 1
  const win = g.play(a.id, 'light', { index: 0 })
  assert.equal(win.result.winner, a.camp)
  assert.deepEqual(
    win.result.winnerIds,
    team.map((p) => p.id),
  )
  assert.deepEqual(win.private, {})
  assert.ok(win.public.seats.every((p) => p.camp))
})

test('defenses, piercing, timeout, card loss and capturing a beacon', () => {
  const { g, a, b, use } = battle()
  a.hand = [0, 0]
  b.wall = true
  b.fires = 1
  assert.equal(use().phase, 'act')
  assert.equal(g.now.public.seats[b.i].wall, false)
  assert.equal(g.now.public.seats[b.i].hp, 4)
  assert.equal(use().phase, 'guard')
  const out = g.timeout()
  assert.equal(out.public.seats[b.i].hp, 3)
  assert.equal(out.public.seats[b.i].fires, 0)
  assert.equal(out.public.seats[a.i].fires, 1)
  assert.equal(out.public.turn, b.i)
  const x = battle(3)
  x.a.hand = [2]
  x.b.wall = true
  assert.equal(x.use().phase, 'guard')
  assert.equal(x.g.play(x.b.id, 'pass').public.seats[x.b.i].hp, 2)
  assert.equal(x.g.now.public.seats[x.b.i].wall, false)
  const y = battle(3)
  y.a.hand = [1]
  y.b.hand = [7]
  assert.equal(y.use().public.seats[y.b.i].count, 0)
})

test('support cards enforce legal targets, hand limits and deck recycling', () => {
  const { g, a, b, use } = battle(2)
  a.hand = [5, 4]
  assert.equal(use().error, 'INVALID_ACTION')
  b.hp = 3
  assert.equal(use().public.seats[b.i].hp, 4)
  assert.equal(use(0, a.i).public.seats[a.i].wall, true)
  const x = battle()
  x.a.hand = [7, 7, 0, 0, 0]
  x.g.state.deck = []
  x.g.state.bin = [2, 2, 2, 2]
  assert.equal(x.use(0, x.a.i).private[x.a.id].hand.length, 7)
  assert.equal(x.use(0, x.a.i).error, 'INVALID_ACTION')
  assert.equal(x.g.state.deck.length, 2)
})

test('every general has a usable once-per-match skill', () => {
  for (let general = 0; general < 16; general++) {
    const { g, a, b } = battle()
    a.general = general
    b.hp = 2
    b.fires = 1
    b.hand = [5, 5]
    const available = g.leave().private[a.id].moves.filter((m) => m.type === 'skill')
    const target = (available.find((m) => m.target === b.i) || available[0]).target
    const out = g.play(a.id, 'skill', { target })
    assert.ok(out.public.seats[a.i].spent)
    assert.equal(out.public.turn, a.i)
    assert.equal(g.play(a.id, 'skill', { target }).error, 'INVALID_ACTION')
    assert.equal(out.public.ap, general === 12 ? 4 : general === 7 ? 3 : 2)
    if (general === 4) assert.ok(out.private[a.id].intel.every(Boolean))
    if (general === 14) assert.equal(out.private[a.id].hand.length, 9)
    if (general === 10) assert.equal(out.public.seats[a.i].fires, 1)
    if (general === 6) assert.equal(out.public.seats[b.i].hp, 0)
  }
})

test('elimination, departure during draft, host stop and empty table', () => {
  const { g, a, b, use } = battle(2)
  b.hp = 1
  b.hand = []
  assert.deepEqual(use().result.winnerIds, [a.id])
  assert.equal(g.now.result.reason, '独存')
  const draft = game(3)
  for (const id of ['p1', 'p2'])
    draft.play(id, 'pick', { general: draft.now.private[id].options[0] })
  assert.equal(draft.leave('p0').phase, 'act')
  assert.equal(draft.now.private.p0, undefined)
  assert.deepEqual(draft.leave('p2').result.winnerIds, ['p1'])
  assert.deepEqual(game(2).leave('p0', 'p1').result, { aborted: true })
  const end = game().send('end')
  assert.deepEqual(end.private, {})
  assert.deepEqual(end.result, { aborted: true })
})

test('unrelated departure preserves deadline, either participant leaving cancels pending attack', () => {
  const { g, a, b, c, use } = battle(6)
  use()
  assert.equal(g.leave(c.id).nextPhase, false)
  assert.equal(g.now.phase, 'guard')
  const out = g.leave(b.id)
  assert.equal(out.public.turn, a.i)
  assert.equal(out.public.ap, 1)
  assert.equal(out.public.attack, null)
  const x = battle(6)
  x.use()
  assert.equal(x.g.leave(x.a.id).public.turn, x.b.i)
  assert.equal(x.g.now.public.ap, 2)
  assert.equal(x.g.now.public.attack, null)
  const y = battle(6)
  y.a.hand = [2]
  y.use()
  assert.equal(y.g.leave(y.b.id).public.turn, y.c.i)
})

test('timeouts reach final scoring, including tie and relative progress', () => {
  const g = game(5)
  for (let i = 0; i < 41; i++) assert.equal(g.timeout().nextPhase, true)
  assert.equal(g.now.result.winner, null)
  assert.equal(g.now.result.reason, '八轮决胜')
  const x = battle(5)
  x.g.state.seats.find((p) => p.camp === '孤舟').fires = 3
  x.g.state.seats.find((p) => p.camp === '青岚').fires = 4
  for (let i = 0; i < 40; i++) x.g.timeout()
  assert.equal(x.g.now.result.winner, '孤舟')
})

test('2–8 seats can play through from private options alone without losing cards or stalling', () => {
  for (let n = 2; n <= 8; n++) {
    const g = game(n, n * 29, 'spectator')
    for (let i = 0; !g.now.result; i++) {
      assert.ok(i < 400)
      const [id, privateView] = Object.entries(g.now.private).find(([, p]) => p.moves.length)
      const { type, ...params } = privateView.moves.at(-1)
      const out = g.play(id, type, params)
      assert.equal(out.error, undefined)
      if (!out.state.round) continue
      const count = out.state.seats.reduce((sum, p) => sum + p.hand.length, 0)
      assert.equal(count + out.state.deck.length + out.state.bin.length, 116)
      assert.ok(out.state.seats.every((p) => p.hp >= 0 && p.hp <= 4 && p.fires >= 0))
      if (!out.result) {
        assert.equal(Object.values(out.private).filter((p) => p.moves.length).length, 1)
        assert.ok(out.state.seats[out.public.turn].hp > 0)
      }
    }
    assert.ok(!g.now.result.aborted)
    assert.deepEqual(g.now.private, {})
  }
})
