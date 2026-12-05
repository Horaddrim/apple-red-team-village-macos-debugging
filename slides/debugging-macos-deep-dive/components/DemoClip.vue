<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useIsSlideActive, useNav } from '@slidev/client'
import * as AsciinemaPlayer from 'asciinema-player'
import 'asciinema-player/dist/bundle/asciinema-player.css'

const props = defineProps<{
  cast: string
  kind: 'kernel' | 'lldb' | 'hddb' | 'dyld'
  banner: string
  height?: string
}>()

const accents = {
  kernel: '#3b82f6',
  lldb: '#e7c44d',
  hddb: '#00ff41',
  dyld: '#9ca3af',
}

const accent = computed(() => accents[props.kind])
const host = ref<HTMLElement | null>(null)
const recorded = ref(false)
const active = useIsSlideActive()
const { isPrintMode } = useNav()
const box = computed(() => props.height ?? '330px')
let player: any = null

function lastTime(text: string): number {
  const lines = text.trim().split('\n')
  for (let i = lines.length - 1; i > 0; i--) {
    try {
      const ev = JSON.parse(lines[i])
      if (Array.isArray(ev) && ev[1] === 'o') return ev[0]
    } catch {}
  }
  return 0
}

onMounted(async () => {
  const url = `${import.meta.env.BASE_URL}casts/${props.cast}`
  let text = ''
  try {
    const res = await fetch(url)
    if (res.ok) text = await res.text()
  } catch {}
  if (!text.startsWith('{') || !host.value) return
  recorded.value = true
  player = AsciinemaPlayer.create({ data: text }, host.value, {
    theme: 'debugmac',
    fit: 'both',
    controls: 'auto',
    preload: true,
    idleTimeLimit: 3,
    poster: `npt:${(lastTime(text) + 0.05).toFixed(2)}`,
    terminalFontFamily: 'inherit',
  })
  if (active.value && !isPrintMode.value) player.play()
})

watch(active, (on) => {
  if (!player || isPrintMode.value) return
  if (on) {
    player.seek(0).then(() => player.play())
  } else {
    player.pause()
  }
})

onBeforeUnmount(() => player?.dispose())
</script>

<template>
  <div class="clip" :style="{ '--accent': accent }">
    <div class="clip-bar">
      <span class="clip-dot" />
      {{ banner }}
    </div>
    <div v-show="recorded" ref="host" class="clip-player" :class="{ still: isPrintMode }" :style="{ height: box }" />
    <div v-if="!recorded" class="clip-body" :style="{ height: box }">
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

.clip-player {
  display: flex;
  justify-content: center;
  overflow: hidden;
}

.clip-player.still :deep(.ap-overlay-start) {
  display: none;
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

<style>
.asciinema-player-theme-debugmac {
  --term-color-foreground: #d4d4d4;
  --term-color-background: #000000;
  --term-color-0: #000000;
  --term-color-1: #ef4444;
  --term-color-2: #00ff41;
  --term-color-3: #e7c44d;
  --term-color-4: #3b82f6;
  --term-color-5: #c084fc;
  --term-color-6: #22d3ee;
  --term-color-7: #d4d4d4;
  --term-color-8: #6b7280;
  --term-color-9: #ef4444;
  --term-color-10: #00ff41;
  --term-color-11: #e7c44d;
  --term-color-12: #3b82f6;
  --term-color-13: #c084fc;
  --term-color-14: #22d3ee;
  --term-color-15: #ffffff;
}
</style>
