import assert from 'node:assert/strict'
import { test } from 'node:test'
import { readFileSync } from 'node:fs'
import { Realtime, ApiError, decodeServer } from '../src/realtime.ts'
const { client, server } = JSON.parse(
  readFileSync(new URL('../../../test/fixtures/realtime.json', import.meta.url)),
)
const identity = { roomId: 'r', playerId: 'me', sessionToken: 'test-only', roomCode: '123456' }
const frame = (type, stateVersion = 2, payload = server[type], requestId = null) =>
  JSON.stringify({
    protocolVersion: 1,
    type,
    stateVersion,
    payload,
    roomId: 'r',
    timestamp: 123,
    requestId,
  })
function fixture(t, recovery) {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout', 'setInterval'], now: 10000 })
  const sockets = [],
    states = [],
    ended = [],
    endCodes = [],
    calls = []
  const rt = new Realtime(identity, {
    open() {
      const ws = {
        readyState: 1,
        sent: [],
        send(s) {
          this.sent.push(JSON.parse(s))
        },
        close() {
          this.readyState = 3
        },
      }
      sockets.push(ws)
      return ws
    },
    async recover(v) {
      calls.push(v)
      if (recovery) return recovery()
      return { ...server['session.accepted'], roomId: 'r' }
    },
    state(s) {
      states.push(s)
    },
    end(reason, code) {
      ended.push(reason)
      endCodes.push(code)
    },
  })
  t.after(() => rt.stop())
  function auth(ws, version = 2, snapshot = server['room.snapshot']) {
    ws.onopen()
    if (ws === sockets[0]) assert.deepEqual(ws.sent[0].payload, client['session.hello'])
    else assert.equal(ws.sent[0].payload.sessionToken, client['session.hello'].sessionToken)
    ws.onmessage({
      data: frame('session.accepted', version, server['session.accepted'], ws.sent[0].requestId),
    })
    ws.onmessage({ data: frame('room.snapshot', version, snapshot) })
  }
  rt.start(false)
  auth(sockets[0])
  return { rt, sockets, ended, calls, auth, endCodes, last: () => states.at(-1), ws: sockets[0] }
}

test('all v1 server envelopes decode, malformed and foreign frames fail closed', () => {
  for (const name of Object.keys(server)) assert.equal(decodeServer(frame(name), 'r').type, name)
  for (const input of [
    '{',
    'null',
    '[]',
    frame('unknown'),
    frame('session.pong', -1),
    frame('room.snapshot', 2, {}),
    frame('session.pong', 1, null),
    frame('session.pong', 2, { serverTime: 1, pad: '字'.repeat(50000) }),
  ])
    assert.equal(decodeServer(input, 'r'), null)
  assert.equal(decodeServer(frame('room.closed'), 'other'), null)
})
test('snapshot gaps request one sync, stale and foreign views never overwrite latest', (t) => {
  const { ws, last } = fixture(t)
  for (const type of ['game.public_state', 'game.private_state'])
    ws.onmessage({ data: frame(type, 4) })
  assert.equal(ws.sent.filter((m) => m.type === 'room.sync').length, 1)
  assert.deepEqual(ws.sent.at(-1).payload, client['room.sync'])
  ws.onmessage({
    data: frame('room.snapshot', 5, {
      ...server['room.snapshot'],
      matchId: 'm',
      phaseId: 'p',
      isLocked: true,
    }),
  })
  ws.onmessage({ data: frame('room.snapshot', 4) })
  ws.onmessage({ data: frame('game.public_state', 5) })
  ws.onmessage({
    data: frame('game.private_state', 5, { matchId: 'old', phaseId: 'p', view: { choice: 3 } }),
  })
  ws.onmessage({ data: frame('game.host_view_state', 5) })
  assert.equal(last().lobby.isLocked, true)
  assert.deepEqual(last().lobby.publicState, { round: 1 })
  assert.equal(last().lobby.hostViewState, null)
  assert.equal(last().lobby.privateState, null)
})
test('silent server triggers heartbeat recovery, reconnect receives newest snapshot and ignores old callbacks', async (t) => {
  const { ws, sockets, calls, last, auth } = fixture(t)
  t.mock.timers.tick(10000)
  const ping = ws.sent.at(-1)
  assert.equal(ping.type, 'session.ping')
  ws.onmessage({ data: frame('session.pong', 2, server['session.pong'], ping.requestId) })
  t.mock.timers.tick(20000)
  assert.equal(last().connected, true)
  t.mock.timers.tick(10000)
  assert.equal(last().connected, false)
  t.mock.timers.tick(1000)
  await new Promise(setImmediate)
  assert.deepEqual(calls, [2])
  auth(sockets[1], 7, { ...server['room.snapshot'], isLocked: true })
  assert.equal(sockets[1].sent[0].payload.lastStateVersion, 2)
  ws.onclose()
  ws.onmessage({ data: frame('room.closed') })
  assert.equal(last().connected, true)
  assert.equal(last().lobby.isLocked, true)
})
test('reconnect backoff is bounded by the original recovery window', async (t) => {
  const { ws, ended, calls } = fixture(t, () => {
    throw new Error('offline')
  })
  ws.onclose()
  for (const [i, d] of [1, 2, 4, 8, 8].entries()) {
    t.mock.timers.tick(d * 1000 - 1)
    assert.equal(calls.length, i)
    t.mock.timers.tick(1)
    await new Promise(setImmediate)
    assert.equal(calls.length, i + 1)
  }
  t.mock.timers.tick(server['session.accepted'].reconnectWindowMs - 23000 - 1)
  assert.equal(ended.length, 0)
  t.mock.timers.tick(1)
  await new Promise(setImmediate)
  assert.equal(ended.length, 1)
  assert.match(ended[0], /扫码/)
})
test('the replaced page stops recovery without revoking the new page’s seat', (t) => {
  const { ws, calls, ended, endCodes } = fixture(t)
  ws.onmessage({ data: frame('session.ended') })
  ws.onclose()
  t.mock.timers.tick(200000)
  assert.equal(ended.length, 1)
  assert.equal(calls.length, 0)
  assert.deepEqual(endCodes, ['SESSION_REPLACED'])
})
test('explicit reconnect hint clears pending action and revoked HTTP recovery ends immediately', async (t) => {
  const { rt, ws, ended, last, calls } = fixture(t, () => {
    throw new ApiError('SESSION_EXPIRED', 'expired')
  })
  rt.ready(true)
  assert.deepEqual(ws.sent.at(-1).payload, client['player.ready'])
  ws.onmessage({ data: frame('session.reconnect_required') })
  assert.equal(last().pending, false)
  t.mock.timers.tick(1000)
  await new Promise(setImmediate)
  assert.match(ended[0], /扫码/)
  t.mock.timers.tick(10000)
  assert.equal(calls.length, 1)
})

