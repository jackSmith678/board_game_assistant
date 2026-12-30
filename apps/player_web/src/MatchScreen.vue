<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import type { Snapshot, Identity } from './lobby'
import PackageBoard from './PackageBoard.vue'
import PlatformButton from './PlatformButton.vue'
import RoomActions from './RoomActions.vue'

const props = defineProps<{
  snapshot: Snapshot
  seat: Identity
  connected: boolean
  pending: boolean
  busy: boolean
  note: string
  recoveryHint: string
}>()
const emit = defineEmits<{
  play: [type: string, params: Record<string, unknown>]
  resume: []
  leave: []
  clear: []
}>()
const menu = ref<HTMLDialogElement>()
const opened = ref(false)
const online = computed(
  () => props.snapshot.players.filter((p) => p.connectionStatus === 'connected').length,
)
const status = computed(() => {
  if (!props.connected) return '正在重连'
  if (props.snapshot.status === 'finished') return '已结束'
  return props.snapshot.status === 'paused' ? '已暂停' : '游戏中'
})

function openMenu() {
  menu.value?.showModal()
  opened.value = true
}

// The viewport always belongs to the game. Browser fullscreen requires a user gesture.
const canFullscreen = document.fullscreenEnabled
const fullscreen = ref(!!document.fullscreenElement)
const fullscreenError = ref(false)
let entered = false
function syncFullscreen() {
  fullscreen.value = !!document.fullscreenElement
  if (!fullscreen.value) entered = false
}
async function toggleFullscreen() {
  fullscreenError.value = false
  try {
    if (document.fullscreenElement) await document.exitFullscreen()
    else {
      await document.documentElement.requestFullscreen()
      entered = true
    }
    menu.value?.close()
  } catch {
    fullscreenError.value = true
  }
}
onMounted(() => document.addEventListener('fullscreenchange', syncFullscreen))
onUnmounted(() => {
  document.removeEventListener('fullscreenchange', syncFullscreen)
  if (entered && document.fullscreenElement) document.exitFullscreen().catch(() => {})
})
</script>

<template>
  <div class="match">
    <PackageBoard
      v-if="connected"
      :snapshot="snapshot"
      :me="seat.playerId"
      :pending="pending"
      @play="(type, params) => emit('play', type, params)"
    />
    <div v-else class="recovery" role="status">
      <h2>正在恢复游戏连接…</h2>
      <p>{{ note || '联网后会自动恢复原席位。' }}</p>
      <p class="hint">{{ recoveryHint }}</p>
      <button v-if="note" :disabled="busy" @click="emit('resume')">立即重试</button>
    </div>
    <div v-if="connected && note" role="status" class="notice toast">{{ note }}</div>
    <PlatformButton :highlight="snapshot.status !== 'playing' || !!note" @open="openMenu" />
    <dialog ref="menu" aria-label="平台菜单" @click.self="menu?.close()" @close="opened = false">
      <div class="contents">
        <div class="row">
          <h2>房间 {{ seat.roomCode }}</h2>
          <button class="plain close" aria-label="关闭菜单" autofocus @click="menu?.close()">
            ×
          </button>
        </div>
        <p class="status">{{ snapshot.gameName }} · {{ status }}</p>
        <p v-if="note" class="notice">{{ note }}</p>
        <button v-if="!connected && note" :disabled="busy" @click="emit('resume')">立即重试</button>
        <button v-if="canFullscreen" @click="toggleFullscreen">
          {{ fullscreen ? '退出浏览器全屏' : '浏览器全屏' }}
        </button>
        <p v-if="fullscreenError" role="status">浏览器未允许全屏，可关闭菜单继续游戏。</p>
        <details>
          <summary>本桌玩家 · {{ online }}/{{ snapshot.players.length }} 在线</summary>
          <ul>
            <li v-for="p in snapshot.players" :key="p.playerId">
              <div class="name">
                {{ p.nickname }}<small v-if="p.playerId === seat.playerId"> 我</small>
              </div>
              <span>{{ p.connectionStatus === 'connected' ? '在线' : '离线' }}</span>
            </li>
          </ul>
        </details>
        <details v-if="snapshot.gameRules">
          <summary>查看玩法</summary>
          <p>{{ snapshot.gameRules }}</p>
        </details>
        <p class="hint">{{ recoveryHint }}</p>
        <RoomActions
          v-if="opened"
          :busy="busy"
          :can-clear="!connected && !!note"
          :in-play="snapshot.status !== 'finished'"
          @leave="emit('leave')"
          @clear="emit('clear')"
        />
      </div>
    </dialog>
  </div>
</template>

<style scoped>
.match {
  position: fixed;
  inset: env(safe-area-inset-top, 0) env(safe-area-inset-right, 0) env(safe-area-inset-bottom, 0)
    env(safe-area-inset-left, 0);
}
.recovery {
  height: 100%;
  max-width: 380px;
  padding: 24px;
  margin: auto;
  display: flex;
  flex-direction: column;
  justify-content: center;
  text-align: center;
}
.toast {
  position: absolute;
  top: 8px;
  left: 50%;
  transform: translateX(-50%);
  width: max-content;
  max-width: 90%;
  pointer-events: none;
}
dialog {
  position: fixed;
  inset: 0 0 0 auto;
  width: min(360px, 92vw);
  height: 100%;
  max-height: none;
  max-width: none;
  margin: 0;
  padding: 0;
  border: none;
  border-radius: 24px 0 0 24px;
  background: #f7f6ef;
  color: inherit;
  overflow-wrap: anywhere;
  overscroll-behavior: contain;
}
dialog::backdrop {
  background: #001f1a70;
}
.contents {
  min-height: 100%;
  padding: max(20px, env(safe-area-inset-top)) max(20px, env(safe-area-inset-right))
    max(24px, env(safe-area-inset-bottom)) 20px;
}
h2 {
  font-size: 22px;
}
.close {
  width: 44px;
  min-height: 44px;
  padding: 0;
  margin: 0;
  font-size: 28px;
}
.status {
  margin: 0 0 20px;
}
details {
  border-bottom: 1px solid #d7dfd8;
}
summary {
  padding: 16px 0;
  cursor: pointer;
  font-weight: 600;
}
</style>
