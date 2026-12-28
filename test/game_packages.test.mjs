import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'

function game(name, players, seed = 438) {
  const file = (path) =>
    readFileSync(
      new URL('../games/' + name + '/' + path, import.meta.url),
      'utf8',
    )
  const code = file('server/main.js')
  const html = file('web/index.html')
  new Function(html.match(/<script>([\s\S]+)<\/script>/)[1])
  let last
  function step(kind, data = {}) {
    const event = {
      now: 0,
      kind,
      phase: last?.phase,
      state: last?.state,
      ...data,
    }
    const out = JSON.parse(
      JSON.stringify(
        runInNewContext(
          code + '\nstep(event)',
          { event: structuredClone(event) },
          { timeout: 500 },
        ),
      ),
    )
    if (!out.error) last = out
    return out
  }
  const start = step('start', { players, mode: 'spectator', seed })
  return {
    start,
    step,
    play: (playerId, type, params = {}) =>
      step('play', { playerId, type, params }),
  }
}

test('quiz scores five rounds without revealing answers early or accepting duplicate votes', () => {
  const { start, step, play } = game('quiz', ['a', 'b'])
  let round = start
  for (let i = 0; i < 5; i++) {
    assert.equal(round.public.correctIndex, undefined)
    const index = round.state.deck[i].correct
    assert.equal(play('a', 'answer', { index }).nextPhase, false)
    assert.equal(play('a', 'answer', { index }).error, 'INVALID_ACTION')
    const reveal = step('timeout')
    assert.equal(reveal.public.correctIndex, index)
    if (i < 4) round = step('timeout')
    else assert.deepEqual(reveal.result, { best: 5, winnerIds: ['a'] })
  }
})
test('undercover deals privately, rejects out-of-turn moves and counts anonymous votes', () => {
  const players = ['a', 'b', 'c']
  const { start, play } = game('undercover', players)
  const { spy, secret } = start.state
  assert.ok(!JSON.stringify(start.public).includes(secret))
  assert.equal(play('b', 'describe', { text: '线索' }).error, 'NOT_YOUR_TURN')
  for (const id of players) play(id, 'describe', { text: '线索' })
  let out
  for (const id of players)
    out =
      id === spy
        ? play(id, 'abstain')
        : play(id, 'vote', { targetPlayerId: spy })
  assert.equal(out.result.winner, 'civilian')
  assert.equal(out.result.spy, spy)
})
test('undercover timeout, tied ballot, runoff and departure', () => {
  const { step, play } = game('undercover', ['a', 'b', 'c'])
  for (let i = 0; i < 3; i++) step('timeout')
  play('a', 'vote', { targetPlayerId: 'b' })
  play('b', 'vote', { targetPlayerId: 'a' })
  assert.equal(play('c', 'abstain').phase, 'runoff')
  assert.equal(step('timeout').result.winner, 'draw')
  const g = game('undercover', ['a', 'b', 'c', 'd'])
  assert.equal(
    g.step('depart', { ids: [g.start.state.spy] }).result.winner,
    'civilian',
  )
})

test('simple undercover: private deal, offline speech, eliminated moderator and final ballot', () => {
  const players = ['a', 'b', 'c', 'd']
  const { start, play } = game('undercover_simple', players, 150)
  const vote = (id, targetPlayerId) => play(id, 'vote', { targetPlayerId })
  assert.deepEqual(start.private, {})
  assert.equal(play('b', 'deal').error, 'NOT_YOUR_TURN')
  assert.equal(play('a', 'startVote').error, 'INVALID_ACTION')
  const deal = play('a', 'deal')
  const { spy, common, secret } = deal.state
  const civilians = players.filter((id) => id !== spy)
  for (const id of players) {
    assert.deepEqual(deal.private[id], { word: id === spy ? secret : common, voted: false })
  }
  assert.ok(!JSON.stringify(deal.public).includes(secret))
  assert.equal(play('a', 'deal').error, 'INVALID_ACTION')
  assert.equal(play('a', 'startSpeech').phase, 'speech')
  assert.equal(play('b', 'startVote').error, 'NOT_YOUR_TURN')
  assert.equal(play('a', 'startVote').phase, 'vote')
  assert.equal(vote('a', 'a').error, 'INVALID_ACTION')
  const first = vote('a', spy)
  assert.equal(first.nextPhase, false)
  assert.equal(first.private.a.voted, true)
  assert.equal(first.public.last, null)
  assert.equal(vote('a', spy).error, 'INVALID_ACTION')
  vote('b', 'a')
  vote('c', 'a')
  const reveal = vote('d', 'a')
  assert.equal(reveal.public.last.counts.a, 3)
  assert.equal(reveal.public.last.spy, false)
  assert.equal(reveal.public.round, 2)
  assert.equal(reveal.private.a, undefined)
  assert.equal(play('a', 'startSpeech').phase, 'speech')
  play('a', 'startVote')
  assert.equal(vote('a', spy).error, 'INVALID_ACTION')
  assert.equal(vote(spy, 'a').error, 'INVALID_ACTION')
  vote(spy, civilians[1])
  vote(civilians[1], spy)
  const end = vote(civilians[2], spy)
  assert.equal(end.public.last.spy, true)
  assert.deepEqual(end.result, { winner: 'civilian', spy, common, secret })
  assert.deepEqual(end.private, {})
})

test('simple undercover: two remaining players continue, tied runoff resolves', () => {
  const { play } = game('undercover_simple', ['a', 'b', 'c'])
  const vote = (id, targetPlayerId) => play(id, 'vote', { targetPlayerId })
  const { spy } = play('a', 'deal').state
  const other = spy === 'b' ? 'c' : 'b'
  play('a', 'startSpeech')
  play('a', 'startVote')
  vote('a', spy)
  vote(other, 'a')
  assert.equal(vote(spy, 'a').phase, 'ready')
  play('a', 'startSpeech')
  play('a', 'startVote')
  vote(other, spy)
  assert.equal(vote(spy, other).phase, 'runoff')
  vote(spy, other)
  const end = vote(other, spy)
  assert.equal(end.public.last.draw, true)
  assert.equal(end.result.winner, end.public.last.out === spy ? 'civilian' : 'spy')
})

test('simple undercover: moderator transfer, departed candidate, spy exit and host stop', () => {
  const { step, play } = game('undercover_simple', ['a', 'b', 'c', 'd', 'e'])
  assert.equal(step('depart', { ids: ['a'] }).public.moderator, 'b')
  const { spy } = play('b', 'deal').state
  play('b', 'startSpeech')
  play('b', 'startVote')
  play('b', 'vote', { targetPlayerId: 'd' })
  const reset = step('depart', { ids: ['d'] })
  assert.equal(reset.public.submitted, 0)
  assert.ok(!reset.public.candidates.includes('d'))
  assert.equal(step('depart', { ids: [spy] }).result.winner, 'civilian')
  assert.deepEqual(game('undercover_simple', ['a', 'b', 'c']).step('end').result, { aborted: true })
})
