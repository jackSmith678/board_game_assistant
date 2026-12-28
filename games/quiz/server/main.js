const bank = [
  ['三张桌子各有四条腿，搬走一张，还剩几条桌腿？', ['4', '6', '8', '12'], 2],
  ['小雨从一楼走到三楼用了 2 分钟。每层用时相同，走到六楼共需几分钟？', ['3', '4', '5', '6'], 2],
  [
    '一杯水喝掉一半，再喝掉剩下的一半，杯里还剩原来的多少？',
    ['二分之一', '四分之一', '三分之一', '八分之一'],
    1,
  ],
  ['钟面正好三点，时针与分针的较小夹角是多少度？', ['90', '60', '120', '30'], 0],
  ['从星期五往后数三天是星期几？', ['星期六', '星期日', '星期一', '星期二'], 2],
  ['四个朋友两两握手一次，共握几次手？', ['4', '6', '8', '12'], 1],
  ['一根绳子不折叠，剪成长度相同的五段，需要剪几次？', ['3', '5', '6', '4'], 3],
  ['哪一个数既是 3 的倍数，也是 5 的倍数？', ['9', '10', '15', '21'], 2],
  ['一张正方形纸沿一条对角线剪开，得到两个什么形状？', ['三角形', '梯形', '五边形', '正方形'], 0],
  [
    '把 90 分钟换成小时和分钟，正确的是哪项？',
    ['1 小时 9 分', '1 小时 30 分', '1 小时 40 分', '2 小时'],
    1,
  ],
  ['一列队伍中，小禾前面有两人，后面有五人。队伍一共几人？', ['5', '6', '7', '8'], 3],
  ['一盒有红、蓝两色的球。至少摸出几颗就一定有两颗同色？', ['2', '3', '4', '5'], 1],
  ['如果汉字“木”表示一棵树，下面哪个字由三个“木”组成？', ['林', '本', '森', '术'], 2],
  ['哪组字颠倒顺序后会从一种饮品变成一种奶牛的称呼？', ['果汁', '牛奶', '豆浆', '绿茶'], 1],
  ['从“春夏秋冬”中去掉第二个字，剩下的顺序是什么？', ['春秋冬', '夏秋冬', '春夏冬', '春冬秋'], 0],
  ['四个连续整数的和是 10，最大的那个数是多少？', ['2', '3', '5', '4'], 3],
  ['一个正方体有几个面？', ['4', '6', '8', '12'], 1],
  ['按红、黄、蓝循环排灯，第八盏是什么颜色？', ['红', '蓝', '黄', '绿'], 2],
  ['在水平地图上，朝北站立向右转 90 度，面朝哪个方向？', ['南', '北', '西', '东'], 3],
  ['冰块完全融化后，水从固态变成了什么状态？', ['液态', '气态', '固态', '等离子态'], 0],
]

function deal(seed) {
  function shuffle(items) {
    for (let i = items.length - 1; i > 0; i--) {
      seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0
      const j = Math.floor((seed / 4294967296) * (i + 1))
      ;[items[i], items[j]] = [items[j], items[i]]
    }
    return items
  }
  return shuffle(bank.slice())
    .slice(0, 5)
    .map(([prompt, choices, correct]) => {
      const order = shuffle([0, 1, 2, 3])
      return { prompt, choices: order.map((i) => choices[i]), correct: order.indexOf(correct) }
    })
}

function step(e) {
  const s =
    e.kind === 'start'
      ? {
          deck: deal(e.seed),
          index: 0,
          scores: Object.fromEntries(e.players.map((id) => [id, 0])),
          answers: {},
          revealed: false,
        }
      : e.state
  const { scores } = s
  if (e.kind === 'depart') {
    for (const id of e.ids) {
      delete scores[id]
      delete s.answers[id]
    }
  }
  const ids = Object.keys(scores)
  let result = null
  let nextPhase = e.kind === 'start'
  if (e.kind === 'play') {
    const i = e.params.index
    if (
      e.type !== 'answer' ||
      s.revealed ||
      !ids.includes(e.playerId) ||
      e.playerId in s.answers ||
      Object.keys(e.params).length !== 1 ||
      !Number.isInteger(i) ||
      i < 0 ||
      i > 3
    )
      return { error: 'INVALID_ACTION' }
    s.answers[e.playerId] = i
  }
  if (e.kind === 'end' || !ids.length) {
    result = { aborted: true }
  } else if (s.revealed && e.kind === 'timeout') {
    s.index++
    s.answers = {}
    s.revealed = false
    nextPhase = true
  } else if (!s.revealed && (e.kind === 'timeout' || ids.every((id) => id in s.answers))) {
    for (const id of ids) if (s.answers[id] === s.deck[s.index].correct) scores[id]++
    s.revealed = true
    nextPhase = true
    if (s.index === s.deck.length - 1) {
      const best = Math.max(...Object.values(scores))
      result = { best, winnerIds: ids.filter((id) => scores[id] === best) }
    }
  }
  const { prompt, choices, correct } = s.deck[s.index]
  return {
    state: s,
    phase: result ? 'result' : s.revealed ? 'reveal' : 'answer',
    nextPhase: !!result || nextPhase,
    durationMs: s.revealed ? 4000 : 20000,
    public: {
      number: s.index + 1,
      prompt,
      choices,
      scores,
      submitted: Object.keys(s.answers).length,
      ...(s.revealed ? { correctIndex: correct } : {}),
    },
    private: Object.fromEntries(ids.map((id) => [id, { selected: s.answers[id] ?? null }])),
    result,
  }
}
