<script setup lang="ts">
import { computed, ref, onMounted, onUnmounted } from 'vue'
import { avatars, acceptSnapshot, invitation, readSeat, requestId } from './lobby'
import type { Identity, Snapshot, Envelope } from './lobby'

type Summary = {
  roomId: string
  roomCode: string
  playerCount: number
  maxPlayers: number
  isLocked: boolean
}
const storeKey = 'tongzhuo.lobby.v1'
const code = ref('')
const summary = ref<Summary | null>(null)
const nickname = ref('')
const avatar = ref('leaf')
const seat = ref<Identity | null>(null)
const lobby = ref<Snapshot | null>(null)
const me = computed(() => lobby.value?.players.find((p) => p.playerId === seat.value?.playerId))
const busy = ref(false)
const connected = ref(false)
const pending = ref('')
const note = ref('')
const confirming = ref(false)
let key = ''
let version = 0
let socket: WebSocket | undefined
let timeout = 0
let first = location.hash ? invitation(location.href, location.origin) : ''
if (location.hash) history.replaceState(null, '', location.pathname)
function save(identity: Identity | null) {
  seat.value = identity
  try {
    if (identity) sessionStorage.setItem(storeKey, JSON.stringify(identity))
    else sessionStorage.removeItem(storeKey)
  } catch {
    if (identity) note.value = '浏览器未开启会话存储，刷新后可能需要重新加入。'
  }
}
function detach() {
  window.clearTimeout(timeout)
  const previous = socket
  socket = undefined
  previous?.close()
  connected.value = false
  pending.value = ''
}
function end(reason: string) {
  detach()
  save(null)
  confirming.value = false
  lobby.value = null
  version = 0
  summary.value = null
  key = ''
  code.value = ''
  nickname.value = ''
  note.value = reason
}
function lost() {
  detach()
  note.value = '连接中断，请确认房主仍在前台并检查网络。'
}
function transmit(type: string, payload: object, id = requestId()) {
  if (socket?.readyState !== WebSocket.OPEN || !seat.value) return
  socket.send(
    JSON.stringify({
      protocolVersion: 1,
      requestId: id,
      roomId: seat.value.roomId,
      timestamp: Date.now(),
      type,
      payload,
    }),
  )
}
function connect() {
  detach()
  if (!seat.value) return
  note.value = ''
  const url = new URL('/ws', location.href)
  url.protocol = location.protocol === 'https:' ? 'wss:' : 'ws:'
  const ws = new WebSocket(url)
  socket = ws
  timeout = window.setTimeout(lost, 7000)
  ws.onopen = () => {
    if (ws === socket && seat.value)
      transmit('session.hello', { sessionToken: seat.value.sessionToken })
  }
  ws.onclose = () => {
    if (ws === socket) lost()
  }
  ws.onmessage = (e) => {
    if (ws !== socket || !seat.value) return
    let msg: Envelope
    try {
      msg = JSON.parse(e.data)
    } catch {
      return
    }
    if (msg.protocolVersion !== 1 || msg.roomId !== seat.value.roomId) return
    if (msg.type === 'session.accepted' && msg.payload.playerId !== seat.value.playerId) {
      end('身份不匹配，请重新加入。')
      return
    }
    if (msg.type === 'room.closed') {
      end('房主已关闭房间')
      return
    }
    if (msg.type === 'session.ended') {
      end(
        msg.payload.reason === 'PLAYER_KICKED'
          ? '你已被房主移出房间。'
          : msg.payload.reason === 'SESSION_REPLACED'
            ? '已在其他页面连接。'
            : '会话已结束，请重新加入。',
      )
      return
    }
    if (msg.type === 'session.error') {
      const error = msg.payload.message ?? '请求未完成'
      if (
        ['SESSION_EXPIRED', 'ROOM_NOT_FOUND', 'ROOM_CLOSED'].includes(msg.payload.errorCode ?? '')
      ) {
        end(error)
        return
      }
      if (msg.requestId === pending.value) {
        pending.value = ''
        window.clearTimeout(timeout)
      }
      note.value = error
      return
    }
    if (msg.type === 'room.action_result' && msg.requestId === pending.value) {
      pending.value = ''
      window.clearTimeout(timeout)
    }
    if (acceptSnapshot(msg, seat.value.roomId, version)) {
      version = msg.stateVersion
      lobby.value = msg.payload
      if (!connected.value) window.clearTimeout(timeout)
      connected.value = true
    }
  }
}
async function api<T>(path: string, token: string, fields?: object): Promise<T> {
  const abort = new AbortController()
  const timer = window.setTimeout(() => abort.abort(), 7000)
  try {
    const reply = await fetch('/api/' + path, {
      method: fields ? 'POST' : 'GET',
      cache: 'no-store',
      redirect: 'error',
      signal: abort.signal,
      headers: {
        Authorization: 'Bearer ' + token,
        ...(fields ? { 'Content-Type': 'application/json' } : {}),
      },
      body: fields
        ? JSON.stringify({ requestId: requestId(), protocolVersion: 1, ...fields })
        : undefined,
    })
    const data = await reply.json()
    if (!reply.ok) {
      if (
        ['INVALID_JOIN_TOKEN', 'SESSION_EXPIRED', 'ROOM_CLOSED', 'ROOM_NOT_FOUND'].includes(
          data.errorCode,
        )
      )
        end(data.message)
      throw new Error(data.message ?? '请求失败')
    }
    return data.data
  } finally {
    window.clearTimeout(timer)
  }
}
async function run(fn: () => Promise<void>) {
  if (busy.value) return
  busy.value = true
  note.value = ''
  try {
    await fn()
  } catch (e) {
    note.value =
      e instanceof Error &&
      !(e instanceof TypeError || e instanceof DOMException || e instanceof SyntaxError)
        ? e.message
        : '无法连接，请检查网络和房主地址。'
  } finally {
    busy.value = false
  }
}
function verify() {
  const value = invitation(code.value, location.origin)
  if (!value) {
    note.value = '请填写房主提供的加入凭证或本站邀请链接，房间号无法入座。'
    return
  }
  return run(async () => {
    const result = await api<Summary>('room', value)
    key = value
    code.value = ''
    summary.value = result
  })
}
function join() {
  const room = summary.value
  if (!room || !nickname.value.trim()) return
  return run(async () => {
    const reply = await api<Identity>('join', key, {
      roomId: room.roomId,
      nickname: nickname.value,
      avatarId: avatar.value,
    })
    save({
      roomId: room.roomId,
      roomCode: room.roomCode,
      playerId: reply.playerId,
      sessionToken: reply.sessionToken,
    })
    key = ''
    summary.value = null
    version = 0
    connect()
  })
}
function resume() {
  const saved = seat.value
  if (!saved) return
  return run(async () => {
    await api('reconnect', saved.sessionToken, { roomId: saved.roomId, lastStateVersion: version })
    if (seat.value === saved) connect()
  })
}
function ready() {
  if (!connected.value || pending.value || !me.value) return
  pending.value = requestId()
  note.value = ''
  transmit('player.ready', { isReady: !me.value.isReady }, pending.value)
  timeout = window.setTimeout(lost, 6000)
}
function leave() {
  const saved = seat.value
  if (!saved) return
  return run(async () => {
    await api('leave', saved.sessionToken, { roomId: saved.roomId })
    end('你已离开房间。')
  })
}
function restore(e: PageTransitionEvent) {
  if (e.persisted && seat.value) resume()
}
onMounted(async () => {
  window.addEventListener('pageshow', restore)
  try {
    seat.value = readSeat(sessionStorage.getItem(storeKey))
  } catch {
    /* Private browsing may block storage. */
  }
  // A new invitation can reuse a tab that still holds a previous room's seat.
  if (seat.value) await resume()
  if (!seat.value && first) {
    code.value = first
    verify()
  }
  first = ''
})
onUnmounted(() => {
  window.removeEventListener('pageshow', restore)
  detach()
})
</script>

