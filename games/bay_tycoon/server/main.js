// 同桌 SDK 1.0 loads this file into a fresh QuickJS runtime for every command.
const defaults = {
  rounds: 30,
  cash: 1500,
  salary: 200,
  speed: 1,
  auctions: true,
  trading: true,
  loans: true,
  events: true,
  items: true,
}
const rules = {
  costs: [150, 250, 400],
  rentPct: [100, 150, 220, 320],
  districtPct: [120, 125, 100, 100],
  industry: 100,
  tourismPct: 150,
  interest: 5,
  mortgagePct: 50,
  salePct: 70,
  creditPct: 50,
  openingPct: 50,
  minRaise: 10,
  premium: 20,
  fare: 40,
  hand: 5,
  cardValue: 50,
  trades: 2,
  challenge: 150,
  miss: 30,
  times: [90000, 60000, 30000],
  bidTimes: [25000, 15000, 10000],
  moveTimes: [2000, 1500, 1000],
  marketPct: 75,
}
const districts = ['住宅区', '商业区', '工业区', '旅游区']
const specials = {
  start: ['起点', '经过或抵达时领取工资。传送不发工资。'],
  chance: ['机会', '抽一张个人事件卡。'],
  public: ['新闻', '抽一张影响全体玩家的公共事件卡。'],
  bank: ['银行', '停在此处可按未抵押地产估值贷款，也可部分或全部还款。'],
  market: ['市场', '限时折扣购买道具，或发起一场稀有道具拍卖。'],
  hub: ['码头', '可付船费搭乘快艇，前进 1～6 格，每回合一次。'],
  challenge: ['挑战', '猜一枚骰子的点数，猜中获得大奖，猜错支付参与费。'],
  rest: ['沙滩', '歇一歇，仍可经营和交易。'],
}
const land = (name, zone, price, base, upkeep) => ({
  kind: 'land',
  name,
  zone,
  price,
  base,
  upkeep,
})
const tile = (kind) => ({ kind, name: specials[kind][0], detail: specials[kind][1] })
// Clockwise from the lighthouse. Only indices are stored in a save.
const map = [
  tile('start'),
  land('海棠里', 0, 100, 20, 3),
  tile('chance'),
  land('椰林湾', 0, 120, 24, 3),
  land('星光街', 1, 200, 44, 6),
  tile('bank'),
  land('帆船厂', 2, 160, 32, 4),
  tile('chance'),
  land('贝壳滩', 3, 180, 36, 5),
  land('蓝屿村', 0, 140, 28, 3),
  tile('market'),
  land('珊瑚街', 1, 220, 48, 6),
  tile('chance'),
  land('风车谷', 2, 180, 36, 4),
  tile('hub'),
  land('海景台', 3, 200, 40, 5),
  tile('public'),
  land('月桂巷', 0, 160, 32, 4),
  tile('chance'),
  land('霓虹港', 1, 240, 54, 7),
  tile('rest'),
  land('造船坞', 2, 200, 40, 5),
  tile('chance'),
  land('银沙湾', 3, 220, 44, 5),
  tile('bank'),
  land('向阳里', 0, 180, 36, 4),
  tile('challenge'),
  land('水晶街', 1, 260, 58, 7),
  tile('chance'),
  land('珍珠港', 1, 280, 64, 8),
  tile('market'),
  land('海盐厂', 2, 220, 44, 5),
  tile('public'),
  land('灯塔岛', 3, 240, 48, 6),
  tile('hub'),
  tile('chance'),
  land('白帆庭', 0, 200, 40, 5),
  tile('rest'),
  tile('chance'),
  land('金帆城', 1, 300, 70, 8),
]
const card = (name, price, detail, value = 0) => ({ name, price, detail, value })
const cards = {
  lucky: card('幸运骰子', 75, '掷骰前使用，看过点数后可重掷一次。'),
  control: card('控制骰子', 120, '代替掷骰，指定前进 1～6 格。'),
  warp: card('传送卡', 80, '直接移动到指定码头，不领工资。'),
  free: card('免租卡', 130, '自动抵消一次租金。'),
  coupon: card('地产折扣卡', 60, '购买无主地产时使用，地价打七折。', 70),
  build: card('建筑优惠卡', 80, '升级时使用，建造费用打七折。', 70),
  cash: card('现金卡', 150, '立即领取 120，也可以在欠款时使用。', 120),
  repair: card('维修卡', 45, '轮初自动免除一次地产维护费。'),
  insure: card('保险卡', 70, '自动抵消一次灾害造成的地产损失。'),
  reverse: card('反向卡', 60, '掷骰后逆时针移动一次。'),
  protect: card('拍卖保护卡', 50, '特殊拍卖或加收服务费时自动免一次附加费。'),
  intel: card('市场情报卡', 40, '私下查看下一张机会和公共事件的类别。'),
}
const cardIds = Object.keys(cards)
const eventCard = (name, category, amount, effect = 'cash', weight = 1) => ({
  name,
  category,
  amount,
  effect,
  weight,
})
const personal = [
  eventCard('捡到珍珠', '特殊', 120),
  eventCard('帆船赛获奖', '社会', 100),
  eventCard('海鲜大卖', '商业', 90, 'cash', 2),
  eventCard('远洋订单', '经济', 140),
  eventCard('船票退款', '金融', 60),
  eventCard('遗失钱包', '特殊', -90),
  eventCard('水管破裂', '灾害', -50, 'property'),
  eventCard('暴雨抢修', '灾害', -35, 'property'),
  eventCard('屋顶漏水', '灾害', -65, 'property'),
  eventCard('码头罚款', '社会', -80),
  eventCard('捐助海龟', '社会', -60),
  eventCard('浮潜热潮', '商业', 80, 'tour'),
  eventCard('酒店满房', '商业', 100, 'tour'),
  eventCard('利息返还', '金融', 40, 'loan'),
  eventCard('顺风快船', '特殊', 3, 'move'),
  eventCard('环岛骑行', '特殊', 2, 'move'),
  eventCard('清仓大促', '商业', 0, 'gift'),
  eventCard('神秘漂流瓶', '特殊', 0, 'gift'),
  eventCard('广告分成', '经济', 25, 'property'),
  eventCard('海湾之星', '社会', 2, 'fame'),
  eventCard('潜水装备', '商业', -70),
  eventCard('渔船分红', '经济', 110),
]
const shared = [
  eventCard('城市庆典', '社会', 100),
  eventCard('海啸预警', '灾害', -25, 'property'),
  eventCard('港口扩建', '经济', -50),
  eventCard('消费节', '商业', 30, 'property'),
  eventCard('旅游旺季', '商业', 65, 'tour'),
  eventCard('全民补贴', '社会', 80),
  eventCard('信贷补贴', '金融', 50, 'loan'),
  eventCard('轮渡涨价', '经济', -45),
  eventCard('台风登陆', '灾害', -45, 'property'),
  eventCard('海岛嘉年华', '特殊', 0, 'gift'),
  eventCard('拍卖旺季', '商业', rules.premium, 'fee'),
  eventCard('利率上浮', '金融', -30, 'loan'),
]
const pools = { chance: personal, public: shared }
const pct = (n, rate) => Math.floor((n * rate) / 100)
const sum = (a, fn) => a.reduce((v, x) => v + fn(x), 0)
const integer = (x, min, max) => Number.isSafeInteger(x) && x >= min && x <= max
const emptyLot = () => ({
  owner: null,
  level: 0,
  built: 0,
  principal: 0,
  interest: 0,
  repaired: false,
})
const valuation = (s, i) => map[i].price + s.lots[i].built
const alive = (s) => s.seats.filter((p) => !p.out)
const seat = (s, id) => s.seats.find((p) => p.id === id)
const owned = (s, p) => s.lots.flatMap((l, i) => (l.owner === p.id ? [i] : []))
const loanBalance = (p) => sum(p.loans, (l) => l.principal + l.interest)
function credit(s, p) {
  return Math.max(
    0,
    pct(
      sum(owned(s, p), (i) => (s.lots[i].principal ? 0 : valuation(s, i))),
      rules.creditPct,
    ) - sum(p.loans, (l) => l.principal),
  )
}
function portfolio(s, p) {
  const lots = owned(s, p)
  const land = sum(lots, (i) => map[i].price),
    buildings = sum(lots, (i) => s.lots[i].built)
  const debt = loanBalance(p) + sum(lots, (i) => s.lots[i].principal + s.lots[i].interest)
  const inventory = p.hand.length * rules.cardValue
  return {
    land,
    buildings,
    debt,
    inventory,
    count: lots.length,
    levels: sum(lots, (i) => s.lots[i].level),
    total: p.cash + land + buildings + inventory - debt,
  }
}
function full(s, id, zone) {
  return (
    !!id && map.every((t, i) => t.zone !== zone || (s.lots[i].owner === id && !s.lots[i].principal))
  )
}
function rent(s, i, level = s.lots[i].level, id = s.lots[i].owner) {
  const t = map[i]
  const region = full(s, id, t.zone) ? rules.districtPct[t.zone] : 100
  return s.lots[i].principal ? 0 : Math.floor((t.base * rules.rentPct[level] * region) / 10000)
}
function random(s, n) {
  s.seed = (Math.imul(1664525, s.seed) + 1013904223) >>> 0
  return Math.floor((s.seed / 4294967296) * n)
}
function nextCard(s, kind) {
  const pool = pools[kind],
    deck = s.decks[kind]
  if (!deck.length) {
    const left = pool.map((_, i) => i)
    while (left.length) {
      let r = random(
        s,
        sum(left, (i) => pool[i].weight),
      )
      const idx = left.findIndex((i) => (r -= pool[i].weight) < 0)
      deck.push(left.splice(idx, 1)[0])
    }
    if (deck[0] === s.last[kind]) [deck[0], deck[1]] = [deck[1], deck[0]]
  }
  return pool[deck[0]]
}
function newGame(e) {
  const s = {
    seed: e.seed,
    settings: { ...defaults },
    round: 1,
    turn: 0,
    phase: 'roll',
    open: true,
    history: [],
    decks: { chance: [], public: [] },
    last: {},
    lots: map.map(emptyLot),
    feeUntil: 0,
    motion: null,
    serial: 0,
    news: null,
    auction: null,
    deal: null,
    bills: [],
    resume: null,
    loanId: 0,
    offer: null,
    seats: e.players.map((id) => ({
      id,
      pos: 0,
      cash: defaults.cash,
      out: null,
      hand: [],
      fame: 0,
      loans: [],
      peek: null,
      stats: { rent: 0, trade: 0, events: 0, used: 0, wins: 0, bids: 0 },
    })),
  }
  for (const p of s.seats) p.hand.push(cardIds[random(s, cardIds.length)])
  resetTurn(s)
  return s
}
function resetTurn(s) {
  s.actions = { managed: false, used: false, sailed: false, market: false, bank: false, trades: 0 }
  s.dice = null
  s.offer = null
  s.news = null
}
function note(s, p, text, to = null) {
  s.history.unshift({ round: s.round, id: p?.id || null, text, to })
  if (s.history.length > 48) s.history.pop()
}
function use(s, p, id, ordinary = false) {
  p.hand.splice(p.hand.indexOf(id), 1)
  if (ordinary) allowance(s).used = true
  p.stats.used++
  note(s, p, '使用' + cards[id].name)
}
function grant(s, p) {
  if (!s.settings.items || p.hand.length >= rules.hand) {
    p.cash += rules.cardValue
    return '折现 +' + rules.cardValue
  }
  const id = cardIds[random(s, cardIds.length)]
  p.hand.push(id)
  return '获得' + cards[id].name
}
function retire(s, p, reason) {
  p.record = { ...portfolio(s, p), cash: p.cash }
  p.out = reason
  for (const i of owned(s, p)) s.lots[i] = emptyLot()
  p.cash = 0
  p.hand = []
  note(s, p, reason + ' · 地产交由银行托管')
}
function finish(s) {
  s.phase = 'result'
  s.deal = s.auction = null
  const compare = (a, b) =>
    b.total - a.total || b.fame - a.fame || b.count - a.count || b.cash - a.cash
  const ranking = alive(s)
    .map((p) => ({ id: p.id, cash: p.cash, fame: p.fame, ...portfolio(s, p) }))
    .sort(compare)
  ranking.forEach((r, i) => {
    r.rank = i && compare(r, ranking[i - 1]) === 0 ? ranking[i - 1].rank : i + 1
  })
  s.result = {
    ranking,
    winnerIds: ranking.filter((r) => r.rank === 1).map((r) => r.id),
    aborted: !ranking.length,
  }
}

