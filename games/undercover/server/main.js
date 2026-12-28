const bank = [
  ['台灯', '夜灯'],
  ['书签', '便签'],
  ['枕头', '靠垫'],
  ['毛巾', '浴巾'],
  ['雨衣', '雨伞'],
  ['闹钟', '秒表'],
  ['围裙', '袖套'],
  ['藤椅', '摇椅'],
  ['帆布包', '双肩包'],
  ['明信片', '贺卡'],
  ['香皂', '洗手液'],
  ['胶带', '胶水'],
  ['保温杯', '玻璃杯'],
  ['百叶窗', '遮光帘'],
  ['电风扇', '空调'],
  ['陶罐', '花瓶'],
  ['橘子', '柚子'],
  ['豆浆', '牛奶'],
  ['桃子', '杏子'],
  ['汤圆', '水饺'],
  ['煎饼', '蛋卷'],
  ['饼干', '曲奇'],
  ['豆腐', '豆花'],
  ['冰沙', '雪糕'],
  ['面包', '馒头'],
  ['薯条', '薯片'],
  ['柠檬茶', '酸梅汤'],
  ['莲藕', '山药'],
  ['茶叶蛋', '咸鸭蛋'],
  ['芝麻糊', '杏仁露'],
  ['蒸饺', '烧卖'],
  ['炒饭', '拌饭'],
  ['灯塔', '风车'],
  ['溪流', '瀑布'],
  ['沙滩', '沙漠'],
  ['日出', '晚霞'],
  ['露营', '野餐'],
  ['公园', '花园'],
  ['高铁', '地铁'],
  ['木桥', '石桥'],
  ['帐篷', '天幕'],
  ['缆车', '摩天轮'],
  ['路标', '地图'],
  ['帆船', '游艇'],
  ['冰雹', '雪花'],
  ['湖泊', '池塘'],
  ['小巷', '长廊'],
  ['萤火虫', '星星'],
]

function start(players, seed) {
  const pair = bank[seed % bank.length]
  const n = Math.floor(seed / bank.length)
  return {
    spy: players[Math.floor(n / 2) % players.length],
    common: pair[n % 2],
    secret: pair[1 - (n % 2)],
    alive: players,
    round: 1,
    clues: {},
    votes: {},
    candidates: [],
    runoff: false,
    tallies: [],
  }
}

function step(e) {
  const s = e.kind === 'start' ? start(e.players, e.seed) : e.state
  const invalid = { error: 'INVALID_ACTION' }
  const speaker = () => s.alive.find((id) => !(id in s.clues))
  let nextPhase = true
  let result = null
  function finish(winner) {
    result =
      winner === 'aborted'
        ? { aborted: true }
        : { winner, spy: s.spy, common: s.common, secret: s.secret }
  }
  function remove(ids) {
    s.alive = s.alive.filter((id) => !ids.includes(id))
    if (!s.alive.length) finish('aborted')
    else if (!s.alive.includes(s.spy)) finish('civilian')
    else if (s.alive.length <= 2) finish('spy')
  }
  function count() {
    const counts = Object.fromEntries(s.candidates.map((id) => [id, 0]))
    for (const id of Object.values(s.votes)) if (id) counts[id]++
    const high = Math.max(0, ...Object.values(counts))
    const leaders = s.candidates.filter((id) => counts[id] === high)
    s.tallies.push({ round: s.round, counts })
    s.votes = {}
    if (!high || (leaders.length > 1 && s.runoff)) finish('draw')
    else if (leaders.length > 1) {
      s.runoff = true
      s.candidates = leaders
    } else {
      remove(leaders)
      if (!result) {
        s.round++
        s.clues = {}
        s.candidates = []
        s.runoff = false
      }
    }
  }
  const current = speaker()
  if (e.kind === 'end') finish('aborted')
  if (e.kind === 'depart') {
    remove(e.ids)
    nextPhase = current !== speaker()
    s.candidates = s.candidates.filter((id) => s.alive.includes(id))
    for (const id of e.ids) delete s.votes[id]
    for (const id of Object.keys(s.votes)) if (e.ids.includes(s.votes[id])) s.votes[id] = null
    if (!current && !result && (!s.candidates.length || s.alive.every((id) => id in s.votes))) {
      count()
      nextPhase = true
    }
  }
  if (e.kind === 'timeout') {
    if (current) s.clues[current] = null
    else count()
  }
  if (e.kind === 'play') {
    const { playerId: id, params, type } = e
    const size = Object.keys(params).length
    if (!s.alive.includes(id)) return invalid
    if (current) {
      if (id !== current) return { error: 'NOT_YOUR_TURN' }
      const text = params.text
      if (
        type !== 'describe' ||
        size !== 1 ||
        typeof text !== 'string' ||
        !text.trim() ||
        [...text].length > 80 ||
        /[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2066-\u2069\ufeff]/.test(text)
      )
        return invalid
      s.clues[id] = text.trim()
    } else {
      if (id in s.votes) return invalid
      const target = params.targetPlayerId
      if (type === 'vote' && size === 1 && target !== id && s.candidates.includes(target))
        s.votes[id] = target
      else if (type === 'abstain' && !size) s.votes[id] = null
      else return invalid
      if (s.alive.every((p) => p in s.votes)) count()
      else nextPhase = false
    }
  }
  if (!speaker() && !s.candidates.length && !result) s.candidates = s.alive.slice()
  const { alive, round, clues, candidates, tallies } = s
  return {
    state: s,
    phase: result ? 'result' : speaker() ? 'describe' : s.runoff ? 'runoff' : 'vote',
    nextPhase: !!result || nextPhase,
    durationMs: speaker() ? 45000 : 30000,
    public: {
      alive,
      round,
      clues,
      candidates,
      tallies,
      speaker: speaker() ?? null,
      submitted: Object.keys(s.votes).length,
    },
    private: Object.fromEntries(
      alive.map((id) => [id, { word: id === s.spy ? s.secret : s.common, voted: id in s.votes }]),
    ),
    result,
  }
}
