<script setup lang="ts">
import { computed, ref, onMounted, onUnmounted, watch } from 'vue'
import type { Snapshot } from './lobby'
import { avatars } from './lobby'
import { countdown } from './countdown'
import { canDescribe, myCard } from './undercover'
import type { Outcome, PublicBoard } from './undercover'

const props = defineProps<{
  snapshot: Snapshot
  me: string
  connected: boolean
  pending: boolean
}>()
const emit = defineEmits<{ play: [type: string, params: Record<string, unknown>] }>()
const now = ref(Date.now())
const revealed = ref(false)
const text = ref('')
const target = ref('')
const s = computed(() => props.snapshot)
const board = computed(() => s.value.publicState as PublicBoard)
const result = computed(() => (s.value.status === 'finished' ? (s.value.result as Outcome) : null))
const card = computed(() => myCard(s.value, props.connected))
const describe = computed(() => card.value?.actions.includes('describe'))
const voting = computed(() => card.value?.actions.includes('vote'))
const paused = computed(() => s.value.status === 'paused')
const seconds = computed(() => countdown(s.value, now.value))
const name = (id?: string | null) =>
  s.value.players.find((p) => p.playerId === id)?.nickname ?? '已离开'
const headline = computed(() => {
  if (result.value)
    return { spy: '卧底获胜', civilian: '普通方获胜', draw: '本局平局', aborted: '本局已中止' }[
      result.value.winner
    ]
  if (paused.value) return '已暂停'
  if (s.value.phase === 'describe')
    return board.value.speakerId === props.me
      ? '轮到你描述'
      : `轮到 ${name(board.value.speakerId)} 描述`
  return s.value.phase === 'runoff' ? '平票加投' : '匿名投票'
})
const reasons: Record<string, string> = {
  found: '卧底已出局。',
  parity: '卧底人数已达到普通玩家人数。',
  tie: '加投后仍然平票。',
  abstained: '本轮全部弃票。',
  empty: '没有存活玩家，未公开答案。',
  host: '房主结束了本局，未公开答案。',
}
function label(id: string, online: boolean) {
  if (s.value.departedIds?.includes(id)) return '已离开'
  if (!board.value.aliveIds.includes(id)) return '已出局'
  if (!online) return '离线'
  if (board.value.speakerId === id) return '描述中'
  if (!result.value && s.value.phase === 'runoff' && board.value.candidateIds.includes(id))
    return '加投候选'
  return ''
}
let tick: number, cover: number
function hide() {
  window.clearTimeout(cover)
  revealed.value = false
}
function flip() {
  if (revealed.value) return hide()
  revealed.value = true
  cover = window.setTimeout(hide, 6000)
}
function send(type: string, params: Record<string, unknown>) {
  if (!card.value?.actions.includes(type) || props.pending) return
  hide()
  emit('play', type, params)
}
function reset() {
  text.value = ''
  target.value = ''
  hide()
}
watch(
  () => [s.value.phaseId, s.value.status, props.connected, card.value?.word] as const,
  (v, old) => {
    if (v.some((field, i) => field !== old[i])) reset()
  },
)
onMounted(() => {
  tick = window.setInterval(() => (now.value = Date.now()), 500)
  window.addEventListener('blur', hide)
  window.addEventListener('pagehide', reset)
  document.addEventListener('visibilitychange', hide)
})
onUnmounted(() => {
  window.clearInterval(tick)
  hide()
  window.removeEventListener('blur', hide)
  window.removeEventListener('pagehide', reset)
  document.removeEventListener('visibilitychange', hide)
})
</script>

