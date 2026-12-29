<script setup lang="ts">
import { ref } from 'vue'

defineProps<{ highlight: boolean }>()
defineEmits<{ open: [] }>()

const track = ref<HTMLDivElement>()
const x = ref(1)
const y = ref(0.14)
const drag = ref<{ id: number; startX: number; startY: number; x: number; y: number }>()
let moved = false

function start(event: PointerEvent) {
  if (event.button !== 0 || drag.value) return
  const target = event.currentTarget as HTMLElement
  target.setPointerCapture(event.pointerId)
  drag.value = {
    id: event.pointerId,
    startX: event.clientX,
    startY: event.clientY,
    x: x.value,
    y: y.value,
  }
  moved = false
}
function move(event: PointerEvent) {
  const origin = drag.value
  if (!origin || event.pointerId !== origin.id || !track.value) return
  const dx = event.clientX - origin.startX
  const dy = event.clientY - origin.startY
  if (!moved && Math.hypot(dx, dy) < 6) return
  moved = true
  const area = track.value
  x.value = Math.max(0, Math.min(1, origin.x + dx / Math.max(1, area.clientWidth)))
  y.value = Math.max(0, Math.min(1, origin.y + dy / Math.max(1, area.clientHeight)))
}
function end(event: PointerEvent) {
  if (drag.value?.id !== event.pointerId) return
  drag.value = undefined
  x.value = Math.round(x.value)
}
</script>

<template>
  <div ref="track" class="track">
    <button
      aria-label="平台菜单"
      aria-haspopup="dialog"
      :class="{ highlight, dragging: !!drag }"
      :style="{ left: x * 100 + '%', top: y * 100 + '%' }"
      @pointerdown="start"
      @pointermove="move"
      @pointerup="end"
      @pointercancel="end"
      @lostpointercapture="end"
      @click="(!moved || $event.detail === 0) && $emit('open')"
    >
      <svg width="24" height="24" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
        <circle cx="5" cy="12" r="2.25" />
        <circle cx="12" cy="12" r="2.25" />
        <circle cx="19" cy="12" r="2.25" />
      </svg>
    </button>
  </div>
</template>

<style scoped>
.track {
  position: absolute;
  inset: 8px 56px 56px 8px;
  pointer-events: none;
}
button {
  position: absolute;
  display: grid;
  place-items: center;
  width: 48px;
  min-height: 48px;
  height: 48px;
  padding: 0;
  border-radius: 50%;
  border: 1px solid #ffffffb3;
  background: #124d42eb;
  box-shadow: 0 3px 12px #001d1840;
  pointer-events: auto;
  touch-action: none;
  user-select: none;
  -webkit-touch-callout: none;
}
/* Shield the game frame until release, including fast cross-frame drags. */
.dragging::before {
  content: '';
  position: fixed;
  inset: 0;
}
.highlight::after {
  content: '';
  position: absolute;
  top: 0;
  right: 0;
  width: 10px;
  height: 10px;
  border-radius: 50%;
  background: #ffc574;
}
</style>
