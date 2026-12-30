import { test } from 'node:test'
import assert from 'node:assert/strict'
import { seatStore } from '../src/seatStore.ts'

function storage() {
  const entries = new Map()
  return {
    getItem: (key) => entries.get(key) ?? null,
    setItem: (key, value) => entries.set(key, value),
    removeItem: (key) => entries.delete(key),
    entries,
  }
}
const seat = { roomId: 'room', playerId: 'player', roomCode: '012345', sessionToken: 'secret' }

test('reopening the same room in a fresh tab restores only the identity', () => {
  const localStorage = storage()
  const first = seatStore({ localStorage, sessionStorage: storage() })
  first.save({ ...seat, joinToken: 'invite', nickname: 'A', privateState: { hand: [7] } })
  const next = seatStore({ localStorage, sessionStorage: storage() })
  assert.deepEqual(next.load(), seat)
  assert.deepEqual(next.load('room'), seat)
  assert.equal(next.load('new-room'), null)
  assert.deepEqual(
    [...localStorage.entries.values()].map((v) => JSON.parse(v)),
    [seat],
  )
})

test('replacement keeps the shared seat, explicit removal only clears the matching session', () => {
  const localStorage = storage()
  const old = seatStore({ localStorage, sessionStorage: storage() })
  const active = seatStore({ localStorage, sessionStorage: storage() })
  old.save(seat)
  old.remove(seat, 'SESSION_REPLACED')
  assert.deepEqual(active.load(), seat)
  const next = { ...seat, playerId: 'new', sessionToken: 'another' }
  active.save(next)
  old.remove(seat, 'SESSION_EXPIRED')
  assert.deepEqual(active.load(), next)
  active.remove(next)
  assert.equal(active.load(), null)
})

test('an older tab record can be promoted and cannot reappear after a kick', () => {
  const localStorage = storage()
  const sessionStorage = storage()
  sessionStorage.setItem('tongzhuo.lobby.v1', JSON.stringify(seat))
  const first = seatStore({ localStorage, sessionStorage })
  first.save(first.load())
  const next = seatStore({ localStorage, sessionStorage: storage() })
  assert.deepEqual(next.load(), seat)
  next.remove(seat, 'PLAYER_KICKED')
  assert.equal(first.load(), null)
})

test('blocked or full storage falls back to the tab or memory without interrupting play', () => {
  const tab = storage()
  const blocked = {
    get localStorage() {
      throw new Error('blocked')
    },
    sessionStorage: tab,
  }
  const first = seatStore(blocked)
  assert.equal(first.save(seat), 'tab')
  assert.deepEqual(seatStore(blocked).load(), seat)
  first.remove(seat, 'ROOM_CLOSED')
  assert.equal(first.load(), null)
  const full = storage()
  full.setItem = () => {
    throw new Error('full')
  }
  const memory = seatStore({ localStorage: full, sessionStorage: full })
  assert.equal(memory.save(seat), 'memory')
  assert.equal(memory.load(), null)
  memory.remove(seat)
})
