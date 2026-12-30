<script setup lang="ts">
import { computed, ref, onMounted, onUnmounted, watch } from 'vue'

import MatchScreen from './MatchScreen.vue'
import RoomActions from './RoomActions.vue'

import { avatars, invitation, requestId, timing } from './lobby'
import { Realtime, ApiError } from './realtime'
import { seatStore } from './seatStore'
import type { Identity, Snapshot, Timing } from './lobby'

type Summary = {
  roomId: string
  roomCode: string
  playerCount: number
  maxPlayers: number
  isLocked: boolean
  status: string
}
const store = seatStore(window)
const persistence = ref<ReturnType<typeof store.save>>('memory')
const recoveryHint = computed(() => {
  if (persistence.value === 'browser') return '误关页面后，用这个浏览器重新打开原链接即可恢复席位。'
  if (persistence.value === 'tab') return '浏览器仅允许在当前标签页保存席位。请保留此标签页。'
  return '浏览器未允许保存席位。请勿刷新或关闭此页面。'
})
const code = ref('')
const summary = ref<Summary | null>(null)
const nickname = ref('')
const avatar = ref('leaf')
const seat = ref<Identity | null>(null)
const lobby = ref<Snapshot | null>(null)
const me = computed(() => lobby.value?.players.find((p) => p.playerId === seat.value?.playerId))
const busy = ref(false)
const connected = ref(false)
const pending = ref(false)
const note = ref('')
let key = ''
let connection: Realtime | undefined
let first = location.hash ? invitation(location.href, location.origin) : ''
if (location.hash) history.replaceState(null, '', location.pathname)
function end(reason: string, reasonCode?: string) {
  connection?.stop()
  connection = undefined
  connected.value = pending.value = false
  if (seat.value) store.remove(seat.value, reasonCode)
  seat.value = null
  lobby.value = null
  summary.value = null
  key = ''
  code.value = ''
  nickname.value = ''
  note.value = reason
}

function connect(saved: Identity, recover: boolean) {
  connection?.stop()
  key = ''
  summary.value = null
  seat.value = saved
  persistence.value = store.save(saved)
  connection = new Realtime(saved, {
    open() {
      const url = new URL('/ws', location.href)
      url.protocol = location.protocol === 'https:' ? 'wss:' : 'ws:'
      return new WebSocket(url)
    },
    recover: (lastStateVersion) =>
      api('reconnect', saved.sessionToken, { roomId: saved.roomId, lastStateVersion }),
    state(current) {
      lobby.value = current.lobby
      connected.value = current.connected
      pending.value = current.pending
      note.value = current.note
    },
    end,
  })
  return connection.start(recover)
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
    if (!reply.ok) throw new ApiError(data.errorCode, data.message ?? '请求失败')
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
    if (
      e instanceof ApiError &&
      ['INVALID_JOIN_TOKEN', 'SESSION_EXPIRED', 'ROOM_CLOSED', 'ROOM_NOT_FOUND'].includes(e.code)
    ) {
      end(e.message)
      return
    }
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
    note.value = '请输入 6 位数字凭证或粘贴本站邀请链接。'
    return
  }
  return run(async () => {
    const result = await api<Summary>('room', value)
    code.value = ''
    // The host may have opened a different room at the same address.
    const saved = store.load(result.roomId)
    if (saved) {
      await connect(saved, true)
      if (seat.value) return
    }
    key = value
    summary.value = result
  })
}
function join() {
  const room = summary.value
  if (!room || !nickname.value.trim()) return
  return run(async () => {
    // Another tab may have joined while this form was open.
    const saved = store.load(room.roomId)
    if (saved) return connect(saved, true)
    const reply = await api<Identity & Timing>('join', key, {
      roomId: room.roomId,
      nickname: nickname.value,
      avatarId: avatar.value,
    })
    await connect(
      {
        roomId: room.roomId,
        roomCode: room.roomCode,
        playerId: reply.playerId,
        sessionToken: reply.sessionToken,
        timing: timing(reply),
      },
      false,
    )
  })
}
function resume() {
  return connection?.start(true)
}
watch(
  () => lobby.value?.matchId,
  () => window.scrollTo(0, 0),
)
function clearSeat() {
  end('已清除本机记录。未释放的席位将保留至超时。')
}
function play(type: string, params: Record<string, unknown>) {
  connection?.play(type, params)
}
function ready() {
  if (me.value) connection?.ready(!me.value.isReady)
}
function leave() {
  const saved = seat.value
  if (!saved) return
  return run(async () => {
    await api('leave', saved.sessionToken, { roomId: saved.roomId })
    end('你已离开房间。')
  })
}
function offline() {
  connection?.offline()
}
function visibilityChanged() {
  connection?.visibility(document.hidden)
}
function online() {
  if (!document.hidden && !connected.value && seat.value) resume()
}
function restore(e: PageTransitionEvent) {
  if (e.persisted && seat.value) resume()
}
onMounted(() => {
  document.addEventListener('visibilitychange', visibilityChanged)
  window.addEventListener('pageshow', restore)
  window.addEventListener('online', online)
  window.addEventListener('offline', offline)
  if (first) {
    code.value = first
    first = ''
    return verify()
  }
  const saved = store.load()
  if (saved) return connect(saved, true)
})
onUnmounted(() => {
  document.removeEventListener('visibilitychange', visibilityChanged)
  window.removeEventListener('pageshow', restore)
  window.removeEventListener('online', online)
  window.removeEventListener('offline', offline)
  connection?.stop()
})
</script>

