import assert from 'node:assert/strict'
import { test } from 'node:test'
import { invitation, acceptSnapshot, readSeat } from '../src/lobby.ts'

test('manual six-digit PIN preserves leading zeros, QR requires a same-origin invitation', () => {
  const url = 'http://192.168.1.3:8080'
  const key = 'aBcD_1234567890-xYz234'
  assert.equal(invitation('  ' + key + ' ', url), key)
  assert.equal(invitation(url + '/#join=' + key, url), key)
  assert.equal(invitation('http://other.invalid/#join=' + key, url), '')
  assert.equal(invitation(' 006701 ', url), '006701')
  for (const invalid of ['12345', '1234567', '12a345', '１２３４５６', url + '/#join=123456'])
    assert.equal(invitation(invalid, url), '')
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
test('stored identities ignore malformed sessions and never import invite keys', () => {
  assert.equal(readSeat('bad'), null)
  assert.equal(readSeat('{}'), null)
  const seat = { roomId: 'r', playerId: 'p', sessionToken: 's', roomCode: '146200' }
  for (const bad of [{ sessionToken: 'bad\nheader' }, { playerId: ' ' }, { roomCode: 'wrong' }])
    assert.equal(readSeat(JSON.stringify({ ...seat, ...bad })), null)
  assert.deepEqual(readSeat(JSON.stringify({ ...seat, joinToken: 'never' })), seat)
})
