import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const src = readFileSync(new URL('../games/bay_tycoon/server/main.js', import.meta.url), 'utf8')
const { step, map, pools } = Function('"use strict";' + src + ';return {step,map,pools}')()
function game(n = 3, seed = 42) {
  let out = step({
    kind: 'start',
    seed,
    mode: 'player',
    players: Array.from({ length: n }, (_, i) => 'p' + i),
  })
  function send(kind, details = {}) {
    const r = step({ kind, now: 1000, phase: out.phase, state: out.state, ...details })
    if (!r.error) out = r
    return r
  }
  const act = (type, params = {}, id = out.public.actor) =>
    send('play', { type, params, playerId: id })
  function play(...args) {
    const r = act(...args)
    assert(!r.error, JSON.stringify([out.phase, ...args, r.error]))
    return r
  }
  function land(pos, id = 0) {
    out.state.turn = id
    out.state.phase = 'moving'
    out.state.motion = { id: 'p' + id, from: pos - 1, to: pos, delta: 1, seq: 1, source: 'test' }
    out.state.open = false
    return send('timeout')
  }
  return {
    get r() {
      return out
    },
    get s() {
      return out.state
    },
    get p() {
      return out.public
    },
    act,
    play,
    send,
    land,
    own: (i, id = 0) => {
      out.state.lots[i].owner = 'p' + id
    },
    hand: (cards, id = 0) => {
      out.state.seats[id].hand = cards
    },
  }
}
const bundle = (cash = 0, lots = [], items = []) => ({ cash, lots, items })
const invalid = (r) => assert.equal(r.error, 'INVALID_ACTION')
test('40 spaces, districts, catalog, private state and immutable configuration', () => {
  const g = game(6)
  assert.deepEqual(
    map.reduce((m, t) => {
      m[t.kind] = (m[t.kind] || 0) + 1
      return m
    }, {}),
    { land: 20, start: 1, bank: 2, rest: 2, market: 2, hub: 2, public: 2, chance: 8, challenge: 1 },
  )
  assert.deepEqual(
    [0, 1, 2, 3].map((z) => map.filter((t) => t.zone === z).length),
    [6, 6, 4, 4],
  )
  assert.equal(Object.keys(g.p.cards).length, 12)
  assert(g.p.seats.every((p) => p.cash === 1500 && p.hand.length === 1 && p.total === 1550))
  assert(!g.p.seed && !g.p.decks && !g.p.seats[0].peek)
  const settings = {
    ...g.p.settings,
    items: false,
    events: false,
    loans: false,
    trading: false,
    auctions: false,
    rounds: 10,
    cash: 800,
  }
  assert.equal(g.act('configure', settings, 'p1').error, 'NOT_YOUR_TURN')
  invalid(g.act('configure', { ...settings, rounds: 9 }))
  g.play('configure', settings)
  assert(g.p.seats.every((p) => p.cash === 800 && !p.hand.length))
  invalid(g.act('configure', settings))
  g.land(1)
  assert.equal(g.play('pass').phase, 'business')
  invalid(g.act('offer', { to: 'p1', give: bundle(10), want: bundle() }))
  g.land(5)
  invalid(g.act('borrow', { amount: 5 }))
  g.land(2)
  assert.equal(g.p.news, null)
})
test('dice are host-only, movement is timed, lap salary once, reverse and ferry warp', () => {
  const g = game()
  assert.equal(g.act('roll', {}, 'p1').error, 'NOT_YOUR_TURN')
  invalid(g.act('roll', { steps: 6 }))
  g.s.seats[0].pos = 39
  g.hand(['control'])
  for (const steps of [-1, '3', 0, 7, 1.1]) invalid(g.act('card', { card: 'control', steps }))
  assert.equal(g.play('card', { card: 'control', steps: 2 }).phase, 'moving')
  assert.equal(g.p.seats[0].pos, 39)
  invalid(g.act('buy'))
  assert.equal(g.send('timeout').phase, 'buy')
  assert.equal(g.p.seats[0].cash, 1700)
  g.play('buy')
  assert.equal(g.p.seats[0].cash, 1600)
  g.play('endTurn')
  g.hand(['warp'], 1)
  invalid(g.act('card', { card: 'warp', target: 13 }))
  g.play('card', { card: 'warp', target: 34 })
  g.send('timeout')
  assert.equal(g.p.seats[1].cash, 1500)
  g.play('sail', { steps: 6 })
  g.send('timeout')
  assert.equal(g.p.seats[1].cash, 1660)
  g.play('endTurn')
  g.hand(['reverse'], 2)
  g.play('card', { card: 'reverse' })
  assert(g.p.motion.delta < 0)
  g.send('timeout')
  assert.equal(g.p.seats[2].cash, 1500)
})
test('lucky reroll, next-card intelligence, weighted deck exhaustion and reshuffle', () => {
  const g = game()
  g.hand(['lucky', 'cash'])
  g.play('card', { card: 'lucky' })
  assert.equal(g.r.phase, 'reroll')
  invalid(g.act('roll'))
  g.play('reroll')
  assert(g.p.dice >= 1 && g.p.dice <= 6)
  g.land(20)
  invalid(g.act('card', { card: 'cash' }))
  g.play('endTurn')
  g.hand(['intel'], 1)
  g.play('card', { card: 'intel' })
  assert.equal(g.r.private.p1.peek.chance, pools.chance[g.s.decks.chance[0]].category)
  assert.equal(g.r.private.p0.peek, null)
  for (const [kind, deck] of Object.entries(pools)) {
    const drawn = new Set()
    for (let i = 0; i < deck.length; i++) {
      g.s.seats[0].cash = 2000
      g.land(kind === 'chance' ? 2 : 16, 1)
      drawn.add(g.p.news.name)
    }
    assert.equal(drawn.size, deck.length)
    const last = g.p.news.name
    g.land(kind === 'chance' ? 2 : 16, 1)
    assert.notEqual(g.p.news.name, last)
  }
  assert.equal(g.r.private.p1.peek.chance, null)
})
test('coupon, upgrade cost basis, maintenance, full district, rent and mortgage', () => {
  const g = game(2)
  g.hand(['coupon', 'build', 'repair'])
  g.land(1)
  g.play('coupon')
  assert.equal(g.p.seats[0].cash, 1430)
  invalid(g.act('build', { i: 1 }))
  for (const i of [3, 9, 17, 25, 36]) g.own(i)
  g.play('endTurn')
  g.land(1, 1)
  assert.equal(g.p.tiles[1].rent, 24)
  assert.equal(g.p.seats[0].stats.rent, 24)
  g.play('endTurn')
  assert.equal(g.p.round, 2)
  assert.equal(g.p.seats[0].cash, 1454)
  g.land(20)
  g.play('build', { i: 1 })
  assert.equal(g.p.tiles[1].built, 105)
  assert.equal(g.p.tiles[1].rent, 36)
  invalid(g.act('upgrade', { i: 3 }))
  const worth = g.p.seats[0].total
  g.play('mortgage', { i: 1 })
  assert.equal(g.p.seats[0].total, worth)
  assert.equal(g.p.tiles[1].principal, 102)
  assert.equal(g.p.tiles[1].rent, 0)
  assert.equal(g.p.tiles[3].full, false)
  g.play('endTurn')
  g.land(1, 1)
  g.play('endTurn')
  assert.equal(g.p.tiles[1].interest, 6)
  g.land(20)
  invalid(g.act('upgrade', { i: 1 }))
  g.play('redeem', { i: 1 })
  assert.equal(g.p.tiles[1].rent, 36)
})
test('all building levels, regional multipliers, floors and automatic free rent', () => {
  const g = game()
  map.forEach((t, i) => {
    if (t.zone === 1) g.own(i)
  })
  g.land(20)
  for (const [level, price] of [150, 250, 400].entries()) {
    g.s.actions.managed = false
    g.play('upgrade', { i: 4 })
    const t = g.p.tiles[4]
    assert.equal(t.level, level + 1)
    assert.equal(t.rent, [82, 121, 176][level])
    assert.equal(t.built, [150, 400, 800][level])
    assert.equal(g.p.seats[0].buildings, t.built)
    assert.equal(g.p.rules.costs[level], price)
  }
  g.s.actions.managed = false
  invalid(g.act('upgrade', { i: 4 }))
  g.hand(['free'], 1)
  g.land(4, 1)
  assert.equal(g.p.seats[1].cash, 1500)
  g.land(4, 1)
  assert.equal(g.p.seats[1].cash, 1324)
})
test('auction locks property, competitive bids, passes, no bidder, leader departure', () => {
  const g = game()
  g.land(1)
  g.play('pass')
  assert.equal(g.p.auction.minimum, 50)
  invalid(g.act('bid', { amount: 49 }))
  invalid(g.act('bid', { amount: 1501 }))
  invalid(g.act('buy'))
  g.play('bid', { amount: 50 }, 'p1')
  invalid(g.act('bid', { amount: 59 }))
  g.play('bid', { amount: 60 })
  assert.equal(g.p.seats[0].cash, 1500)
  g.play('pass', {}, 'p1')
  invalid(g.act('bid', { amount: 70 }, 'p1'))
  g.play('pass', {}, 'p2')
  assert.equal(g.p.tiles[1].owner, 'p0')
  assert.equal(g.p.seats[0].cash, 1440)
  g.land(3)
  g.play('pass')
  g.send('timeout')
  assert.equal(g.p.tiles[3].owner, null)
  g.land(4)
  g.play('pass')
  g.play('bid', { amount: 130 }, 'p1')
  g.send('depart', { ids: ['p1'] })
  assert.equal(g.p.auction.leader, null)
  g.send('timeout')
  assert.equal(g.p.tiles[4].owner, null)
})
test('atomic trade, locks, double spending, stale asset, rejection and limits', () => {
  const g = game()
  g.hand(['control'])
  g.hand(['insure'], 1)
  g.own(1)
  g.own(3, 1)
  g.land(20)
  const deal = { to: 'p1', give: bundle(60, [1], [0]), want: bundle(0, [3], [0]) }
  invalid(g.act('offer', { ...deal, give: bundle(10, [1, 1]) }))
  invalid(g.act('offer', { ...deal, want: bundle(2000) }))
  g.play('offer', deal)
  invalid(g.act('accept', {}, 'p0'))
  invalid(g.act('mortgage', { i: 1 }, 'p0'))
  g.s.lots[3].principal = 60
  invalid(g.act('accept'))
  assert.equal(g.s.seats[0].cash, 1500)
  g.s.lots[3].principal = 0
  g.play('accept')
  assert.equal(g.p.tiles[3].owner, 'p0')
  assert.equal(g.p.seats[1].cash, 1560)
  assert.deepEqual(g.p.seats[1].hand, ['control'])
  const second = { to: 'p2', give: bundle(10), want: bundle() }
  g.play('offer', second)
  g.play('reject')
  invalid(g.act('offer', second))
})
test('bank credit excludes mortgages, interest accrual and partial payments', () => {
  const g = game(2)
  g.own(1)
  g.own(3)
  g.hand(['repair'])
  g.land(5)
  g.play('mortgage', { i: 3 })
  invalid(g.act('borrow', { amount: 51 }))
  g.play('borrow', { amount: 50 })
  invalid(g.act('borrow', { amount: 1 }))
  g.play('endTurn')
  g.land(20, 1)
  g.play('endTurn')
  g.land(5)
  assert.equal(g.p.seats[0].balance, 53)
  g.play('repay', { amount: 4 })
  assert.equal(g.p.seats[0].loans[0].principal, 49)
  assert.equal(g.p.seats[0].loans[0].paid, 3)
  g.play('repay', { amount: 49 })
  assert.equal(g.p.seats[0].balance, 0)
})
test('market offers, inventory cap, insurance, auction protection, challenge', () => {
  const g = game()
  g.hand(['protect', 'insure'])
  g.land(10)
  g.play('rare')
  assert.equal(g.p.seats[0].fee, 0)
  const min = g.p.auction.minimum
  g.play('bid', { amount: min })
  g.send('timeout')
  assert.equal(g.p.seats[0].cash, 1500 - min)
  assert.equal(g.p.seats[0].hand.length, 2)
  g.own(1)
  g.s.decks.chance = [6]
  g.land(2)
  assert.equal(g.p.seats[0].cash, 1500 - min)
  g.play('endTurn')
  g.land(10, 1)
  const id = g.p.offer.discount
  g.play('shop', { card: id })
  assert.equal(g.p.seats[1].cash, 1500 - g.p.cards[id].sale)
  g.hand(Array(5).fill('control'), 1)
  g.s.actions.managed = false
  invalid(g.act('shop', { card: 'free' }))
  g.land(26, 1)
  invalid(g.act('guess', { guess: 0 }))
  assert.equal(g.play('guess', { guess: 3 }).phase, 'business')
})
test('debt can be cleared by trade, cash, sale or mortgage, then exact rent settles', () => {
  for (const method of ['offer', 'cash', 'sell', 'mortgage']) {
    const g = game()
    g.own(1, 1)
    g.own(3)
    g.s.seats[0].cash = 0
    g.hand(['cash'])
    g.land(1)
    assert.equal(g.r.phase, 'debt')
    if (method === 'offer') {
      g.play('offer', { to: 'p2', give: bundle(0, [3]), want: bundle(50) })
      g.play('accept')
    } else if (method === 'cash') g.play('card', { card: 'cash' })
    else g.play(method, { i: 3 })
    assert.equal(g.r.phase, 'business')
    assert.equal(g.p.seats[1].stats.rent, 20)
    assert.equal(g.p.seats[0].cash, { offer: 30, cash: 100, sell: 64, mortgage: 40 }[method])
  }
})
test('multi-player debt queue, bankruptcy, release, last survivor and tied ranking', () => {
  const g = game()
  for (const x of g.s.seats) {
    x.hand = []
    x.cash = 1
  }
  g.s.seats[2].cash = 500
  g.s.decks.public = [2]
  g.land(16, 2)
  assert.equal(g.p.actor, 'p0')
  g.send('timeout')
  assert.equal(g.p.actor, 'p1')
  g.play('liquidate')
  assert.deepEqual(g.r.result.winnerIds, ['p2'])
  assert.equal(g.p.seats[2].cash, 450)
  const h = game(2)
  h.own(39, 1)
  h.s.lots[39].level = 1
  h.s.lots[39].built = 150
  h.own(1)
  h.s.seats[0].cash = 0
  h.hand([])
  h.land(39)
  h.send('timeout')
  assert.equal(h.p.tiles[1].owner, null)
  assert.deepEqual(h.r.result.winnerIds, ['p1'])
  assert.deepEqual(game(2).send('end').result.winnerIds, ['p0', 'p1'])
  const t = game()
  t.s.seats[2].fame = 1
  assert.deepEqual(t.send('end').result.winnerIds, ['p2'])
  assert.equal(game(2).send('depart', { ids: ['p0', 'p1'] }).result.aborted, true)
})
test('2–6 players complete full rounds under timeouts and active play, snapshots stay bounded', () => {
  for (let n = 2; n <= 6; n++)
    for (const seed of [1, 2, 333]) {
      const g = game(n, seed)
      let steps = 0
      while (!g.r.result) {
        assert(++steps < 1600)
        const p = g.p,
          x = p.seats.find((x) => x.id === p.turn)
        if (seed === 1) g.send('timeout')
        else if (g.r.phase === 'roll') g.play('roll')
        else if (g.r.phase === 'buy') g.play(p.tiles[x.pos].price <= x.cash ? 'buy' : 'pass')
        else if (g.r.phase === 'business') {
          const i = p.tiles.findIndex(
            (t) => t.owner === x.id && t.cost > 0 && x.cash >= t.cost + 200,
          )
          if (!p.actions.managed && i >= 0) g.play('upgrade', { i })
          else g.play('endTurn')
        } else g.send('timeout')
        if (steps % 20 === 1) assert(Buffer.byteLength(JSON.stringify(g.r)) < 96 * 1024)
        for (const y of g.p.seats.filter((p) => !p.out)) {
          assert(Number.isSafeInteger(y.cash) && y.cash >= 0)
          assert.equal(y.total, y.cash + y.land + y.buildings + y.inventory - y.debt)
        }
      }
      assert(g.r.result.winnerIds.length)
      if (seed === 1) assert.equal(g.p.round, 30)
    }
})
test('public debt keeps each player’s own card allowance and pending offer if a third seat exits', () => {
  const g = game(4)
  g.hand(['cash'], 0)
  g.hand(['cash'], 1)
  g.play('card', { card: 'cash' })
  g.s.seats[1].cash = 0
  g.s.decks.public = [2]
  g.land(16)
  assert.equal(g.p.actor, 'p1')
  g.play('card', { card: 'cash' }, 'p1')
  assert.equal(g.p.seats[1].cash, 70)
  assert.equal(g.p.actions.used, true)
  g.s.seats[1].cash = 0
  g.s.decks.public = [2]
  g.land(16)
  g.play('offer', { to: 'p2', give: bundle(), want: bundle(60) }, 'p1')
  g.send('depart', { ids: ['p0'] })
  assert.equal(g.r.phase, 'trade')
  g.play('accept', {}, 'p2')
  assert.equal(g.p.bill, null)
  assert.equal(g.p.seats[1].cash, 10)
  assert.equal(g.r.phase, 'roll')
  assert.equal(g.p.turn, 'p1')
  assert.equal(g.p.seats[0].cash, 0)
})
test('industrial and tourism sets, prepaid maintenance, bank foreclosure and early departure', () => {
  const g = game(3)
  map.forEach((t, i) => {
    if (t.zone === 2) g.own(i)
    if (t.zone === 3) g.own(i, 1)
  })
  g.hand([])
  g.hand([], 1)
  g.land(20)
  g.play('repair', { i: 6 })
  assert.equal(g.p.seats[0].cash, 1498)
  g.play('endTurn')
  g.s.decks.chance = [11]
  g.land(2, 1)
  assert.equal(g.p.seats[1].cash, 1980)
  g.play('endTurn')
  g.land(20, 2)
  g.play('endTurn')
  assert.equal(g.p.seats[0].cash, 1498 + 100 - 4 - 5 - 5)
  assert.equal(g.p.seats[1].cash, 1980 - 5 - 5 - 5 - 6)
  assert.equal(g.p.tiles[6].repaired, false)
  g.send('depart', { ids: ['p0'] })
  assert.equal(g.p.tiles[6].owner, null)
  assert.equal(g.p.turn, 'p1')
})