<template>
  <MatchScreen
    v-if="seat && lobby?.matchId"
    :key="lobby.matchId"
    :snapshot="lobby"
    :seat="seat"
    :connected="connected"
    :pending="pending || busy"
    :busy="busy"
    :note="note"
    :recovery-hint="recoveryHint"
    @play="play"
    @resume="resume"
    @clear="clearSeat"
    @leave="leave"
  />
  <div v-else class="lobby">
    <header>
      <img src="/src/dice.svg" width="32" height="32" alt="" />同桌 <span>玩家端</span>
    </header>
    <div v-if="note" role="status" class="notice">{{ note }}</div>
    <template v-if="seat">
      <section class="hero">
        <small
          >房间 {{ seat.roomCode }} · {{ connected ? '已连接' : note ? '恢复中' : '连接中' }}</small
        >
        <h1>等待大厅</h1>
        <p v-if="lobby">
          {{ lobby.players.filter((p) => p.isReady && p.connectionStatus === 'connected').length }}
          人已准备 · {{ lobby.isLocked ? '房间已锁定' : '开放加入' }}
        </p>
      </section>
      <section v-if="lobby" class="panel">
        <p v-if="!connected" class="hint">联网后会自动恢复原席位。以下为断线前的名单。</p>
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
      <button v-if="connected" :disabled="pending || !me || busy" @click="ready">
        {{ me?.isReady ? '取消准备' : '准备' }}
      </button>
      <button v-else-if="note" :disabled="busy" @click="resume">立即重试</button>
      <p class="hint">{{ recoveryHint }}</p>
      <details v-if="connected && lobby?.gameName" class="panel">
        <summary>
          {{ lobby.gameName }} · {{ lobby.minPlayers }} 至 {{ lobby.maxPlayers }} 人 · 查看玩法
        </summary>
        <p>{{ lobby.gameRules }}</p>
      </details>
      <RoomActions
        :busy="busy"
        :can-clear="!connected && !!note"
        @leave="leave"
        @clear="clearSeat"
      />
    </template>
    <template v-else>
      <section class="hero">
        <small>{{ summary ? '房间已确认' : '同一局域网 · 无需账号' }}</small>
        <h1>{{ summary ? '房间 ' + summary.roomCode : '加入朋友的房间' }}</h1>
        <p v-if="summary">
          {{ summary.playerCount }} / {{ summary.maxPlayers }} 人已入座 ·
          {{ summary.status !== 'waiting' ? '已开局' : summary.isLocked ? '已锁定' : '开放加入' }}
        </p>
        <p v-else>扫描房主的二维码，或输入二维码下方的 6 位数字。</p>
      </section>
      <form v-if="!summary" class="panel" @submit.prevent="verify">
        <label for="code">6 位加入凭证</label>
        <input
          id="code"
          v-model="code"
          inputmode="numeric"
          placeholder="6 位数字或粘贴邀请链接"
          type="password"
          autocomplete="off"
          autocapitalize="none"
          spellcheck="false"
          maxlength="512"
          required
        />
        <button :disabled="busy">{{ busy ? '正在确认…' : '确认房间' }}</button>
      </form>
      <section v-else-if="summary.status !== 'waiting'" class="panel">
        <p>这个浏览器没有本房间的有效席位。请用入座时的浏览器打开原链接。</p>
        <button class="plain" :disabled="busy" @click="end('')">更换房间</button>
      </section>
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
  </div>
</template>