<template>
  <section class="hero game-hero">
    <div class="row">
      <small>词间暗号 / 第 {{ board.round }} 轮</small>
      <strong v-if="!result && connected" class="clock">{{ seconds }} 秒</strong>
    </div>
    <h1 aria-live="polite">{{ headline }}</h1>
    <p v-if="!connected">当前显示上次同步的局面，恢复连接后可继续。</p>
    <p v-else-if="result">{{ reasons[result.reason] }}</p>
    <p v-else-if="paused">房主恢复后将按剩余时间继续。</p>
    <p v-else-if="s.phase === 'describe'">{{ board.aliveIds.length }} 人在场 · 依座次轮流描述</p>
    <p v-else>{{ board.submitted }} / {{ board.aliveIds.length }} 人已提交 · 超时视为弃票</p>
  </section>
  <template v-if="result">
    <section v-if="result.winner !== 'aborted' && result.spyId" class="panel">
      <h2>揭晓暗号</h2>
      <div class="row answer">
        <span>卧底 · {{ name(result.spyId) }}</span
        ><strong>{{ result.spyWord }}</strong>
      </div>
      <div class="row answer">
        <span>其余玩家</span><strong>{{ result.commonWord }}</strong>
      </div>
    </section>
    <p class="hint">等待房主返回大厅，重新准备后可再开一局。</p>
  </template>
  <template v-else-if="card">
    <section class="panel private">
      <div class="row">
        <img src="/src/cards.svg" alt="" width="70" height="60" />
        <div class="name">
          <template v-if="revealed">
            <small>{{ card.role === 'spy' ? '卧底' : '普通玩家' }}</small>
            <h2>{{ card.word }}</h2>
          </template>
          <template v-else
            ><small>仅自己可见</small>
            <h2>我的身份与词语</h2></template
          >
        </div>
      </div>
      <button class="outline" @click="flip">
        {{ revealed ? '立即遮住 · 6 秒后自动隐藏' : '查看我的暗号' }}
      </button>
    </section>
    <form
      v-if="describe"
      class="panel"
      @submit.prevent="canDescribe(card, text) && send('describe', { text: text.trim() })"
    >
      <div class="row">
        <label for="clue">你的描述</label><small>{{ Array.from(text).length }} / 80</small>
      </div>
      <input
        id="clue"
        v-model="text"
        autocomplete="off"
        autocorrect="off"
        maxlength="160"
        placeholder="公开线索，请勿写出暗号"
      />
      <button :disabled="pending || !canDescribe(card, text)">提交描述</button>
    </form>
    <section v-else-if="voting" class="panel">
      <h2>你认为谁是卧底？</h2>
      <p class="hint">只能投给其他候选人，投出后无法修改。</p>
      <div class="candidates">
        <button
          v-for="id in card.targets"
          :key="id"
          :aria-pressed="target === id"
          :disabled="pending"
          @click="target = id"
        >
          {{ target === id ? '✓ ' : '' }}{{ name(id) }}
        </button>
      </div>
      <button :disabled="pending || !target" @click="send('vote', { targetPlayerId: target })">
        确认投票
      </button>
      <button
        v-if="card.actions.includes('abstain')"
        class="plain"
        :disabled="pending"
        @click="send('abstain', {})"
      >
        弃票
      </button>
    </section>
    <p v-else class="hint">
      {{ s.phase === 'describe' ? '请听取其他玩家的描述。' : '已提交，等待其他人投票。' }}
    </p>
  </template>
  <p v-else-if="connected && !paused && !board.aliveIds.includes(me)" class="hint">
    你已出局，可继续旁观。
  </p>
  <section class="panel">
    <h2>本轮线索</h2>
    <ul>
      <li v-for="p in s.players" :key="p.playerId">
        <span class="avatar">{{ avatars[p.avatarId] }}</span>
        <div class="name">
          {{ p.nickname }} <small v-if="me === p.playerId">我</small>
          <div v-if="p.playerId in board.clues" class="clue">
            {{ board.clues[p.playerId] ?? '超时跳过' }}
          </div>
        </div>
        <span>{{ label(p.playerId, p.connectionStatus === 'connected') }}</span>
      </li>
    </ul>
  </section>
  <section v-if="board.tallies.length" class="panel">
    <h2>投票记录</h2>
    <div v-for="(t, i) in [...board.tallies].reverse()" :key="i" class="tally">
      <strong
        >第 {{ t.round }} 轮{{ t.runoff ? '加投' : '' }} ·
        {{ t.eliminatedId ? name(t.eliminatedId) + ' 出局' : '无人出局' }}</strong
      >
      <div>
        <span v-for="(count, id) in t.counts" :key="id"
          >{{ name(String(id)) }} {{ count }} 票　</span
        >弃票 {{ t.abstained }} 票
      </div>
    </div>
  </section>
</template>

<style scoped>
.game-hero,
.tally,
.answer,
.candidates button {
  overflow-wrap: anywhere;
}
.clock {
  background: #ffffff1f;
  padding: 4px 11px;
  border-radius: 20px;
  color: #ffdf91;
  font-variant-numeric: tabular-nums;
}
.private {
  background: #fff0cb;
}
.private .name small {
  background: none;
  padding: 0;
  font-weight: 500;
}
.private .outline {
  margin-top: 14px;
  border: 1px solid #276253;
  color: #124d42;
  background: none;
  min-height: 44px;
}
.candidates {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 8px;
  margin-bottom: 16px;
}
.candidates button {
  background: #f4f7f3;
  color: #124d42;
  border-radius: 14px;
}
.candidates button[aria-pressed='true'] {
  background: #d8eee0;
  box-shadow: inset 0 0 0 2px #124d42;
}
.clue,
.tally div {
  font-weight: 400;
  color: #506d63;
  font-size: 15px;
  margin-top: 4px;
}
.tally,
.answer {
  padding-top: 14px;
  border-top: 1px solid #ebeee8;
  margin-top: 14px;
}
.answer strong {
  font-size: 22px;
  white-space: nowrap;
}
</style>
