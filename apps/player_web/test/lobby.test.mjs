import assert from 'node:assert/strict'
import { test } from 'node:test'
import { invitation, acceptSnapshot, readSeat } from '../src/lobby.ts'

test('pasted code or same-origin invitation only, never a room number', () => {
  const url = 'http://192.168.1.3:8080'
  const key = 'aBcD_1234567890-xYz234'
  assert.equal(invitation('  ' + key + ' ', url), key)
  assert.equal(invitation(url + '/#join=' + key, url), key)
  assert.equal(invitation('http://other.invalid/#join=' + key, url), '')
  assert.equal(invitation('888888', url), '')
  assert.equal(invitation(url + '/?join=' + key, url), '')
})
test('reject stale, wrong-room and wrong-protocol snapshots', () => {
  const m = {
    roomId: 'r',
    protocolVersion: 1,
    type: 'room.snapshot',
    stateVersion: 4,
    payload: { players: [] },
  }
  assert.equal(acceptSnapshot(m, 'r', 5), false)
  assert.equal(acceptSnapshot(m, 'else', 1), false)
  assert.equal(acceptSnapshot({ ...m, protocolVersion: 2 }, 'r', 1), false)
  assert.equal(acceptSnapshot(m, 'r', 3), true)
})
test('tab storage ignores malformed sessions and does not store invite keys', () => {
  assert.equal(readSeat('bad'), null)
  assert.equal(readSeat('{}'), null)
  const seat = { roomId: 'r', playerId: 'p', sessionToken: 's', roomCode: '146200' }
  assert.deepEqual(readSeat(JSON.stringify({ ...seat, joinToken: 'never' })), seat)
})