// All compulsory expenses go through the same queue. The next turn cannot
// start while another player still owes a public event or upkeep payment.
function bill(s, p, amount, reason, to = null) {
  if (amount > 0) s.bills.push({ id: p.id, amount, reason, to, trades: 0, used: false })
}
function settle(s, resume) {
  s.resume = resume
  while (s.bills.length) {
    const b = s.bills[0],
      p = seat(s, b.id),
      to = seat(s, b.to)
    if (!p.out && !to?.out) {
      if (p.cash < b.amount) {
        s.phase = 'debt'
        return
      }
      p.cash -= b.amount
      if (to) {
        to.cash += b.amount
        to.stats.rent += b.amount
      }
      note(s, p, b.reason + ' −' + b.amount, b.to)
    }
    s.bills.shift()
  }
  s.resume = null
  if (alive(s).length < 2) return finish(s)
  if (s.seats[s.turn].out) return advance(s)
  s.phase = resume
}
function roundStart(s) {
  for (const p of alive(s)) {
    if (full(s, p.id, 2)) {
      p.cash += rules.industry
      note(s, p, '工业区收益 +' + rules.industry)
    }
    for (const l of p.loans) {
      l.rounds++
      l.interest += Math.ceil((l.principal * l.rate) / 100)
    }
    let total = 0
    for (const i of owned(s, p)) {
      const l = s.lots[i]
      if (l.principal) l.interest += Math.ceil((l.principal * rules.interest) / 100)
      if (!l.repaired) total += map[i].upkeep
      l.repaired = false
    }
    if (total && p.hand.includes('repair')) use(s, p, 'repair')
    else bill(s, p, total, '地产维护')
  }
  settle(s, 'roll')
}
function advance(s) {
  if (alive(s).length < 2) return finish(s)
  let next = s.seats.findIndex((p, i) => i > s.turn && !p.out)
  const wrap = next < 0
  if (wrap) {
    if (s.round >= s.settings.rounds) return finish(s)
    s.round++
    next = s.seats.findIndex((p) => !p.out)
  }
  s.turn = next
  resetTurn(s)
  s.phase = 'roll'
  if (wrap) roundStart(s)
}
function sale(s, i) {
  const l = s.lots[i]
  return pct(valuation(s, i), rules.salePct) - l.principal - l.interest
}
function sell(s, p, i) {
  const value = sale(s, i)
  p.cash += value
  note(s, p, '变卖' + map[i].name + ' +' + value)
  s.lots[i] = emptyLot()
}
function liquidate(s, p) {
  const b = s.bills[0]
  if (p.hand.includes('cash') && !allowance(s).used) {
    use(s, p, 'cash', true)
    p.cash += cards.cash.value
  }
  for (const i of owned(s, p).sort((i, j) => sale(s, i) - sale(s, j))) {
    if (p.cash >= b.amount) break
    if (sale(s, i) > 0) sell(s, p, i)
  }
  if (p.cash < b.amount) {
    const to = seat(s, b.to)
    if (to) {
      to.cash += p.cash
      to.stats.rent += p.cash
    }
    note(s, p, b.reason + ' 实付 ' + p.cash + '，欠款 ' + (b.amount - p.cash), b.to)
    p.unpaid = b.amount - p.cash
    retire(s, p, '破产')
    s.bills.shift()
  }
  settle(s, s.resume)
}
function repay(p, amount) {
  p.cash -= amount
  // Service all accrued interest before touching any principal.
  for (const key of ['interest', 'principal']) {
    for (const l of p.loans) {
      const n = Math.min(l[key], amount)
      l[key] -= n
      if (key === 'interest') l.paid += n
      amount -= n
    }
  }
  p.loans = p.loans.filter((l) => l.principal)
}
function move(s, delta, source, dest = null) {
  const p = s.seats[s.turn],
    from = p.pos
  const to = dest ?? (from + delta + map.length) % map.length
  s.motion = { id: p.id, from, to, delta, source, seq: ++s.serial }
  s.phase = 'moving'
  s.news = null
}
function draw(s, p, kind) {
  const card = nextCard(s, kind)
  s.last[kind] = s.decks[kind].shift()
  const group = kind === 'public' ? alive(s) : [p]
  const results = []
  for (const x of s.seats) if (x.peek) x.peek[kind] = null
  if (card.effect === 'fee') s.feeUntil = s.round + 1
  for (const x of group) {
    x.stats.events++
    let amount = card.amount,
      text
    if (card.effect === 'move') {
      text = '前进 ' + amount + ' 格'
      move(s, amount, card.name)
    } else if (card.effect === 'gift') text = grant(s, x)
    else if (card.effect === 'fee') text = '下轮结束前拍卖加收 ' + amount
    else if (card.effect === 'fame') {
      x.fame += amount
      text = '声望 +' + amount
    } else {
      if (card.effect === 'property') {
        amount *= owned(s, x).length
        if (amount < 0 && x.hand.includes('insure')) {
          use(s, x, 'insure')
          text = '保险抵消 ' + -amount
          amount = 0
        }
      }
      if (card.effect === 'tour') {
        amount *= owned(s, x).filter((i) => map[i].zone === 3 && !s.lots[i].principal).length
        if (full(s, x.id, 3)) amount = pct(amount, rules.tourismPct)
      }
      if (card.effect === 'loan' && !x.loans.length) amount = 0
      if (amount > 0) x.cash += amount
      if (amount < 0) bill(s, x, -amount, card.name)
      text =
        text || (amount === 0 ? '无收支' : (amount > 0 ? '现金 +' : '应付 ') + Math.abs(amount))
    }
    results.push({ id: x.id, text })
    note(s, x, card.name + ' · ' + text)
  }
  s.news = { name: card.name, category: card.category, kind, results }
}
function arrive(s) {
  const p = s.seats[s.turn],
    { to, from, delta, source } = s.motion
  const wage = delta > 0 ? from + delta >= map.length : delta < 0 && from > 0 && from + delta <= 0
  if (wage) p.cash += s.settings.salary
  p.pos = to
  const t = map[to],
    l = s.lots[to]
  note(
    s,
    p,
    source +
      (delta ? ' ' + Math.abs(delta) + ' 格' : '') +
      ' · ' +
      t.name +
      (wage ? ' · 工资 +' + s.settings.salary : ''),
  )
  s.phase = 'business'
  if (t.kind === 'land') {
    if (!l.owner) {
      s.phase = 'buy'
      return
    }
    if (l.owner !== p.id && !l.principal) {
      if (p.hand.includes('free')) use(s, p, 'free')
      else bill(s, p, rent(s, to), t.name + '租金', l.owner)
    }
  } else if (pools[t.kind] && s.settings.events) {
    draw(s, p, t.kind)
    if (s.phase === 'moving') return
  } else if (t.kind === 'market' && s.settings.items) {
    s.offer = {
      discount: cardIds[random(s, cardIds.length)],
      rare: ['control', 'free', 'build'][random(s, 3)],
    }
  } else if (t.kind === 'challenge') {
    s.phase = 'challenge'
    return
  }
  settle(s, 'business')
}
function challenge(s, p, guess) {
  const answer = random(s, 6) + 1,
    win = guess === answer
  if (win) {
    p.cash += rules.challenge
    p.fame++
    p.stats.wins++
  } else bill(s, p, rules.miss, '挑战参与费')
  const text =
    (guess ? '猜 ' + guess : '超时') +
    '，开出 ' +
    answer +
    (win ? ' · 奖金 +' + rules.challenge : ' · 参与费 −' + rules.miss)
  note(s, p, text)
  s.news = { name: win ? '猜中了！' : '再接再厉', category: '挑战', results: [{ id: p.id, text }] }
  settle(s, 'business')
}
function acquire(s, p, i, price) {
  p.cash -= price
  s.lots[i].owner = p.id
  p.fame++
  note(s, p, '买下' + map[i].name + ' −' + price)
}
function openAuction(s, i, item = null) {
  const price = item ? cards[item].price : map[i].price
  const fee = item || s.round <= s.feeUntil ? rules.premium : 0
  s.auction = {
    i,
    item,
    fee,
    minimum: pct(price, rules.openingPct),
    bid: 0,
    leader: null,
    bidders: alive(s)
      .filter((p) => !item || p.hand.length < rules.hand)
      .map((p) => p.id),
  }
  s.phase = 'auction'
}
function surcharge(p, a) {
  return p.hand.includes('protect') ? 0 : a.fee
}
function closeAuction(s) {
  const a = s.auction,
    p = seat(s, a.leader)
  if (p && !p.out) {
    if (a.fee) {
      if (p.hand.includes('protect')) use(s, p, 'protect')
      else {
        p.cash -= a.fee
        note(s, p, '拍卖服务费 −' + a.fee)
      }
    }
    p.stats.bids++
    if (a.item) {
      p.cash -= a.bid
      p.hand.push(a.item)
      note(s, p, '拍得' + cards[a.item].name + ' −' + a.bid)
    } else acquire(s, p, a.i, a.bid)
  } else note(s, null, '无人竞价，流拍')
  s.auction = null
  s.phase = 'business'
}
function adjustAuction(s) {
  const a = s.auction
  if (!a.bidders.some((id) => id !== a.leader)) closeAuction(s)
}
function validBundle(s, p, v) {
  const unique = (a) => Array.isArray(a) && new Set(a).size === a.length
  return (
    v &&
    Object.keys(v).length === 3 &&
    integer(v.cash, 0, p.cash) &&
    unique(v.lots) &&
    v.lots.every(
      (i) => integer(i, 0, map.length - 1) && s.lots[i].owner === p.id && !s.lots[i].principal,
    ) &&
    unique(v.items) &&
    v.items.every((i) => integer(i, 0, p.hand.length - 1))
  )
}
function validDeal(s, d) {
  const a = seat(s, d.from),
    b = seat(s, d.to),
    left = d.give,
    right = d.want
  return (
    a &&
    b &&
    a !== b &&
    !a.out &&
    !b.out &&
    validBundle(s, a, left) &&
    validBundle(s, b, right) &&
    (left.cash ||
      right.cash ||
      left.items.length ||
      right.items.length ||
      left.lots.length ||
      right.lots.length) &&
    a.hand.length - left.items.length + right.items.length <= rules.hand &&
    b.hand.length - right.items.length + left.items.length <= rules.hand
  )
}
function resolveDeal(s, accept) {
  const d = s.deal,
    a = seat(s, d.from),
    b = seat(s, d.to)
  if (accept) {
    const left = d.give,
      right = d.want
    const newHand = (p, q, give, want) =>
      p.hand.filter((_, i) => !give.items.includes(i)).concat(want.items.map((i) => q.hand[i]))
    const hands = [newHand(a, b, left, right), newHand(b, a, right, left)]
    for (const [p, q, v] of [
      [a, b, left],
      [b, a, right],
    ]) {
      p.cash -= v.cash
      q.cash += v.cash
      p.stats.trade += left.cash + right.cash
      const names = v.lots.map((i) => map[i].name).concat(v.items.map((i) => cards[p.hand[i]].name))
      for (const i of v.lots) s.lots[i].owner = q.id
      if (v.cash || names.length)
        note(
          s,
          p,
          '成交 · ' + [v.cash ? '现金 ' + v.cash : '', ...names].filter(Boolean).join('、'),
          q.id,
        )
    }
    a.hand = hands[0]
    b.hand = hands[1]
  } else note(s, a, '交易取消', b.id)
  s.phase = d.back
  s.deal = null
  if (s.phase === 'debt') settle(s, s.resume)
}

