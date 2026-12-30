// All indices refer to the initial seating order, including after departures.
// The client uses these same definitions and the server's legal moves.
const cards = [
  { name: '冲阵', cost: 1, aim: 'other', desc: '造成 1 点伤害，命中后夺取对方 1 烽。' },
  { name: '火矢', cost: 1, aim: 'other', desc: '造成 1 点伤害，命中后随机烧掉对方 1 张手牌。' },
  { name: '破军', cost: 2, aim: 'other', desc: '摧毁营垒并攻击，造成 2 点伤害。可用响应牌抵挡。' },
  { name: '格挡', cost: 0, desc: '响应来袭，抵消这次攻击及命中效果。' },
  { name: '江垒', cost: 1, aim: 'open', desc: '为一人筑垒，自动抵消下次普通攻击。不叠加。' },
  { name: '回春', cost: 1, aim: 'hurt', desc: '为一人恢复 1 点体力，至多 4 点。' },
  { name: '密探', cost: 1, aim: 'other', desc: '私下查明一名对手的阵营，随机拿走其 1 张手牌。' },
  { name: '粮运', cost: 1, aim: 'self', desc: '自己摸 3 张牌。手牌上限为 7 张。' },
  { name: '伏弩', cost: 0, desc: '抵消这次攻击及命中效果，随机击落攻击者 1 张手牌。' },
]

const heroes = [
  { name: '曹操', skill: '征粮', aim: 'stocked', desc: '随机拿走他人至多 2 张手牌。' },
  { name: '关羽', skill: '斩关', aim: 'other', desc: '摧毁营垒，发动一次冲阵，自己再摸 1 张。' },
  { name: '赵云', skill: '银甲', aim: 'open', desc: '为一人筑垒，并令其摸 2 张牌。' },
  {
    name: '孙尚香',
    skill: '飞弦',
    aim: 'other',
    desc: '摧毁一人的营垒，直接造成 1 点伤害，无法抵挡。',
  },
  { name: '诸葛亮', skill: '望气', aim: 'self', desc: '私下看清所有阵营，自己摸 2 张牌。' },
  { name: '周瑜', skill: '借风', aim: 'other', desc: '先烧掉他人至多 2 张手牌，再对其发动火矢。' },
  { name: '黄忠', skill: '贯日', aim: 'other', desc: '不耗军令发动一次破军，可用响应牌抵挡。' },
  { name: '黄月英', skill: '巧械', aim: 'self', desc: '本回合增加 1 道军令，自己摸 2 张牌。' },
  { name: '刘备', skill: '同舟', aim: 'other', desc: '与另一人各恢复 1 点体力，各摸 1 张牌。' },
  {
    name: '张飞',
    skill: '震江',
    aim: 'other',
    desc: '拆除他人营垒，随机击落其至多 2 张牌，自己摸 1 张。',
  },
  { name: '貂蝉', skill: '摘星', aim: 'lit', desc: '从另一人处直接移走 1 烽，归于自己。' },
  { name: '夏侯惇', skill: '镇岸', aim: 'self', desc: '自己筑垒，恢复 1 点体力并摸 1 张牌。' },
  { name: '吕布', skill: '驰骋', aim: 'self', desc: '本回合立即增加 2 道军令。' },
  { name: '华佗', skill: '济世', aim: 'hurt', desc: '为一人恢复 2 点体力，至多 4 点。' },
  {
    name: '孙权',
    skill: '调兵',
    aim: 'self',
    desc: '自己摸 4 张牌，手牌上限提高到 9 张，持续整局。',
  },
  {
    name: '司马懿',
    skill: '伏线',
    aim: 'other',
    desc: '私下查明一人阵营，拿走其 1 张手牌，自己筑垒。',
  },
]
const times = { draft: 35000, act: 25000, guard: 12000, result: null }
const maxRounds = 8
const invalid = { error: 'INVALID_ACTION' }
const outOfTurn = { error: 'NOT_YOUR_TURN' }

function random(s, n) {
  s.seed = (Math.imul(s.seed, 1664525) + 1013904223) >>> 0
  return Math.floor((s.seed / 4294967296) * n)
}

function shuffle(s, list) {
  for (let i = list.length - 1; i > 0; i--) {
    const j = random(s, i + 1)
    const item = list[i]
    list[i] = list[j]
    list[j] = item
  }
  return list
}

