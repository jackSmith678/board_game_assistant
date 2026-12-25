<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import type { Snapshot } from './lobby'
import { canAnswer, ranking } from './quiz'
import type { QuizBoard, QuizCard, QuizResult } from './quiz'
import { countdown } from './countdown'
const props = defineProps<{
  snapshot: Snapshot
  me: string
  connected: boolean
  pending: boolean
}>()
const emit = defineEmits<{ play: [type: string, params: Record<string, unknown>] }>()
const s = computed(() => props.snapshot)
const board = computed(() => s.value.publicState as QuizBoard)
const result = computed(() => s.value.result as QuizResult | null)
const paused = computed(() => s.value.status === 'paused')
const selected = computed(() =>
  props.connected && !paused.value ? (s.value.privateState as QuizCard | null)?.selected : null,
)
const allowed = computed(() => canAnswer(s.value, props.connected, props.pending))
const scores = computed(() => ranking(board.value.scores))
const now = ref(Date.now())
let timer: number
onMounted(() => (timer = window.setInterval(() => (now.value = Date.now()), 500)))
onUnmounted(() => window.clearInterval(timer))
const title = computed(() => {
  if (paused.value) return '已暂停'
  if (result.value?.winner === 'aborted') return '本局已中止'
  if (result.value) {
    const winners = result.value.winnerIds ?? []
    if (winners.length > 1) return `${winners.length} 人并列第一`
    return winners.includes(props.me) ? '你获得了第一名' : `最高得分 ${result.value.best} 分`
  }
  return s.value.phase === 'reveal'
    ? '答案揭晓'
    : `${board.value.submitted} / ${scores.value.length} 人已提交`
})
</script>

<template>
  <section class="hero">
    <div class="row">
      <small>五题小赛 · 第 {{ board.number }} / {{ board.total }} 题</small>
      <strong v-if="connected && !result">{{ countdown(s, now) }} 秒</strong>
    </div>
    <h1 aria-live="polite">{{ title }}</h1>
    <p v-if="!connected">等待恢复连接，当前显示上次同步的进度。</p>
    <p v-else-if="paused">房主继续后按剩余时间计时。</p>
    <p v-else-if="result">等待房主返回大厅，重新准备后可再开一局。</p>
    <p v-else-if="s.phase === 'reveal'">下一题即将开始。</p>
    <p v-else>{{ selected != null ? '已提交，等待揭晓。' : '点选即提交，每题只能选一次。' }}</p>
  </section>
  <section v-if="!paused && result?.winner !== 'aborted'" class="panel quiz">
    <h2>{{ board.prompt }}</h2>
    <button
      v-for="(option, index) in board.choices"
      :key="index"
      :disabled="!allowed"
      :class="{ chosen: selected === index, right: board.correctIndex === index }"
      @click="allowed && emit('play', 'answer', { index })"
    >
      <b>{{ 'ABCD'[index] }}</b
      ><span>{{ option }}</span>
      <small v-if="selected === index">已选</small>
    </button>
    <p v-if="board.correctIndex != null">
      正确答案　{{ 'ABCD'[board.correctIndex] }} · {{ board.choices[board.correctIndex] }}
    </p>
  </section>
  <section class="panel">
    <h2>积分榜</h2>
    <ul>
      <li v-for="[id, score] in scores" :key="id">
        <div class="name">
          {{ s.players.find((p) => p.playerId === id)?.nickname }}
          <small v-if="me === id">我</small>
        </div>
        <strong>{{ score }} 分</strong>
      </li>
    </ul>
  </section>
</template>
<style scoped>
.quiz {
  overflow-wrap: anywhere;
}
.quiz button {
  display: flex;
  align-items: center;
  gap: 12px;
  text-align: left;
  border: 1px solid #e3eade;
  border-radius: 16px;
  color: #124d42;
  background: #fafbf8;
  margin: 10px 0 0;
  padding: 12px 14px;
  opacity: 1;
  white-space: normal;
}
.quiz button span {
  flex: 1;
  min-width: 0;
  overflow-wrap: anywhere;
}
.quiz b {
  font-size: 15px;
  color: #57746c;
}
.quiz .chosen {
  background: #fff0cb;
  border-color: #d29a31;
}
.quiz .right {
  background: #dbf3e5;
  border-color: #248367;
}
.quiz p {
  margin-top: 14px;
  font-weight: bold;
}
</style>