test('replacement and rejection during an active restoration cannot open a late connection', async (t) => {
  let finish
  const { ws, rt, sockets, ended } = fixture(
    t,
    () =>
      new Promise((resolve) => {
        finish = resolve
      }),
  )
  ws.onclose()
  t.mock.timers.tick(1000)
  rt.stop()
  finish({ roomId: 'r', playerId: 'me' })
  await new Promise(setImmediate)
  assert.equal(ended.length, 0)
  assert.equal(sockets.length, 1)
})
test('current private view is transient and cleared by a new snapshot', (t) => {
  const { ws, last } = fixture(t)
  ws.onmessage({
    data: frame('room.snapshot', 3, { ...server['room.snapshot'], matchId: 'm', phaseId: 'p' }),
  })
  ws.onmessage({ data: frame('game.private_state', 3) })
  assert.deepEqual(last().lobby.privateState, { choice: 1 })
  ws.onmessage({
    data: frame('game.private_state', 2, { matchId: 'm', phaseId: 'p', view: { choice: 9 } }),
  })
  assert.deepEqual(last().lobby.privateState, { choice: 1 })
  ws.onmessage({ data: frame('room.snapshot', 4) })
  assert.equal(last().lobby.privateState, null)
})
test('a result is never applied as a snapshot, terminal removal cancels all timers', (t) => {
  const { ws, rt, last, ended, calls } = fixture(t)
  rt.ready(true)
  const id = ws.sent.at(-1).requestId
  ws.onmessage({ data: frame('room.action_result', 3, { applied: true, stateVersion: 3 }, id) })
  assert.equal(last().pending, false)
  assert.equal(last().lobby.players[0].isReady, false)
  ws.onmessage({ data: frame('session.ended', 3, { reason: 'PLAYER_KICKED' }) })
  t.mock.timers.tick(200000)
  assert.equal(calls.length, 0)
  assert.match(ended[0], /移出/)
})
const twoHours = 2 * 60 * 60 * 1000
test('offline seat survives two full hours before networking returns', async (t) => {
  const { rt, ws, auth, sockets, last, ended } = fixture(t, () => ({
    ...server['session.accepted'],
    roomId: 'r',
  }))
  ws.onclose()
  // Sleep the event loop while wall time advances. Process the pending retry on wake.
  t.mock.timers.setTime(Date.now() + twoHours)
  await rt.start(true)
  assert.equal(ended.length, 0)
  auth(sockets[1], 9, { ...server['room.snapshot'], isLocked: true })
  assert.equal(last().connected, true)
  assert.equal(last().lobby.isLocked, true)
  assert.equal(sockets[1].sent[0].payload.lastStateVersion, 2)
})
test('a sleeping tab resumes after two hours even without a socket close event', async (t) => {
  const { rt, ws, auth, sockets, ended, last, calls } = fixture(t)
  rt.visibility(true)
  t.mock.timers.setTime(Date.now() + twoHours)
  await rt.visibility(false)
  assert.deepEqual(calls, [2])
  auth(sockets[1], 4)
  ws.onclose()
  assert.equal(ended.length, 0)
  assert.equal(last().connected, true)
})
test('hidden retry waits for foreground, and short tab switches keep a healthy socket', async (t) => {
  const { rt, ws, calls, ended } = fixture(t)
  rt.visibility(true)
  await rt.visibility(false)
  assert.deepEqual(calls, [])
  ws.onclose()
  rt.visibility(true)
  t.mock.timers.tick(twoHours)
  assert.deepEqual(calls, [])
  assert.equal(ended.length, 0)
  await rt.visibility(false)
  assert.deepEqual(calls, [2])
})