function settingsValid(o) {
  return (
    o &&
    Object.keys(o).length === Object.keys(defaults).length &&
    integer(o.rounds, 10, 50) &&
    integer(o.cash, 500, 5000) &&
    integer(o.salary, 0, 1000) &&
    integer(o.speed, 0, 2) &&
    ['auctions', 'trading', 'loans', 'events', 'items'].every((k) => typeof o[k] === 'boolean')
  )
}
function beginRoll(s, lucky = false) {
  s.dice = random(s, 6) + 1
  if (lucky) s.phase = 'reroll'
  else move(s, s.dice, '掷骰')
}
function userTurn(s) {
  return s.phase === 'debt' ? seat(s, s.bills[0].id) : s.seats[s.turn]
}
// A bystander settling a public bill never spends the turn owner's actions.
function allowance(s) {
  const bill = s.bills[0]
  return s.phase === 'debt' && bill.id !== s.seats[s.turn].id ? bill : s.actions
}
function tradesLeft(s) {
  return rules.trades - allowance(s).trades
}
function shopPrice(s, id) {
  return s.offer?.discount === id ? pct(cards[id].price, rules.marketPct) : cards[id].price
}
function play(s, e) {
  const p = seat(s, e.playerId),
    a = s.actions,
    cfg = s.settings,
    phase = s.phase
  const { type, params: v } = e
  const check = (ok) => {
    if (!ok) throw 'INVALID_ACTION'
  }
  const only = (...keys) =>
    Object.keys(v).length === keys.length && keys.every((k) => Object.hasOwn(v, k))
  if (!p || p.out || (!['auction', 'trade'].includes(phase) && p !== userTurn(s)))
    throw 'NOT_YOUR_TURN'
  check(v && typeof v === 'object' && !Array.isArray(v))
  if (type === 'configure') {
    check(s.open && phase === 'roll' && settingsValid(v))
    s.settings = v
    for (const x of s.seats) {
      x.cash = v.cash
      if (!v.items) x.hand = []
    }
    s.open = false
    note(s, p, '已设置 ' + v.rounds + ' 轮，初始现金 ' + v.cash + '，工资 ' + v.salary)
    return
  }
  s.open = false
  if (phase === 'auction') {
    const auction = s.auction
    check(auction.bidders.includes(p.id) && p.id !== auction.leader)
    if (type === 'bid') {
      check(only('amount') && integer(v.amount, auction.minimum, p.cash - surcharge(p, auction)))
      auction.leader = p.id
      auction.bid = v.amount
      auction.minimum = v.amount + rules.minRaise
      note(s, p, '竞价 ' + v.amount)
    } else {
      check(type === 'pass' && only())
      auction.bidders = auction.bidders.filter((id) => id !== p.id)
    }
    return adjustAuction(s)
  }
  if (phase === 'trade') {
    const d = s.deal
    check(
      only() &&
        ((d.to === p.id && ['accept', 'reject'].includes(type)) ||
          (d.from === p.id && type === 'cancel')),
    )
    check(type !== 'accept' || validDeal(s, d))
    return resolveDeal(s, type === 'accept')
  }
  const canUse = (id) => cfg.items && !allowance(s).used && p.hand.includes(id)
  if (type === 'card') {
    const id = v.card
    check(canUse(id))
    if (id === 'cash') {
      check(only('card') && ['roll', 'business', 'debt', 'buy'].includes(phase))
      p.cash += cards.cash.value
      use(s, p, id, true)
      if (phase === 'debt') settle(s, s.resume)
      return
    }
    check(phase === 'roll')
    if (id === 'control') {
      check(only('card', 'steps') && integer(v.steps, 1, 6))
      s.dice = v.steps
      move(s, v.steps, '控制骰子')
    } else if (id === 'warp') {
      check(
        only('card', 'target') &&
          integer(v.target, 0, map.length - 1) &&
          map[v.target].kind === 'hub',
      )
      move(s, 0, '传送', v.target)
    } else {
      check(only('card'))
      if (id === 'reverse') {
        s.dice = random(s, 6) + 1
        move(s, -s.dice, '反向')
      } else if (id === 'lucky') beginRoll(s, true)
      else if (id === 'intel') {
        check(cfg.events)
        p.peek = { chance: nextCard(s, 'chance').category, public: nextCard(s, 'public').category }
      } else check(false)
    }
    return use(s, p, id, true)
  }
  if (phase === 'roll') {
    check(type === 'roll' && only())
    return beginRoll(s)
  }
  if (phase === 'reroll') {
    check(only() && (type === 'reroll' || type === 'keep'))
    if (type === 'reroll') beginRoll(s)
    else move(s, s.dice, '幸运骰子')
    return
  }
  const t = map[p.pos]
  if (phase === 'buy') {
    check(only() && !s.lots[p.pos].owner)
    if (type === 'pass') {
      if (cfg.auctions) return openAuction(s, p.pos)
      note(s, p, '放弃购买' + t.name)
    } else {
      const discount = type === 'coupon'
      const price = discount ? pct(t.price, cards.coupon.value) : t.price
      check((type === 'buy' || (discount && canUse('coupon'))) && p.cash >= price)
      if (discount) use(s, p, 'coupon', true)
      acquire(s, p, p.pos, price)
    }
    s.phase = 'business'
    return
  }
  if (phase === 'challenge') {
    check(type === 'guess' && only('guess') && integer(v.guess, 1, 6))
    return challenge(s, p, v.guess)
  }
  check(phase === 'business' || phase === 'debt')
  if (type === 'offer') {
    const d = { from: p.id, to: v.to, give: v.give, want: v.want, back: phase }
    check(cfg.trading && tradesLeft(s) > 0 && only('to', 'give', 'want') && validDeal(s, d))
    allowance(s).trades++
    s.deal = d
    s.phase = 'trade'
    note(s, p, '发起交易', d.to)
    return
  }
  const i = v.i,
    l = s.lots[i]
  const mine = only('i') && integer(i, 0, map.length - 1) && l.owner === p.id
  if (type === 'mortgage') {
    check(mine && !l.principal)
    l.principal = pct(valuation(s, i), rules.mortgagePct)
    p.cash += l.principal
    note(s, p, '抵押' + map[i].name + ' +' + l.principal)
  } else if (type === 'sell') {
    check(phase === 'debt' && mine && sale(s, i) > 0)
    sell(s, p, i)
  } else if (type === 'liquidate') {
    check(phase === 'debt' && only())
    return liquidate(s, p)
  } else {
    check(phase === 'business')
    if (type === 'endTurn') {
      check(only())
      return advance(s)
    }
    if (type === 'sail') {
      check(
        t.kind === 'hub' &&
          !a.sailed &&
          only('steps') &&
          integer(v.steps, 1, 6) &&
          p.cash >= rules.fare,
      )
      a.sailed = true
      p.cash -= rules.fare
      return move(s, v.steps, '快艇 −' + rules.fare)
    }
    if (type === 'borrow' || type === 'repay') {
      check(t.kind === 'bank' && cfg.loans && only('amount'))
      if (type === 'borrow') {
        check(!a.bank && integer(v.amount, 1, credit(s, p)))
        a.bank = true
        p.loans.push({
          id: ++s.loanId,
          principal: v.amount,
          rate: rules.interest,
          rounds: 0,
          interest: 0,
          paid: 0,
        })
        p.cash += v.amount
        note(s, p, '贷款 +' + v.amount)
      } else {
        check(integer(v.amount, 1, Math.min(p.cash, loanBalance(p))))
        repay(p, v.amount)
        note(s, p, '还款 −' + v.amount)
      }
      return
    }
    check(!a.managed)
    if (type === 'shop' || type === 'rare') {
      check(t.kind === 'market' && s.offer && cfg.items && p.hand.length < rules.hand)
      if (type === 'rare') {
        check(cfg.auctions && !a.market && only())
        a.market = true
        a.managed = true
        return openAuction(s, null, s.offer.rare)
      }
      check(only('card') && cardIds.includes(v.card))
      const price = shopPrice(s, v.card)
      check(price <= p.cash)
      p.cash -= price
      p.hand.push(v.card)
      note(s, p, '购入' + cards[v.card].name + ' −' + price)
    } else {
      check(mine)
      if (type === 'redeem') {
        const cost = l.principal + l.interest
        check(l.principal && p.cash >= cost)
        p.cash -= cost
        l.principal = l.interest = 0
        note(s, p, '赎回' + map[i].name + ' −' + cost)
      } else if (type === 'repair') {
        const fee = Math.floor(map[i].upkeep / 2)
        check(!l.repaired && p.cash >= fee)
        p.cash -= fee
        l.repaired = true
        note(s, p, '提前维护' + map[i].name + ' −' + fee)
      } else {
        const discount = type === 'build'
        check((type === 'upgrade' || (discount && canUse('build'))) && l.level < 3 && !l.principal)
        const cost = pct(rules.costs[l.level], discount ? cards.build.value : 100)
        check(p.cash >= cost)
        if (discount) use(s, p, 'build', true)
        p.cash -= cost
        l.built += cost
        l.level++
        p.fame++
        note(s, p, '升级' + map[i].name + '至 ' + l.level + ' 级 −' + cost)
      }
    }
    a.managed = true
  }
  if (phase === 'debt') settle(s, s.resume)
}
function timeout(s) {
  s.open = false
  switch (s.phase) {
    case 'roll':
      return beginRoll(s)
    case 'reroll':
      return move(s, s.dice, '幸运骰子')
    case 'moving':
      return arrive(s)
    case 'buy':
      return play(s, { playerId: s.seats[s.turn].id, type: 'pass', params: {} })
    case 'challenge':
      return challenge(s, s.seats[s.turn], null)
    case 'auction':
      return closeAuction(s)
    case 'trade':
      return resolveDeal(s, false)
    case 'debt':
      return liquidate(s, userTurn(s))
    case 'business':
      return advance(s)
  }
}
function depart(s, ids) {
  for (const p of alive(s)) if (ids.includes(p.id)) retire(s, p, '退出')
  if (alive(s).length < 2) return finish(s)
  if (s.deal && (ids.includes(s.deal.to) || ids.includes(s.deal.from))) resolveDeal(s, false)
  if (s.deal?.back === 'debt') return
  if (s.phase === 'debt') settle(s, s.resume)
  if (s.phase === 'debt' || s.result) return
  if (s.seats[s.turn].out) {
    s.open = false
    s.auction = s.deal = null
    return advance(s)
  }
  if (s.auction) {
    const a = s.auction
    a.bidders = a.bidders.filter((id) => !ids.includes(id))
    if (ids.includes(a.leader)) {
      a.leader = null
      a.bid = 0
      a.minimum = pct(a.item ? cards[a.item].price : map[a.i].price, rules.openingPct)
    }
    adjustAuction(s)
  }
}
function project(s, nextPhase) {
  const cfg = s.settings
  const durationMs = s.result
    ? null
    : (s.phase === 'moving'
        ? rules.moveTimes
        : s.phase === 'auction'
          ? rules.bidTimes
          : rules.times)[cfg.speed]
  const tiles = map.map((t, i) => {
    if (!t.price) return t
    const l = s.lots[i],
      cost = rules.costs[l.level] || 0
    return {
      ...t,
      ...l,
      district: districts[t.zone],
      full: full(s, l.owner, t.zone),
      rent: rent(s, i),
      next: l.level === 3 ? null : rent(s, i, l.level + 1, l.owner || s.seats[s.turn].id),
      cost,
      discount: pct(cost, cards.build.value),
      coupon: pct(t.price, cards.coupon.value),
      mortgage: pct(valuation(s, i), rules.mortgagePct),
      sale: sale(s, i),
      repairCost: Math.floor(t.upkeep / 2),
    }
  })
  const seats = s.seats.map((p) => {
    const { peek, ...visible } = p
    const stats = p.stats
    const awards = [
      stats.wins && '幸运之星',
      stats.rent >= 300 && '收租达人',
      stats.bids >= 2 && '拍卖行家',
      stats.trade >= 200 && '谈判高手',
      p.fame >= 6 && '建设先锋',
      districts.some((_, i) => full(s, p.id, i)) && '街区之王',
    ].filter(Boolean)
    return {
      ...visible,
      ...(p.record || portfolio(s, p)),
      cash: p.cash,
      awards,
      credit: credit(s, p),
      balance: loanBalance(p),
      fee: s.auction ? surcharge(p, s.auction) : 0,
    }
  })
  const { round, actions, auction, deal, news, motion, dice, offer, history, open } = s
  const catalog = Object.fromEntries(
    cardIds.map((id) => [id, { ...cards[id], sale: shopPrice(s, id) }]),
  )
  return {
    state: s,
    phase: s.phase,
    durationMs,
    nextPhase,
    result: s.result || null,
    private: Object.fromEntries(s.seats.map((p) => [p.id, { peek: p.peek }])),
    public: {
      round,
      settings: cfg,
      rules,
      open,
      turn: s.result ? null : s.seats[s.turn].id,
      actor: s.result ? null : s.deal?.to || userTurn(s).id,
      tiles,
      seats,
      actions: { ...actions, used: allowance(s).used },
      auction,
      deal,
      bill: s.bills[0] || null,
      news,
      motion,
      dice,
      offer,
      history,
      cards: catalog,
      tradesLeft: tradesLeft(s),
      feeUntil: s.feeUntil,
    },
  }
}
function step(e) {
  if (e.kind === 'start') return project(newGame(e), true)
  if (e.state.result) return { error: 'INVALID_ACTION' }
  const s = JSON.parse(JSON.stringify(e.state))
  let nextPhase = true
  if (e.kind === 'play') {
    try {
      play(s, e)
    } catch (error) {
      if (error === 'NOT_YOUR_TURN' || error === 'INVALID_ACTION') return { error }
      throw error
    }
  } else if (e.kind === 'timeout') timeout(s)
  else if (e.kind === 'end') finish(s)
  else if (e.kind === 'depart') {
    depart(s, e.ids)
    nextPhase =
      s.phase !== e.state.phase ||
      s.turn !== e.state.turn ||
      s.round !== e.state.round ||
      s.bills[0]?.id !== e.state.bills[0]?.id ||
      s.auction?.leader !== e.state.auction?.leader
  } else return { error: 'INVALID_ACTION' }
  return project(s, nextPhase)
}