function start(e) {
  const n = e.players.length
  const s = {
    seed: e.seed,
    seats: [],
    deck: [],
    bin: [],
    log: [],
    round: 0,
    order: [],
    ap: 0,
    lit: false,
    attack: null,
    result: null,
  }
  const half = Math.floor(n / 2)
  const camps =
    n < 4
      ? ['赤羽', '青岚', '孤舟'].slice(0, n)
      : [...Array(half).fill('赤羽'), ...Array(half).fill('青岚')]
  if (camps.length < n) camps.push('孤舟')
  shuffle(s, camps)
  const pool = shuffle(
    s,
    heroes.map((_, i) => i),
  )
  s.seats = e.players.map((id, i) => ({
    id,
    i,
    camp: camps[i],
    general: null,
    options: pool.splice(0, 2),
    hp: 4,
    fires: 0,
    wall: false,
    spent: false,
    left: false,
    hand: [],
    seen: [],
  }))
  s.first = random(s, n)
  return s
}

const alive = (p) => !p.left && p.hp > 0
const label = (p) => heroes[p.general]?.name ?? p.i + 1 + '号位'
const turn = (s) => s.seats[s.order[0]]
const limit = (p) => (p.general === 14 && p.spent ? 9 : 7)
const phase = (s) => (s.result ? 'result' : !s.round ? 'draft' : s.attack ? 'guard' : 'act')

function record(s, text) {
  s.log.unshift({ round: s.round, text })
  if (s.log.length > 36) s.log.pop()
}

function draw(s, p, count) {
  for (let i = 0; i < count && p.hand.length < limit(p); i++) {
    if (!s.deck.length) {
      s.deck = shuffle(s, s.bin)
      s.bin = []
    }
    if (!s.deck.length) break
    p.hand.push(s.deck.pop())
  }
}

function lose(s, p, count, receiver = null) {
  for (let i = 0; i < count && p.hand.length; i++) {
    if (receiver && receiver.hand.length >= limit(receiver)) break
    const [card] = p.hand.splice(random(s, p.hand.length), 1)
    if (receiver) receiver.hand.push(card)
    else s.bin.push(card)
  }
}

function discard(s, p, index) {
  const [card] = p.hand.splice(index, 1)
  s.bin.push(card)
  return card
}

function finish(s, result) {
  s.result = result
  s.attack = null
  s.order = []
  s.ap = 0
}

function score(s) {
  const camps = [...new Set(s.seats.map((p) => p.camp))]
  return camps.map((camp) => {
    const team = s.seats.filter((p) => p.camp === camp)
    const goal = team.length === 1 ? 4 : team.length * 3
    const fires = team.reduce((sum, p) => sum + p.fires, 0)
    return { camp, goal, fires, alive: team.some(alive) }
  })
}

function checkWin(s, lastRound = false) {
  const scores = score(s)
  const live = scores.filter((team) => team.alive)
  if (!live.length) {
    finish(s, { aborted: true })
    return true
  }
  const reached = live.find((team) => team.fires >= team.goal)
  if (!reached && live.length > 1 && !lastRound) return false

  const reason = reached ? '集烽' : live.length === 1 ? '独存' : '八轮决胜'
  live.sort((a, b) => b.fires * a.goal - a.fires * b.goal)
  const best = reached || live[0]
  const tied = live.filter((t) => t.fires * best.goal === best.fires * t.goal)
  const winner = tied.length === 1 ? best.camp : null
  const winnerIds = s.seats.filter((p) => p.camp === winner && !p.left).map((p) => p.id)
  finish(s, { reason, winner, winnerIds, scores })
  return true
}

// order holds only seats still due this round. It never depends on hidden camps.
function advance(s) {
  s.order = s.order.filter((i) => alive(s.seats[i]))
  if (!s.order.length) {
    if (s.round === maxRounds) {
      checkWin(s, true)
      return
    }
    s.round++
    const order = s.seats.slice(s.first).concat(s.seats.slice(0, s.first))
    s.order = order.filter(alive).map((p) => p.i)
  }
  s.ap = 2
  s.lit = false
  if (s.round > 1) draw(s, turn(s), 2)
}

function begin(s) {
  // A guaranteed sword and guard plus three random cards for each opening hand.
  const counts = [24, 15, 10, 19, 10, 12, 9, 10, 7]
  for (const p of s.seats.filter(alive)) {
    p.general ??= p.options[0]
    p.hand = [0, 3]
    counts[0]--
    counts[3]--
  }
  counts.forEach((n, card) => s.deck.push(...Array(n).fill(card)))
  shuffle(s, s.deck)
  for (const p of s.seats.filter(alive)) draw(s, p, 3)
  advance(s)
  record(s, label(turn(s)) + ' 率先出阵')
}

