<script setup lang="ts">
import { computed } from 'vue'

const props = defineProps<{
  cast: string
  kind: 'kernel' | 'lldb' | 'hddb'
  banner: string
  height?: string
}>()

const accents = {
  kernel: '#3b82f6',
  lldb: '#e7c44d',
  hddb: '#00ff41',
}

const accent = computed(() => accents[props.kind])
</script>

<template>
  <div class="clip" :style="{ '--accent': accent }">
    <div class="clip-bar">
      <span class="clip-dot" />
      {{ banner }}
    </div>
    <div class="clip-body" :style="{ height: height ?? '300px' }">
      <span class="clip-pending">gravação pendente &nbsp;·&nbsp; {{ cast }}</span>
    </div>
  </div>
</template>

<style scoped>
.clip {
  border: 1px solid var(--accent);
  border-radius: 2px;
  background: #000;
  box-shadow: 0 0 18px color-mix(in srgb, var(--accent) 18%, transparent);
}

.clip-bar {
  display: flex;
  align-items: center;
  gap: 0.6em;
  padding: 0.4em 0.9em;
  font-size: 0.62rem;
  color: var(--accent);
  background: color-mix(in srgb, var(--accent) 12%, transparent);
  border-bottom: 1px solid var(--accent);
}

.clip-dot {
  width: 0.55em;
  height: 0.55em;
  border-radius: 50%;
  background: var(--accent);
}

.clip-body {
  display: flex;
  align-items: center;
  justify-content: center;
}

.clip-pending {
  font-size: 0.6rem;
  color: var(--accent);
  opacity: 0.4;
}
</style>
