import { test } from 'node:test'
import assert from 'node:assert/strict'
import { packageAction, packageSnapshot } from '../src/packageBridge.ts'
const s = {
  matchId: 'm',
  phaseId: 'p',
  status: 'playing',
  players: [],
  hostViewState: { secret: 1 },
  sessionToken: 'token',
  privateState: { mine: true },
}
const action = { kind: 'play', matchId: 'm', phaseId: 'p', type: 'tap', params: {} }
test('only live package actions for the active turn may enter the player transport', () => {
  assert.equal(packageAction(s, action)?.type, 'tap')
  for (const change of [
    { kind: 'host.command' },
    { matchId: 'old' },
    { phaseId: 'old' },
    { params: [] },
    { params: { playerId: 'me' } },
    { type: '' },
    { type: 'tap', actor: 'a' },
  ]) {
    assert.equal(packageAction(s, { ...action, ...change }), undefined)
  }
  assert.equal(packageAction({ ...s, status: 'paused' }, action), undefined)
})
test('the game frame receives a projection without platform data', () => {
  const snap = packageSnapshot(s, 'me', false)
  assert.equal(snap.me, 'me')
  assert.deepEqual(snap.privateState, s.privateState)
  assert.equal('sessionToken' in snap, false)
  assert.equal('hostViewState' in snap, false)
})
