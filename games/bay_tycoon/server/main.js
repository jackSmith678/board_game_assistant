const rounds = 18
const fare = 40
const districts = ['港口', '花街', '山麓', '艺湾', '云岸', '星岛']
const board = [
  ['灯塔', 0, 'start'],
  ['鱼市', 120, 0],
  ['茶寮', 160, 0],
  ['船坞', 200, 0],
  ['漂流瓶', 0, 'event'],
  ['花市', 160, 1],
  ['书屋', 200, 1],
  ['陶坊', 240, 1],
  ['航海站', 0, 'ticket'],
  ['保险局', 0, 'shield'],
  ['果园', 200, 2],
  ['磨坊', 240, 2],
  ['牧场', 280, 2],
  ['潮汐税', 0, 'tax'],
  ['商会', 0, 'bonus'],
  ['画廊', 200, 3],
  ['剧场', 240, 3],
  ['乐坊', 280, 3],
  ['漂流瓶', 0, 'event'],
  ['温泉', 240, 4],
  ['帆港', 280, 4],
  ['云酒店', 320, 4],
  ['保险局', 0, 'shield'],
  ['航海站', 0, 'ticket'],
  ['星塔', 240, 5],
  ['夜市', 280, 5],
  ['水族馆', 320, 5],
  ['漂流瓶', 0, 'event'],
]
const events = [
  ['渔获丰收', 120],
  ['海风节分红', 180],
  ['修补船帆', -80],
  ['风暴抢修', -120],
  ['捡到珍珠', 100],
  ['海鸟救助', -60],
  ['远洋订单', 200],
  ['市集摆摊', 80],
]

