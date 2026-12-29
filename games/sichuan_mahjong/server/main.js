// Tile ids 0..26 are 万, 筒, 条 in rank order. Only step's private projection
// carries the live hands. No client supplies a draw, a score or a seat.
const suit = (t) => Math.floor(t / 9)
const tileName = (t) => (t % 9) + 1 + '万筒条'[suit(t)]
const sort = (a) => a.sort((x, y) => x - y)
const copies = (a, t) => a.filter((x) => x === t).length
const remove = (a, t, n = 1) => {
  while (n--) a.splice(a.indexOf(t), 1)
}
function counts(a) {
  const c = Array(27).fill(0)
  for (const t of a) c[t]++
  return c
}
function groups(c) {
  const i = c.findIndex((n) => n > 0)
  if (i < 0) return true
  if (c[i] >= 3) {
    c[i] -= 3
    const ok = groups(c)
    c[i] += 3
    if (ok) return true
  }
  if (i % 9 > 6 || !c[i + 1] || !c[i + 2]) return false
  c[i]--
  c[i + 1]--
  c[i + 2]--
  const ok = groups(c)
  c[i]++
  c[i + 1]++
  c[i + 2]++
  return ok
}
function score(p, extra = null, special = '') {
  const h = extra === null ? p.hand : [...p.hand, extra]
  if (h.length + 3 * p.melds.length !== 14 || h.some((t) => suit(t) === p.lack)) return null
  const c = counts(h)
  const seven = h.length === 14 && c.every((n) => n % 2 === 0)
  const triples = c.filter((n) => n === 2).length === 1 && c.every((n) => !n || n === 2 || n === 3)
  if (
    !seven &&
    !triples &&
    !c.some((n, i) => {
      if (n < 2) return false
      c[i] -= 2
      const ok = groups(c)
      c[i] += 2
      return ok
    })
  )
    return null
  let fan = 0
  const labels = []
  function add(label, n) {
    labels.push(label)
    fan += n
  }
  if (seven) add('七对', 2)
  else if (triples) add(p.melds.length === 4 ? '金钩钓' : '碰碰胡', p.melds.length === 4 ? 2 : 1)
  const all = [...h, ...p.melds.flatMap((m) => Array(m.kind === 'peng' ? 3 : 4).fill(m.tile))]
  const full = counts(all)
  if (full.some((n) => n > 4)) return null
  if (all.every((t) => suit(t) === suit(h[0]))) add('清一色', 2)
  const roots = full.filter((n) => n === 4).length
  if (roots) add(roots + '根', roots)
  if (!labels.length) labels.push('平胡')
  if (special) add(special, 1)
  fan = Math.min(4, fan)
  return { labels, fan, points: 2 ** fan }
}
function readyValue(p) {
  let best = 0
  for (let t = 0; t < 27; t++) best = Math.max(best, score(p, t)?.points || 0)
  return best
}
function start(e) {
  let seed = e.seed
  function rand(n) {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0
    return Math.floor((seed / 4294967296) * n)
  }
  const wall = Array.from({ length: 108 }, (_, i) => i % 27)
  for (let i = 107; i > 0; i--) {
    const j = rand(i + 1)
    ;[wall[i], wall[j]] = [wall[j], wall[i]]
  }
  const dealer = rand(4)
  const seats = e.players.map((id, i) => ({
    id,
    hand: sort(wall.splice(0, i === dealer ? 14 : 13)),
    melds: [],
    river: [],
    lack: null,
    exchange: null,
    win: null,
    points: 0,
    passed: false,
  }))
  return {
    wall,
    seats,
    dealer,
    turn: dealer,
    direction: 1 + rand(3),
    phase: 'exchange',
    drawn: null,
    claim: null,
    kong: null,
    order: [],
    log: [],
    ledger: [],
    last: null,
  }
}
function step(e) {
  const s = e.kind === 'start' ? start(e) : e.state
  const seats = s.seats
  const invalid = { error: 'INVALID_ACTION' },
    wait = { error: 'NOT_YOUR_TURN' }
  let result = null,
    nextPhase = true
  const live = () => [0, 1, 2, 3].filter((i) => !seats[i].win)
  const log = (i, text) => {
    s.log.unshift({ i, text })
    s.log.length = Math.min(10, s.log.length)
  }
  function pay(from, to, amount, reason) {
    seats[from].points -= amount
    seats[to].points += amount
    s.ledger.push({ from, to, amount, reason })
  }
  function finish(reason) {
    s.phase = 'result'
    s.claim = null
    const ranking = seats
      .map((p, i) => ({ i, points: p.points }))
      .sort((a, b) => b.points - a.points)
    result = {
      reason,
      ranking,
      winnerIds: ranking.filter((r) => r.points === ranking[0].points).map((r) => seats[r.i].id),
      hands: seats.map((p) => p.hand),
      ledger: s.ledger,
    }
  }
  function settleWall() {
    const left = live()
    for (const i of left) {
      const p = seats[i]
      p.pig = p.hand.some((t) => suit(t) === p.lack)
      p.ready = p.pig ? 0 : readyValue(p)
    }
    for (const i of left) {
      const p = seats[i]
      if (p.ready) continue
      for (const entry of s.ledger.slice()) {
        if (entry.to === i && ['暗杠', '直杠', '补杠'].includes(entry.reason) && !entry.transferred)
          pay(i, entry.from, entry.amount, '退税')
      }
      if (p.pig) {
        for (let j = 0; j < 4; j++) if (!seats[j].pig) pay(i, j, 16, '查花猪')
      } else for (const j of left) if (seats[j].ready) pay(i, j, seats[j].ready, '查大叫')
    }
    finish('牌墙摸完')
  }
  function draw(i, kong = false) {
    if (live().length <= 1) return finish('三家已胡')
    if (!s.wall.length) return settleWall()
    while (seats[i].win) i = (i + 1) % 4
    s.turn = i
    s.phase = 'discard'
    s.claim = null
    if (!kong) s.kong = null
    const p = seats[i]
    p.passed = false
    s.drawn = s.wall.pop()
    p.hand.push(s.drawn)
  }
  function declareKong(i, t, kind, from = null) {
    const p = seats[i]
    const reason = { hidden: '暗杠', open: '直杠', added: '补杠' }[kind]
    if (kind === 'added') {
      remove(p.hand, t)
      p.melds.find((m) => m.kind === 'peng' && m.tile === t).kind = kind
    } else {
      remove(p.hand, t, kind === 'hidden' ? 4 : 3)
      p.melds.push({ tile: t, kind, from })
    }
    s.kong = { i, start: s.ledger.length }
    for (const j of live()) {
      if (j !== i && (kind !== 'open' || j === from)) pay(j, i, kind === 'added' ? 1 : 2, reason)
    }
    log(i, reason + (kind === 'hidden' ? '' : tileName(t)))
    draw(i, true)
  }
  function win(i, from, t, special) {
    const p = seats[i]
    const self = from === i
    const detail = score(p, self ? null : t, special)
    const amount = Math.min(16, detail.points + (self ? 1 : 0))
    const label = self ? '自摸' : special === '抢杠胡' ? '抢杠胡' : '点炮'
    for (const j of self ? live() : [from]) if (j !== i) pay(j, i, amount, label)
    s.order.push(i)
    p.win = { ...detail, amount, tile: t, from, rank: s.order.length, self }
    log(i, (self ? '自摸' : '胡') + tileName(t) + ' · ' + detail.labels.join(' '))
  }
  function own(i) {
    const p = seats[i]
    const forced = p.hand.filter((t) => suit(t) === p.lack)
    const allowed = [...new Set(forced.length ? forced : p.hand)]
    const canDraw = s.drawn !== null
    const kongs =
      canDraw && s.wall.length
        ? [...new Set(p.hand)].filter(
            (t) =>
              suit(t) !== p.lack &&
              (copies(p.hand, t) === 4 || p.melds.some((m) => m.tile === t && m.kind === 'peng')),
          )
        : []
    return { allowed, kongs, hu: canDraw ? score(p, null, s.kong ? '杠上花' : '') : null }
  }
  function offer(i, t, rob) {
    const options = [null, null, null, null]
    for (const j of live()) {
      const p = seats[j]
      if (j === i || suit(t) === p.lack) continue
      const actions = []
      if (!p.passed && score(p, t)) actions.push('hu')
      if (!rob && s.wall.length && copies(p.hand, t) >= 2) {
        if (copies(p.hand, t) === 3) actions.push('gang')
        actions.push('peng')
      }
      if (actions.length) options[j] = actions
    }
    s.claim = { from: i, tile: t, rob, options, replies: [null, null, null, null] }
    s.phase = 'claim'
    if (!options.some(Boolean)) resolve()
  }
  function resolve() {
    const { from, tile: t, rob, options, replies } = s.claim
    s.claim = null
    const order = [1, 2, 3].map((d) => (from + d) % 4)
    const winners = order.filter((j) => replies[j] === 'hu')
    for (const j of order)
      if (options[j]?.includes('hu') && replies[j] !== 'hu') seats[j].passed = true
    if (winners.length) {
      if (rob) remove(seats[from].hand, t)
      else seats[from].river.pop()
      const special = rob ? '抢杠胡' : s.kong ? '杠上炮' : ''
      for (const j of winners) win(j, from, t, special)
      if (!rob && s.kong) {
        const fees = s.ledger
          .slice(s.kong.start)
          .filter((x) => x.to === from && ['暗杠', '补杠', '直杠'].includes(x.reason))
        for (const f of fees) f.transferred = true
        const sum = fees.reduce((a, b) => a + b.amount, 0)
        winners.forEach((j, k) => {
          const amount = Math.floor(sum / winners.length) + (k < sum % winners.length ? 1 : 0)
          if (amount) pay(from, j, amount, '呼叫转移')
        })
      }
      s.kong = null
      return draw(((winners.length > 1 ? from : winners[0]) + 1) % 4)
    }
    if (rob) return declareKong(from, t, 'added')
    const j = order.find((k) => replies[k] === 'gang' || replies[k] === 'peng')
    if (j === undefined) return draw((from + 1) % 4)
    seats[from].river.pop()
    if (replies[j] === 'gang') return declareKong(j, t, 'open', from)
    remove(seats[j].hand, t, 2)
    seats[j].melds.push({ tile: t, kind: 'peng', from })
    log(j, '碰' + tileName(t))
    s.turn = j
    s.phase = 'discard'
    s.kong = null
    s.drawn = null
  }
  function discard(i, t) {
    const p = seats[i]
    remove(p.hand, t)
    sort(p.hand)
    p.river.push(t)
    s.last = { i, tile: t }
    s.drawn = null
    log(i, '打出' + tileName(t))
    offer(i, t, false)
  }
  function suits(p) {
    return [0, 1, 2]
      .map((k) => p.hand.filter((t) => suit(t) === k))
      .sort((a, b) => a.length - b.length)
  }
  function advanceSetup() {
    if (s.phase === 'exchange' && seats.every((p) => p.exchange)) {
      for (const p of seats) for (const t of p.exchange) remove(p.hand, t)
      seats.forEach((p, i) => {
        p.received = seats[(i + 4 - s.direction) % 4].exchange
        p.hand.push(...p.received)
        sort(p.hand)
      })
      for (const p of seats) p.exchange = null
      s.phase = 'lack'
    } else if (s.phase === 'lack' && seats.every((p) => p.lack !== null)) {
      s.phase = 'discard'
      s.drawn = seats[s.dealer].hand[13]
      for (const p of seats) delete p.received
    } else nextPhase = false
  }
  if (e.kind === 'play') {
    const i = seats.findIndex((p) => p.id === e.playerId),
      p = seats[i]
    if (!p || p.win) return wait
    const { type, params } = e
    const n = Object.keys(params).length,
      t = params.tile
    if (s.phase === 'exchange') {
      const a = params.tiles
      if (p.exchange) return wait
      if (
        type !== 'exchange' ||
        n !== 1 ||
        !Array.isArray(a) ||
        a.length !== 3 ||
        !a.every(
          (x) => Number.isInteger(x) && suit(x) === suit(a[0]) && copies(a, x) <= copies(p.hand, x),
        )
      )
        return invalid
      p.exchange = a
      advanceSetup()
    } else if (s.phase === 'lack') {
      if (p.lack !== null) return wait
      if (type !== 'lack' || n !== 1 || ![0, 1, 2].includes(params.suit)) return invalid
      p.lack = params.suit
      advanceSetup()
    } else if (s.phase === 'claim') {
      const c = s.claim
      if (!c.options[i] || c.replies[i]) return wait
      if (n || !(type === 'pass' || c.options[i].includes(type))) return invalid
      c.replies[i] = type
      if (c.options.every((opts, j) => !opts || c.replies[j])) resolve()
      else nextPhase = false
    } else if (s.phase === 'discard') {
      if (i !== s.turn) return wait
      const a = own(i)
      if (type === 'discard' && n === 1 && a.allowed.includes(t)) discard(i, t)
      else if (type === 'gang' && n === 1 && a.kongs.includes(t)) {
        if (copies(p.hand, t) === 4) declareKong(i, t, 'hidden')
        else offer(i, t, true)
      } else if (type === 'hu' && !n && a.hu) {
        win(i, i, s.drawn, s.kong ? '杠上花' : '')
        draw((i + 1) % 4)
      } else return invalid
    } else return invalid
  } else if (e.kind === 'timeout') {
    if (s.phase === 'exchange') {
      for (const p of seats)
        if (!p.exchange)
          p.exchange = suits(p)
            .find((a) => a.length >= 3)
            .slice(0, 3)
      advanceSetup()
    } else if (s.phase === 'lack') {
      for (const p of seats)
        if (p.lack === null)
          p.lack = [0, 1, 2].sort(
            (a, b) =>
              p.hand.filter((t) => suit(t) === a).length -
              p.hand.filter((t) => suit(t) === b).length,
          )[0]
      advanceSetup()
    } else if (s.phase === 'claim') {
      const c = s.claim
      c.options.forEach((opts, i) => {
        if (opts && !c.replies[i]) c.replies[i] = opts.includes('hu') ? 'hu' : 'pass'
      })
      resolve()
    } else {
      const a = own(s.turn)
      if (a.hu) {
        win(s.turn, s.turn, s.drawn, s.kong ? '杠上花' : '')
        draw((s.turn + 1) % 4)
      } else
        discard(s.turn, a.allowed.includes(s.drawn) ? s.drawn : a.allowed[a.allowed.length - 1])
    }
  } else if (
    e.kind === 'end' ||
    (e.kind === 'depart' && live().some((i) => e.ids.includes(seats[i].id)))
  ) {
    s.phase = 'result'
    result = { aborted: true }
  } else if (e.kind === 'depart') nextPhase = false

  const setup = ['exchange', 'lack'].includes(s.phase)
  const c = s.claim
  const personal = {}
  if (!result)
    seats.forEach((p, i) => {
      const mine = {
        hand: p.hand,
        lack: p.lack,
        received: p.received,
        selected: p.exchange,
        drawn: s.phase === 'discard' && i === s.turn ? s.drawn : null,
        melds: p.melds,
        choices: c && !c.replies[i] ? c.options[i] : null,
      }
      if (s.phase === 'discard' && i === s.turn) Object.assign(mine, own(i))
      personal[p.id] = mine
    })
  return {
    state: s,
    phase: s.phase,
    result,
    nextPhase,
    durationMs: result ? null : s.phase === 'claim' ? 12000 : 30000,
    private: personal,
    public: result?.aborted
      ? {}
      : {
          dealer: s.dealer,
          turn: setup || result ? null : s.turn,
          remaining: s.wall.length,
          log: s.log,
          last: s.last,
          direction: s.phase === 'exchange' ? null : s.direction,
          claim: c ? { from: c.from, tile: c.tile, rob: c.rob } : null,
          seats: seats.map((p) => ({
            id: p.id,
            count: p.hand.length,
            points: p.points,
            river: p.river,
            melds: p.melds.map((m) => (m.kind === 'hidden' && !result ? { kind: 'hidden' } : m)),
            lack: setup ? null : p.lack,
            submitted: s.phase === 'exchange' ? !!p.exchange : p.lack !== null,
            win: p.win,
            pig: p.pig,
            ready: p.ready,
          })),
        },
  }
}
