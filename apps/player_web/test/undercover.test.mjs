import { test } from 'node:test'
import assert from 'node:assert/strict'
import { countdown } from '../src/countdown.ts'
import { myCard, canDescribe } from '../src/undercover.ts'

const snapshot = {
  status: 'playing',
  phase: 'describe',
  matchId: 'round',
  phaseId: 'one',
  deadline: 34000,
  serverOffsetMs: 2000,
  privateState: { role: 'civilian', word: '测试字段', actions: ['describe'], targets: [] },
}
test('display uses server time, counts to zero and freezes when paused', () => {
  assert.equal(countdown(snapshot, 1001), 31)
  assert.equal(countdown(snapshot, 35000), 0)
  assert.equal(
    countdown({ ...snapshot, status: 'paused', deadline: null, remainingMs: 4800 }, 800000),
    5,
  )
})
test('private controls are withheld outside a connected turn', () => {
  assert.equal(myCard(snapshot, true).word, '测试字段')
  for (const status of ['waiting', 'finished', 'paused'])
    assert.equal(myCard({ ...snapshot, status }, true), null)
  assert.equal(myCard(snapshot, false), null)
  assert.equal(myCard({ ...snapshot, privateState: null }, true), null)
  assert.equal(myCard({ ...snapshot, privateState: { word: '残留' } }, true), null)
  assert.equal(canDescribe(myCard(snapshot, true), '🍀'.repeat(80)), true)
  assert.equal(canDescribe(myCard(snapshot, true), '🍀'.repeat(81)), false)
  assert.equal(canDescribe(myCard(snapshot, true), '   '), false)
  assert.equal(canDescribe(null, '提示'), false)
})
