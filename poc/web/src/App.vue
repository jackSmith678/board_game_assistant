<script setup lang="ts">
import { onMounted, onUnmounted, ref } from 'vue'
import { replyMatches } from './probe'

const host = location.host
const nested = location.pathname !== '/'
const status = ref<'连接中' | '已连接' | '连接中断'>('连接中')
const sent = ref(0)
const waiting = ref(false)
const history = ref<string[]>([])
const hint = ref('')
let socket: WebSocket | undefined
let started = 0
let timer = 0

function disconnect(reason: string) {
  window.clearTimeout(timer)
  const previous = socket
  socket = undefined
  previous?.close()
  waiting.value = false
  status.value = '连接中断'
  hint.value = reason
}

function connect() {
  disconnect('')
  status.value = '连接中'
  const current = new WebSocket('ws://' + host + '/ws')
  socket = current
  timer = window.setTimeout(() => disconnect('连接超时，请确认房主仍在前台。'), 6000)
  current.onopen = () => {
    if (current !== socket) return
    window.clearTimeout(timer)
    status.value = '已连接'
  }
  current.onclose = () => {
    if (current === socket) disconnect('请检查房主服务和地址。切换网络后，请重新扫码。')
  }
  current.onmessage = event => {
    if (current !== socket || !waiting.value || !replyMatches(event.data, sent.value)) return
    window.clearTimeout(timer)
    waiting.value = false
    const elapsed = Math.round(performance.now() - started)
    const time = new Date().toTimeString().slice(0, 8)
    history.value = [`#${sent.value}  ·  ${time}  ·  ${elapsed} ms`, ...history.value].slice(0, 6)
  }
}

function send() {
  if (socket?.readyState !== WebSocket.OPEN || waiting.value) return
  waiting.value = true
  sent.value = sent.value % 999999 + 1
  started = performance.now()
  socket.send(JSON.stringify({ type: 'probe', seq: sent.value }))
  timer = window.setTimeout(() => disconnect('未收到对应编号的回送，请重新连接。'), 5000)
}

onMounted(() => {
  connect()
  window.addEventListener('pageshow', restore)
})
function restore(event: PageTransitionEvent) {
  if (event.persisted) connect()
}
onUnmounted(() => {
  window.removeEventListener('pageshow', restore)
  disconnect('')
})
</script>

<template>
  <header><img src="/dice.svg" width="38" height="38" alt="">同桌 <span>玩家端</span></header>
  <article>
    <div class="status" :class="{ online: status === '已连接' }" role="status">
      {{ status }} · WebSocket
    </div>
    <h1>连接测试</h1>
    <p>房主地址 <strong>{{ host }}</strong></p>
    <p>{{ hint || '发送一条编号消息，核对房主手机上的回送记录。' }}</p>
    <button v-if="status === '连接中断'" @click="connect">重新连接</button>
    <button v-else :disabled="status !== '已连接' || waiting" @click="send">
      {{ waiting ? '等待回送…' : '发送测试消息' }}
    </button>
    <section aria-live="polite">
      <h2>回送记录</h2>
      <p v-if="!history.length">收到回复后，这里会显示编号、时间和往返耗时。</p>
      <ol v-else><li v-for="item in history" :key="item">{{ item }}</li></ol>
    </section>
  </article>
  <footer>
    <p>{{ nested ? '嵌套页面已载入' : '测试首页已载入' }} · 资源由房主提供</p>
    <a :href="nested ? '/' : '/check/nested'">{{ nested ? '返回首页' : '打开嵌套页面' }}</a>
  </footer>
</template>