function targets(s, p, aim) {
  return s.seats
    .filter((q) => {
      if (!alive(q)) return false
      switch (aim) {
        case 'self':
          return p === q
        case 'other':
          return p !== q
        case 'hurt':
          return q.hp < 4
        case 'open':
          return !q.wall
        case 'lit':
          return p !== q && q.fires > 0
        case 'stocked':
          return p !== q && q.hand.length > 0 && p.hand.length < limit(p)
        default:
          return false
      }
    })
    .map((q) => q.i)
}

// Each move is also the exact wire payload. Never accept a client-supplied effect.
function moves(s, p) {
  if (!alive(p) || s.result) return []
  if (!s.round)
    return p.general == null ? p.options.map((general) => ({ type: 'pick', general })) : []
  if (s.attack) {
    if (p.i !== s.attack.target) return []
    const list = [{ type: 'pass' }]
    p.hand.forEach((card, index) => {
      if (!cards[card].cost) list.push({ type: 'block', index })
    })
    return list
  }
  if (p !== turn(s)) return []
  const list = [{ type: 'endTurn' }]
  if (!p.spent) {
    for (const target of targets(s, p, heroes[p.general].aim)) list.push({ type: 'skill', target })
  }
  p.hand.forEach((card, index) => {
    if (!s.lit) list.push({ type: 'light', index })
    const { cost, aim } = cards[card]
    if (!cost || cost > s.ap || (card === 7 && p.hand.length >= limit(p))) return
    for (const target of targets(s, p, aim)) list.push({ type: 'use', index, target })
  })
  return list
}

function steal(p, q) {
  if (!q.fires) return false
  q.fires--
  p.fires++
  return true
}

function hit(s, p, q, card) {
  const damage = card === 2 ? 2 : 1
  q.hp = Math.max(0, q.hp - damage)
  let text = label(q) + ' 体力 −' + damage
  if (card === 0 && steal(p, q)) text += '，' + label(p) + ' 夺得 1 烽'
  if (card === 1 && q.hand.length) {
    lose(s, q, 1)
    text += '，失去 1 张牌'
  }
  record(s, text)
  if (!q.hp) {
    s.bin.push(...q.hand)
    q.hand = []
    q.wall = false
    record(s, label(q) + ' 战败，隶属' + q.camp)
  }
}

function attack(s, p, q, card, breach = false) {
  if (q.wall) {
    q.wall = false
    if (card !== 2 && !breach) {
      record(s, label(q) + ' 的营垒挡下了攻击')
      return
    }
  }
  if (q.hand.some((c) => !cards[c].cost)) {
    s.attack = { card, target: q.i }
  } else hit(s, p, q, card)
}

function heal(p, n) {
  p.hp = Math.min(4, p.hp + n)
}

function spy(s, p, q) {
  if (!p.seen.includes(q.i)) p.seen.push(q.i)
  lose(s, q, 1, p)
}

function skill(s, p, q) {
  p.spent = true
  switch (p.general) {
    case 0:
      lose(s, q, 2, p)
      break
    case 1:
      draw(s, p, 1)
      attack(s, p, q, 0, true)
      break
    case 2:
      q.wall = true
      draw(s, q, 2)
      break
    case 3:
      q.wall = false
      hit(s, p, q, null)
      break
    case 4:
      p.seen = s.seats.map((r) => r.i)
      draw(s, p, 2)
      break
    case 5:
      lose(s, q, 2)
      attack(s, p, q, 1)
      break
    case 6:
      attack(s, p, q, 2)
      break
    case 7:
      s.ap++
      draw(s, p, 2)
      break
    case 8:
      heal(p, 1)
      heal(q, 1)
      draw(s, p, 1)
      draw(s, q, 1)
      break
    case 9:
      q.wall = false
      lose(s, q, 2)
      draw(s, p, 1)
      break
    case 10:
      steal(p, q)
      break
    case 11:
      p.wall = true
      heal(p, 1)
      draw(s, p, 1)
      break
    case 12:
      s.ap += 2
      break
    case 13:
      heal(q, 2)
      break
    case 14:
      draw(s, p, 4)
      break
    case 15:
      spy(s, p, q)
      p.wall = true
      break
  }
}

function act(s, p, move) {
  const q = s.seats[move.target]
  const who = q === p ? label(p) : label(p) + ' → ' + label(q)
  if (move.type === 'skill') {
    record(s, who + ' · ' + heroes[p.general].skill)
    skill(s, p, q)
    return
  }
  const card = discard(s, p, move.index)
  s.ap -= cards[card].cost
  record(s, who + ' · ' + cards[card].name)
  if (card <= 2) attack(s, p, q, card)
  if (card === 4) q.wall = true
  if (card === 5) heal(q, 1)
  if (card === 6) spy(s, p, q)
  if (card === 7) draw(s, p, 3)
}