function step(e) {
  const s =
    e.kind === 'start'
      ? {
          seed: e.seed,
          round: 1,
          turn: 0,
          phase: 'move',
          history: [],
          seats: e.players.map((id) => ({
            id,
            cash: 800,
            pos: 0,
            out: null,
            tickets: 1,
            shields: 0,
          })),
          lots: board.map(() => ({ owner: null, level: 0 })),
        }
      : e.state
  let result = null
  let nextPhase = true
  const current = s.seats[s.turn]
  const active = () => s.seats.filter((p) => !p.out)
  function random(n) {
    s.seed = (Math.imul(1664525, s.seed) + 1013904223) >>> 0
    return Math.floor((s.seed / 4294967296) * n)
  }
  function log(p, text, to = null) {
    s.history.unshift({ id: p.id, text, to })
    s.history.length = Math.min(s.history.length, 12)
  }
  const value = (i) => (board[i][1] * (s.lots[i].level + 1)) / 2
  function chain(i, id) {
    if (!id || !board[i][1]) return 0
    return s.lots.filter((l, j) => l.owner === id && board[j][2] === board[i][2] && j !== i).length
  }
  function rent(i, level = s.lots[i].level, id = s.lots[i].owner) {
    return Math.round(board[i][1] * level * 0.4 * (1 + chain(i, id) * 0.25))
  }
  const worth = (p) => s.lots.reduce((sum, l, i) => sum + (l.owner === p.id ? value(i) : 0), p.cash)
  function finish() {
    const ranking = active()
      .map((p) => ({ id: p.id, total: worth(p) }))
      .sort((a, b) => b.total - a.total)
    result = ranking.length
      ? { ranking, winnerIds: ranking.filter((p) => p.total === ranking[0].total).map((p) => p.id) }
      : { aborted: true }
    s.phase = 'result'
  }
  function advance() {
    if (active().length < 2) return finish()
    do {
      s.turn = (s.turn + 1) % s.seats.length
      if (s.turn === 0) {
        if (s.round === rounds) return finish()
        s.round++
      }
    } while (s.seats[s.turn].out)
    s.phase = 'move'
  }
  function release(i) {
    s.lots[i] = { owner: null, level: 0 }
  }
  function pay(amount, reason, recipient) {
    // Sell least valuable shops first, at half of their invested cost.
    const owned = s.lots
      .map((_, i) => i)
      .filter((i) => s.lots[i].owner === current.id)
      .sort((a, b) => value(a) - value(b))
    for (const i of owned) {
      if (current.cash >= amount) break
      const proceeds = value(i) / 2
      current.cash += proceeds
      log(current, '变卖' + board[i][0] + ' +' + proceeds)
      release(i)
    }
    const paid = Math.min(amount, current.cash)
    current.cash -= paid
    if (recipient) recipient.cash += paid
    log(current, reason + ' −' + paid, recipient?.id)
    if (paid < amount) {
      current.out = '破产'
      log(current, '破产离场')
    }
  }
  function move(type, chosen) {
    const boat = type === 'boat'
    const steps = boat ? 2 : type === 'sail' ? chosen : random(6) + 1
    if (type === 'sail') current.tickets--
    if (boat) current.cash -= fare
    current.pos += steps
    const lap = current.pos >= board.length
    current.pos %= board.length
    if (lap) current.cash += 200
    const i = current.pos
    const [name, price, kind] = board[i]
    const l = s.lots[i]
    log(
      current,
      (boat ? '乘船 −40' : type === 'sail' ? '航线卡 ' + steps + ' 格' : '掷出 ' + steps + ' 点') +
        ' · ' +
        name +
        (lap ? ' · 过灯塔 +200' : ''),
    )
    if (price) {
      if (l.owner && l.owner !== current.id) {
        if (current.shields) {
          current.shields--
          log(current, '使用免租券 · 省下 ' + rent(i))
        } else
          pay(
            rent(i),
            name + '付租',
            s.seats.find((p) => p.id === l.owner),
          )
      } else if (l.level < 3) {
        const cost = l.owner ? price / 2 : price
        if (current.cash >= cost) {
          s.phase = 'invest'
          return
        }
        log(current, '资金不足，跳过投资')
      }
    } else if (kind === 'shield') {
      current.shields++
      log(current, '保险局 · 免租券 +1')
    } else if (kind === 'ticket') {
      current.tickets++
      log(current, '航海站 · 航线卡 +1')
    } else if (kind === 'bonus') {
      const bonus = 80 + 40 * s.lots.filter((l) => l.owner === current.id).length
      current.cash += bonus
      log(current, '商会分红 +' + bonus)
    } else if (kind === 'tax') pay(100, '潮汐税')
    else if (kind === 'event') {
      const [label, amount] = events[random(events.length)]
      if (amount < 0) pay(-amount, label)
      else {
        current.cash += amount
        log(current, label + ' +' + amount)
      }
    }
    advance()
  }
  if (e.kind === 'play' || e.kind === 'timeout') {
    const auto = e.kind === 'timeout'
    const type = auto ? (s.phase === 'move' ? 'roll' : 'pass') : e.type
    const invalid = { error: 'INVALID_ACTION' }
    if (!auto && e.playerId !== current.id) return { error: 'NOT_YOUR_TURN' }
    const params = auto ? {} : e.params
    if (type === 'sail') {
      if (
        s.phase !== 'move' ||
        current.tickets < 1 ||
        Object.keys(params).length !== 1 ||
        !Number.isInteger(params.steps) ||
        params.steps < 1 ||
        params.steps > 6
      )
        return invalid
      move(type, params.steps)
    } else if (Object.keys(params).length) return invalid
    else if (s.phase === 'move') {
      if (type !== 'roll' && !(type === 'boat' && current.cash >= fare)) return invalid
      move(type)
    } else if (s.phase === 'invest') {
      const i = current.pos,
        l = s.lots[i]
      if (type === 'invest') {
        const cost = l.owner ? board[i][1] / 2 : board[i][1]
        current.cash -= cost
        l.owner = current.id
        l.level++
        log(current, (l.level === 1 ? '买入' : '扩建') + board[i][0] + ' −' + cost)
      } else if (type !== 'pass') return invalid
      else log(current, auto ? '超时跳过投资' : '放弃投资')
      advance()
    } else return invalid
  } else if (e.kind === 'depart') {
    for (const p of active()) {
      if (!e.ids.includes(p.id)) continue
      p.out = '退出'
      s.lots.forEach((l, i) => {
        if (l.owner === p.id) release(i)
      })
      log(p, '退出海湾')
    }
    if (active().length <= 1) finish()
    else if (current.out) advance()
    else nextPhase = false
  } else if (e.kind === 'end') finish()

  const tiles = board.map(([name, price, kind], i) => {
    const { owner, level } = s.lots[i]
    return {
      name,
      price,
      owner,
      level,
      kind: price ? 'shop' : kind,
      district: price ? districts[kind] : null,
      bonus: chain(i, owner) * 25,
      rent: rent(i),
      cost: level ? price / 2 : price,
      nextRent: level === 3 ? null : rent(i, level + 1, owner || s.seats[s.turn].id),
    }
  })
  return {
    state: s,
    phase: s.phase,
    nextPhase,
    durationMs: result ? null : 30000,
    private: {},
    result,
    public: {
      round: s.round,
      rounds,
      fare,
      turn: result ? null : s.seats[s.turn].id,
      tiles,
      seats: s.seats.map((p) => ({ ...p, total: worth(p) })),
      history: s.history,
    },
  }
}
