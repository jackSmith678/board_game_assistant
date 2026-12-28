import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'

function game(name, players) {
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
  const start = step('start', { players, mode: 'spectator', seed: 438 })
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
