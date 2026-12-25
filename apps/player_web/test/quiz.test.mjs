import { test } from 'node:test'
import assert from 'node:assert/strict'
import { canAnswer, ranking } from '../src/quiz.ts'

test('only a connected unanswered seat can submit in a question phase', () => {
  const s = {
    matchId: 'm',
    phaseId: 'q',
    phase: 'question',
    status: 'playing',
    privateState: { selected: null, actions: ['answer'] },
  }
  assert.equal(canAnswer(s, true, false), true)
  assert.equal(canAnswer(s, false, false), false)
  assert.equal(canAnswer(s, true, true), false)
  for (const part of [
    { privateState: null },
    { privateState: { actions: ['answer'], selected: 0 } },
    { phase: 'reveal' },
    { status: 'paused' },
    { status: 'finished' },
  ]) {
    assert.equal(canAnswer({ ...s, ...part }, true, false), false)
  }
})
test('ranking uses only active server scores, including ties', () => {
  assert.deepEqual(ranking({ a: 1, b: 3, c: 3 }), [
    ['b', 3],
    ['c', 3],
    ['a', 1],
  ])
})