function resolve(s, p, move) {
  switch (move.type) {
    case 'pick':
      p.general = move.general
      if (s.seats.every((q) => !alive(q) || q.general != null)) begin(s)
      return
    case 'endTurn':
      s.ap = 0
      break
    case 'light':
      discard(s, p, move.index)
      p.fires++
      s.lit = true
      s.ap--
      record(s, label(p) + ' 点燃烽台，烽火 +1')
      break
    case 'pass':
      hit(s, turn(s), p, s.attack.card)
      s.attack = null
      break
    case 'block': {
      const card = discard(s, p, move.index)
      if (card === 8) lose(s, turn(s), 1)
      record(s, label(p) + ' 以' + cards[card].name + ' 化解来袭')
      s.attack = null
      break
    }
    default:
      act(s, p, move)
  }
  if (checkWin(s) || s.attack) return
  if (s.ap === 0) {
    s.order.shift()
    advance(s)
  }
}

function depart(s, ids) {
  const current = turn(s)
  for (const p of s.seats) {
    if (p.left || !ids.includes(p.id)) continue
    p.left = true
    s.bin.push(...p.hand)
    p.hand = []
    p.wall = false
    record(s, (s.round ? label(p) : p.i + 1 + '号位') + ' 离场')
  }
  if (checkWin(s)) return true
  if (!s.round) {
    if (s.seats.some((p) => alive(p) && p.general == null)) return false
    begin(s)
    return true
  }
  s.order = s.order.filter((i) => alive(s.seats[i]))
  if (!alive(current)) {
    s.attack = null
    advance(s)
    return true
  }
  if (s.attack && !alive(s.seats[s.attack.target])) {
    s.attack = null
    if (!s.ap) {
      s.order.shift()
      advance(s)
    }
    return true
  }
  return false
}

function snapshot(s, nextPhase) {
  const stage = phase(s)
  const personal = Object.create(null)
  const scores = score(s)
  const seats = s.seats.map((p) => {
    const { id, i, hp, fires, wall, spent, left, general } = p
    if (!s.result && !left) {
      personal[id] = {
        camp: p.camp,
        goal: scores.find((t) => t.camp === p.camp).goal,
        general,
        options: !s.round ? p.options : [],
        hand: p.hand,
        intel: s.seats.map((q) => (p.seen.includes(q.i) ? q.camp : null)),
        moves: moves(s, p),
      }
    }
    return {
      id,
      i,
      hp,
      fires,
      wall,
      spent,
      left,
      count: p.hand.length,
      ready: general != null,
      general: s.round || s.result ? general : null,
      camp: s.result || !alive(p) || s.seats.length < 4 ? p.camp : null,
    }
  })
  return {
    state: s,
    phase: stage,
    durationMs: times[stage],
    nextPhase,
    public: {
      seats,
      heroes,
      cards,
      maxRounds,
      round: s.round,
      log: s.log,
      turn: turn(s)?.i ?? null,
      attack: s.attack,
      ap: s.ap,
      lit: s.lit,
      deck: s.deck.length,
      durationMs: times[stage],
    },
    private: personal,
    result: s.result,
  }
}

function step(e) {
  if (e.kind === 'start') return snapshot(start(e), true)
  const s = e.state
  if (s.result) return invalid
  let next = true
  if (e.kind === 'end') finish(s, { aborted: true })
  else if (e.kind === 'depart') next = depart(s, e.ids)
  else if (e.kind === 'timeout') {
    if (!s.round) begin(s)
    else if (s.attack) resolve(s, s.seats[s.attack.target], { type: 'pass' })
    else {
      record(s, label(turn(s)) + ' 超时收兵')
      resolve(s, turn(s), { type: 'endTurn' })
    }
  } else if (e.kind === 'play') {
    const p = s.seats.find((q) => q.id === e.playerId)
    if (!p || !alive(p)) return outOfTurn
    const choices = moves(s, p)
    if (!choices.length) return outOfTurn
    const params = e.params
    if (!params || typeof params !== 'object' || Array.isArray(params) || 'type' in params)
      return invalid
    const move = choices.find(
      (m) =>
        m.type === e.type &&
        Object.keys(m).length === Object.keys(params).length + 1 &&
        Object.keys(params).every((key) => Object.hasOwn(m, key) && params[key] === m[key]),
    )
    if (!move) return invalid
    resolve(s, p, move)
    next = !!s.round
  } else return invalid
  return snapshot(s, next)
}