<template>
  <header><img src="/src/dice.svg" width="32" height="32" alt="" />同桌 <span>玩家端</span></header>
  <div v-if="note" role="status" class="notice">{{ note }}</div>
  <template v-if="seat">
    <section class="hero">
      <small
        >房间 {{ seat.roomCode }} · {{ connected ? '已连接' : note ? '未连接' : '连接中' }}</small
      >
      <h1>等待大厅</h1>
      <p v-if="lobby">
        {{ lobby.players.filter((p) => p.isReady && p.connectionStatus === 'connected').length }}
        人已准备 · {{ lobby.isLocked ? '房间已锁定' : '开放加入' }}
      </p>
    </section>
    <section v-if="lobby" class="panel">
      <div class="row">
        <h2>本桌玩家</h2>
        <strong>{{ lobby.players.length }} / {{ lobby.maxPlayers }}</strong>
      </div>
      <ul>
        <li v-for="p in lobby.players" :key="p.playerId">
          <span class="avatar">{{ avatars[p.avatarId] }}</span>
          <div class="name">
            {{ p.nickname }}<small v-if="p.playerId === seat.playerId"> 我</small>
          </div>
          <span :class="{ ready: p.isReady && p.connectionStatus === 'connected' }">{{
            p.connectionStatus === 'disconnected' ? '离线' : p.isReady ? '已准备' : '未准备'
          }}</span>
        </li>
      </ul>
    </section>
    <button v-if="connected" :disabled="!!pending || !me || busy" @click="ready">
      {{ me?.isReady ? '取消准备' : '准备' }}
    </button>
    <button v-else-if="note" :disabled="busy" @click="resume">恢复原席位</button>
    <p v-if="connected" class="hint">本版仅同步大厅状态，准备后不会自动开局。</p>
    <button v-if="!confirming" class="plain" :disabled="busy" @click="confirming = true">
      离开房间
    </button>
    <div v-else class="panel">
      <p>离开后将释放席位，原会话失效。</p>
      <div class="row">
        <button class="plain" @click="confirming = false">取消</button>
        <button class="danger" :disabled="busy" @click="leave">确认离开</button>
      </div>
    </div>
    <button
      v-if="!connected && note"
      class="plain"
      :disabled="busy"
      @click="end('已清除本机记录。未释放的席位将保留至超时。')"
    >
      清除本机记录
    </button>
  </template>
  <template v-else>
    <section class="hero">
      <small>{{ summary ? '房间已确认' : '同一局域网 · 无需账号' }}</small>
      <h1>{{ summary ? '房间 ' + summary.roomCode : '加入朋友的房间' }}</h1>
      <p v-if="summary">
        {{ summary.playerCount }} / {{ summary.maxPlayers }} 人已入座 ·
        {{ summary.isLocked ? '已锁定' : '开放加入' }}
      </p>
      <p v-else>扫描房主的二维码，或输入房主展示的加入凭证。</p>
    </section>
    <form v-if="!summary" class="panel" @submit.prevent="verify">
      <label for="code">加入凭证</label>
      <input
        id="code"
        v-model="code"
        placeholder="凭证或完整邀请链接"
        type="password"
        autocomplete="off"
        autocapitalize="none"
        spellcheck="false"
        maxlength="512"
        required
      />
      <button :disabled="busy">{{ busy ? '正在确认…' : '确认房间' }}</button>
    </form>
    <form v-else class="panel" @submit.prevent="join">
      <label for="nickname">你的昵称</label>
      <input
        id="nickname"
        v-model="nickname"
        placeholder="输入 1 至 16 个字符"
        maxlength="32"
        autocomplete="off"
        required
      />
      <fieldset>
        <legend>选择头像</legend>
        <div class="choices">
          <button
            v-for="(emoji, id) in avatars"
            :key="id"
            type="button"
            :aria-label="emoji"
            :aria-pressed="avatar === id"
            @click="avatar = id"
          >
            {{ emoji }}
          </button>
        </div>
      </fieldset>
      <button :disabled="busy || !nickname.trim()">{{ busy ? '正在加入…' : '加入房间' }}</button>
      <button type="button" class="plain" :disabled="busy" @click="end('')">更换房间</button>
    </form>
    <p class="hint">房间号用于核对。请仅在可信网络中加入。</p>
  </template>
</template>
