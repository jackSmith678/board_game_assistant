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

// SDK 1.0 only accepts actions from a seat. The moderator keeps controls
// after elimination but loses their vote like every other player.
function step(e) {
  const s =
    e.kind === 'start'
      ? {
          moderator: e.players[0],
          alive: e.players,
          seed: e.seed,
          round: 1,
          votes: {},
          candidates: [],
          last: null,
        }
      : e.state
  let phase = e.phase || 'deal'
  let result = null
  let nextPhase = true
  const invalid = { error: 'INVALID_ACTION' }

  function checkEnd() {
    if (!s.alive.length || (!s.spy && s.alive.length < 3)) result = { aborted: true }
    else if (s.spy && (!s.alive.includes(s.spy) || s.alive.length === 1)) {
      result = {
        winner: s.alive.includes(s.spy) ? 'spy' : 'civilian',
        spy: s.spy,
        common: s.common,
        secret: s.secret,
      }
    }
  }

  function tally() {
    const counts = Object.fromEntries(s.candidates.map((id) => [id, 0]))
    for (const target of Object.values(s.votes)) counts[target]++
    const high = Math.max(...Object.values(counts))
    const tied = s.candidates.filter((id) => counts[id] === high)
    s.last = { round: s.round, counts, runoff: phase === 'runoff' }
    s.votes = {}
    if (tied.length > 1 && phase === 'vote') {
      s.candidates = tied
      phase = 'runoff'
      return
    }
    // Use the remaining seed after the deal for a second tie.
    const out = tied[s.seed % tied.length]
    s.seed = Math.floor(s.seed / tied.length)
    Object.assign(s.last, { out, spy: out === s.spy, draw: tied.length > 1 })
    s.alive = s.alive.filter((id) => id !== out)
    s.candidates = []
    checkEnd()
    if (!result) s.round++
    phase = 'ready'
  }

  if (e.kind === 'play') {
    const { playerId: id, type, params } = e
    const size = Object.keys(params).length
    if (phase === 'vote' || phase === 'runoff') {
      const target = params.targetPlayerId
      if (
        type !== 'vote' ||
        size !== 1 ||
        !s.alive.includes(id) ||
        id in s.votes ||
        target === id ||
        !s.candidates.includes(target)
      )
        return invalid
      s.votes[id] = target
      if (s.alive.every((p) => p in s.votes)) tally()
      else nextPhase = false
    } else {
      if (id !== s.moderator) return { error: 'NOT_YOUR_TURN' }
      if (size) return invalid
      if (phase === 'deal' && type === 'deal') {
        const pair = bank[s.seed % bank.length]
        const n = Math.floor(s.seed / bank.length)
        s.common = pair[n % 2]
        s.secret = pair[1 - (n % 2)]
        s.spy = s.alive[Math.floor(n / 2) % s.alive.length]
        s.seed = Math.floor(n / (2 * s.alive.length))
        phase = 'ready'
      } else if (phase === 'ready' && type === 'startSpeech') {
        phase = 'speech'
      } else if (phase === 'speech' && type === 'startVote') {
        phase = 'vote'
        s.candidates = s.alive.slice()
      } else return invalid
    }
  } else if (e.kind === 'depart') {
    s.alive = s.alive.filter((id) => !e.ids.includes(id))
    if (e.ids.includes(s.moderator)) s.moderator = s.alive[0]
    checkEnd()
    // Restart an affected ballot so nobody votes for a departed seat.
    if (
      !result &&
      (phase === 'vote' || phase === 'runoff') &&
      s.candidates.some((id) => e.ids.includes(id))
    ) {
      s.votes = {}
      s.candidates = s.alive.slice()
      s.last = null
      phase = 'vote'
    } else if (!result && phase === 'runoff') {
      for (const id of e.ids) delete s.votes[id]
      if (s.alive.every((p) => p in s.votes)) tally()
    }
  } else if (e.kind === 'end' || e.kind === 'timeout') result = { aborted: true }

  const { moderator, alive, round, candidates, last } = s
  return {
    state: s,
    phase: result ? 'result' : phase,
    nextPhase,
    result,
    public: { moderator, alive, round, candidates, last, submitted: Object.keys(s.votes).length },
    private:
      !s.spy || result
        ? {}
        : Object.fromEntries(
            alive.map((id) => [
              id,
              { word: id === s.spy ? s.secret : s.common, voted: id in s.votes },
            ]),
          ),
  }
}
