<script setup lang="ts">
import { computed, ref, onMounted, onUnmounted, watch } from 'vue'
import MatchBoard from './MatchBoard.vue'
import PackageBoard from './PackageBoard.vue'
import QuizBoard from './QuizBoard.vue'
import { avatars, invitation, readSeat, requestId, timing } from './lobby'
import { Realtime, ApiError } from './realtime'
import type { Identity, Snapshot, Timing } from './lobby'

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
const pending = ref(false)
const note = ref('')
const confirming = ref(false)
let key = ''
let connection: Realtime | undefined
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
function end(reason: string) {
  connection?.stop()
  connection = undefined
  connected.value = pending.value = false
  save(null)
  confirming.value = false
  lobby.value = null
  summary.value = null
  key = ''
  code.value = ''
  nickname.value = ''
  note.value = reason
}

function connect(recover: boolean) {
  const saved = seat.value
  if (!saved) return
  connection?.stop()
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
    key = value
    code.value = ''
    summary.value = result
  })
}
function join() {
  const room = summary.value
  if (!room || !nickname.value.trim()) return
  return run(async () => {
    const reply = await api<Identity & Timing>('join', key, {
      roomId: room.roomId,
      nickname: nickname.value,
      avatarId: avatar.value,
    })
    save({
      roomId: room.roomId,
      roomCode: room.roomCode,
      playerId: reply.playerId,
      sessionToken: reply.sessionToken,
      timing: timing(reply),
    })
    key = ''
    summary.value = null
    await connect(false)
  })
}
function resume() {
  return connection?.start(true)
}
watch(
  () => lobby.value?.matchId,
  () => {
    confirming.value = false
    window.scrollTo(0, 0)
  },
)
watch(
  () => lobby.value?.phaseId,
  () => {
    if (
      lobby.value?.status === 'finished' ||
      (lobby.value?.publicState as { speakerId?: string })?.speakerId === seat.value?.playerId ||
      lobby.value?.phase === 'vote' ||
      lobby.value?.phase === 'runoff'
    )
      window.scrollTo(0, 0)
  },
)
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
onMounted(async () => {
  document.addEventListener('visibilitychange', visibilityChanged)
  window.addEventListener('pageshow', restore)
  window.addEventListener('online', online)
  window.addEventListener('offline', offline)
  try {
    seat.value = readSeat(sessionStorage.getItem(storeKey))
  } catch {
    /* Private browsing may block storage. */
  }
  // A new invitation can reuse a tab that still holds a previous room's seat.
  if (seat.value) await connect(true)
  if (!seat.value && first) {
    code.value = first
    verify()
  }
  first = ''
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
  <header><img src="/src/dice.svg" width="32" height="32" alt="" />同桌 <span>玩家端</span></header>
  <div v-if="note" role="status" class="notice">{{ note }}</div>
  <template v-if="seat">
    <template v-if="lobby?.matchId">
      <QuizBoard
        v-if="lobby.gameId === 'quiz_original'"
        :key="lobby.matchId"
        :snapshot="lobby"
        :me="seat.playerId"
        :connected="connected"
        :pending="pending || busy"
        @play="play"
      />
      <MatchBoard
        v-else-if="lobby.gameId === 'undercover_original'"
        :key="lobby.matchId"
        :snapshot="lobby"
        :me="seat.playerId"
        :connected="connected"
        :pending="pending || busy"
        @play="play"
      />
      <template v-else-if="lobby.gameId?.includes('.')">
        <PackageBoard
          v-if="connected"
          :key="lobby.matchId"
          :snapshot="lobby"
          :me="seat.playerId"
          :pending="pending || busy"
          @play="play"
        />
        <p v-else class="notice">正在恢复游戏连接…</p>
      </template>
      <p v-else class="notice">当前网页不支持这款游戏，请刷新页面。</p>
      <button v-if="!connected && note" :disabled="busy" @click="resume">立即重试</button>
    </template>
    <template v-else>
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
        <p v-if="!connected" class="hint">
          请保留此标签页，联网后会自动恢复原席位。以下为断线前的名单。
        </p>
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
      <details v-if="connected && lobby?.gameId === 'quiz_original'" class="panel">
        <summary>五题小赛 · 2 至 10 人 · 查看玩法</summary>
        <p>全员准备后随机抽五题，每题 20 秒。点选即提交，答对加 1 分，答错或超时不加分。</p>
        <p>每题结束后揭晓答案。总分最高者获胜，可以并列。退出后不再参与排名。</p>
      </details>
      <details v-else-if="connected && lobby?.gameId === 'undercover_original'" class="panel">
        <summary>词间暗号 · 3 至 10 人 · 查看玩法</summary>
        <p>全员准备后由房主开局。只有一名卧底，拿到的词与大家不同。</p>
        <p>每人用 45 秒公开描述自己的词，别直接说出暗号。超时跳过。</p>
        <p>30 秒内匿名投票，超时算弃票。最高票出局，平票加投一次，再平或全弃票则平局。</p>
        <p>找出卧底，普通方获胜。卧底坚持到只剩一名普通玩家就获胜。</p>
      </details>
    </template>
    <button v-if="!confirming" class="plain" :disabled="busy" @click="confirming = true">
      离开房间
    </button>
    <div v-else class="panel">
      <p>
        {{
          lobby?.matchId && lobby.status !== 'finished'
            ? '离开后将永久出局，无法再恢复本局席位。'
            : '离开后将释放席位，原会话失效。'
        }}
      </p>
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