test('game actions bind to the live phase, wait for ack and stop across pause and rematch', (t) => {
  const { ws, rt, last } = fixture(t)
  const snapshot = {
    ...server['room.snapshot'],
    status: 'playing',
    matchId: 'm1',
    phaseId: 'p1',
    privateState: { secret: 'own' },
  }
  const update = (v, patch = {}) =>
    ws.onmessage({ data: frame('room.snapshot', v, { ...snapshot, ...patch }) })
  rt.play('select', { value: 1 })
  assert.equal(ws.sent.length, 1)
  update(3)
  rt.play('select', { value: 1 })
  rt.play('select', { value: 2 })
  assert.equal(ws.sent.length, 2)
  const m = ws.sent.at(-1)
  assert.equal(m.type, 'game.action')
  assert.deepEqual(m.payload, {
    matchId: 'm1',
    phaseId: 'p1',
    actionType: 'select',
    params: { value: 1 },
  })
  assert.equal(last().pending, true)
  ws.onmessage({
    data: frame('game.action_result', 4, { applied: true, stateVersion: 4 }, m.requestId),
  })
  assert.equal(last().pending, false)
  update(4, { status: 'paused' })
  rt.play('select', { value: 3 })
  assert.equal(ws.sent.length, 2)
  update(5, { phaseId: 'p2' })
  rt.play('select', { value: 4 })
  assert.equal(ws.sent.at(-1).payload.phaseId, 'p2')
  update(6, { status: 'finished', phaseId: 'p3', privateState: null })
  assert.equal(last().pending, false)
  ws.onmessage({
    data: frame('game.private_state', 6, { matchId: 'm1', phaseId: 'p3', view: { secret: 'old' } }),
  })
  assert.equal(last().lobby.privateState, null)
  update(7, { matchId: 'm2', phaseId: 'p4', privateState: null })
  assert.equal(last().lobby.privateState, null)
  rt.stop()
})

test('game secrets are redacted while hidden or offline and refreshed on return', (t) => {
  const { rt, ws, last } = fixture(t)
  const snapshot = {
    ...server['room.snapshot'],
    status: 'playing',
    matchId: 'm',
    phaseId: 'p',
    privateState: { choice: 1 },
  }
  ws.onmessage({ data: frame('room.snapshot', 3, snapshot) })
  rt.visibility(true)
  assert.equal(last().lobby.privateState, null)
  ws.onmessage({ data: frame('room.snapshot', 4, snapshot) })
  ws.onmessage({ data: frame('game.private_state', 4) })
  assert.equal(last().lobby.privateState, null)
  rt.visibility(false)
  assert.equal(ws.sent.at(-1).type, 'room.sync')
  ws.onmessage({ data: frame('room.snapshot', 4, snapshot) })
  assert.deepEqual(last().lobby.privateState, { choice: 1 })
  ws.onclose()
  assert.equal(last().lobby.privateState, null)
  rt.stop()
})

test('a playing snapshot needs real match and phase ids, with safe optional timing', () => {
  const playing = {
    ...server['room.snapshot'],
    status: 'playing',
    matchId: 'm',
    phaseId: 'p',
    deadline: 10000,
  }
  assert.ok(decodeServer(frame('room.snapshot', 5, playing), 'r'))
  for (const bad of [
    { matchId: null },
    { phaseId: 3 },
    { deadline: -1 },
    { remainingMs: 1.5 },
    { departedIds: [false] },
  ]) {
    assert.equal(decodeServer(frame('room.snapshot', 5, { ...playing, ...bad }), 'r'), null)
  }
})
