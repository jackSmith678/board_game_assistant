<script setup lang="ts">
import { ref, onMounted, onUnmounted, watch } from 'vue'
import type { Snapshot } from './lobby'
import { packageAction, packageSnapshot } from './packageBridge'
const props = defineProps<{ snapshot: Snapshot; me: string; pending: boolean }>()
const emit = defineEmits<{ play: [type: string, params: Record<string, unknown>] }>()
const frame = ref<HTMLIFrameElement>()
function update() {
  // Vue wraps nested objects in proxies, which cannot cross postMessage.
  const projection = JSON.parse(
    JSON.stringify(packageSnapshot(props.snapshot, props.me, props.pending)),
  )
  frame.value?.contentWindow?.postMessage(projection, '*')
}
function receive(event: MessageEvent) {
  if (
    !frame.value ||
    event.source !== frame.value.contentWindow ||
    event.origin !== 'null' ||
    props.pending
  )
    return
  const action = packageAction(props.snapshot, event.data)
  if (action) emit('play', action.type, action.params)
}
watch(() => [props.snapshot, props.pending], update, { deep: true })
onMounted(() => window.addEventListener('message', receive))
onUnmounted(() => window.removeEventListener('message', receive))
</script>
<template>
  <iframe
    ref="frame"
    title="游戏区"
    sandbox="allow-scripts"
    referrerpolicy="no-referrer"
    src="/game/index.html"
    @load="update"
  />
</template>
<style scoped>
iframe {
  display: block;
  width: 100%;
  height: clamp(340px, 65vh, 600px);
  border: 0;
  border-radius: 20px;
}
</style>
