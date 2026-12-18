<template>
  <Teleport to="body">
    <!-- 指向页面上的真实按钮：只画框和提示，不吃点击 -->
    <div
      v-if="rect"
      class="dp-ring"
      :class="{ 'dp-ring--off': off }"
      :style="ringStyle"
      aria-hidden="true"
    />
    <div v-if="rect" class="dp-tip" :class="{ 'dp-tip--off': off }" :style="tipStyle" role="status">
      <span class="dp-tip__dot" aria-hidden="true" />
      {{ off ? '按钮暂不可点，先按页面提示处理' : label }}
    </div>
  </Teleport>
</template>

<script setup lang="ts">
/**
 * 一键体验 · 按钮高亮
 *
 * 找到带 `data-demo="<target>"` 的真实按钮，给它套一圈虚线高亮 + 一句「点这里」，
 * 并把它滚到视野中间。纯展示层，不拦截点击（pointer-events: none）。
 */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'

const props = defineProps<{
  /** 对应按钮上的 data-demo 值 */
  target: string
  label: string
}>()

interface Rect {
  x: number
  y: number
  w: number
  h: number
}

const rect = ref<Rect | null>(null)
/** 目标按钮是否处于不可点状态（会实时变化） */
const off = ref(false)
let lastEl: HTMLElement | null = null
let pendingScroll = true
let timer: number | undefined

function findTarget(): HTMLElement | null {
  const els = Array.from(
    document.querySelectorAll<HTMLElement>(`[data-demo="${props.target}"]`)
  )
  return els.find((el) => el.getClientRects().length > 0) ?? null
}

function sync() {
  const el = findTarget()
  if (!el) {
    rect.value = null
    off.value = false
    lastEl = null
    return
  }

  off.value =
    el.matches(':disabled') ||
    el.getAttribute('aria-disabled') === 'true' ||
    getComputedStyle(el).pointerEvents === 'none'

  if (el !== lastEl) {
    lastEl = el
    if (pendingScroll) {
      pendingScroll = false
      el.scrollIntoView({ behavior: 'smooth', block: 'center' })
    }
  }

  const r = el.getBoundingClientRect()
  rect.value = { x: r.left, y: r.top, w: r.width, h: r.height }
}

watch(
  () => props.target,
  () => {
    pendingScroll = true
    lastEl = null
    sync()
  }
)

onMounted(() => {
  sync()
  timer = window.setInterval(sync, 220)
})

onBeforeUnmount(() => {
  if (timer) window.clearInterval(timer)
})

const ringStyle = computed(() => {
  const r = rect.value
  if (!r) return {}
  return {
    left: `${r.x - 5}px`,
    top: `${r.y - 5}px`,
    width: `${r.w + 10}px`,
    height: `${r.h + 10}px`
  }
})

const tipStyle = computed(() => {
  const r = rect.value
  if (!r) return {}
  const above = r.y > 64
  const left = Math.min(Math.max(r.x + r.w / 2, 90), window.innerWidth - 90)
  return {
    left: `${left}px`,
    top: above ? `${r.y - 10}px` : `${r.y + r.h + 10}px`,
    transform: above ? 'translate(-50%, -100%)' : 'translate(-50%, 0)'
  }
})
</script>

<style lang="scss" scoped>
.dp-ring {
  position: fixed;
  z-index: 240;
  border: 2px dashed $accent-color;
  border-radius: 10px;
  background: rgba($accent-color, 0.08);
  box-shadow: 0 0 0 4px rgba($accent-color, 0.12);
  pointer-events: none;
  animation: dp-breathe 1.6s $ease-in-out infinite;
}

.dp-ring--off {
  border-color: $warning-color;
  background: rgba($warning-color, 0.06);
  box-shadow: none;
  animation: none;
}

.dp-tip.dp-tip--off {
  background: $warning-color;
}

.dp-tip {
  position: fixed;
  z-index: 241;
  display: inline-flex;
  gap: 6px;
  align-items: center;
  max-width: 280px;
  padding: 6px 10px;
  border-radius: $radius-pill;
  background: $accent-dark;
  box-shadow: $shadow-lg;
  font-size: $font-size-xs;
  font-weight: $font-weight-medium;
  line-height: 1.4;
  color: #fff;
  white-space: nowrap;
  pointer-events: none;
}

.dp-tip__dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
  background: #fff;
  animation: dp-blink 1.2s ease-in-out infinite;
}

@keyframes dp-breathe {
  0%,
  100% {
    box-shadow: 0 0 0 4px rgba($accent-color, 0.12);
  }

  50% {
    box-shadow: 0 0 0 8px rgba($accent-color, 0.04);
  }
}

@keyframes dp-blink {
  0%,
  100% {
    opacity: 1;
  }

  50% {
    opacity: 0.25;
  }
}

@media (prefers-reduced-motion: reduce) {
  .dp-ring,
  .dp-tip__dot {
    animation: none;
  }
}
</style>
