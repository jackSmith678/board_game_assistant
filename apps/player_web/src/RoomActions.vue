<script setup lang="ts">
import { ref } from 'vue'

defineProps<{ busy: boolean; canClear: boolean; inPlay?: boolean }>()
defineEmits<{ leave: []; clear: [] }>()
const confirming = ref(false)
</script>

<template>
  <button v-if="!confirming" class="plain" :disabled="busy" @click="confirming = true">
    离开房间
  </button>
  <div v-else class="panel">
    <p>
      {{ inPlay ? '离开后将永久出局，无法再恢复本局席位。' : '离开后将释放席位，原会话失效。' }}
    </p>
    <div class="row">
      <button class="plain" @click="confirming = false">取消</button>
      <button class="danger" :disabled="busy" @click="$emit('leave')">确认离开</button>
    </div>
  </div>
  <button v-if="canClear" class="plain" :disabled="busy" @click="$emit('clear')">
    清除本机记录
  </button>
</template>
