<template>
  <!-- 只在小白模式下出现：这是「边看边讲」的一部分，不打扰专业模式 -->
  <span v-if="novice.enabled" class="dh">
    <button
      ref="btn"
      type="button"
      class="dh__q"
      aria-label="为什么这样填"
      :aria-expanded="open"
      @click.prevent.stop="toggle"
      @pointerdown.stop
    >
      ?
    </button>
  </span>

  <Teleport to="body">
    <div
      v-if="open && novice.enabled"
      ref="pop"
      class="dh__pop"
      :style="popStyle"
      role="tooltip"
    >
      {{ text }}
    </div>
  </Teleport>
</template>

<script setup lang="ts">
/**
 * 一键体验 · 字段标注（小白模式专属）
 *
 * 标出「这一刻表单里哪些值是系统替你填的」：一个小问号，出现时双闪两下。
 * 点问号浮出原因与含义；不点就不打扰。专业模式不显示。
 */
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { useNoviceStore } from '@/stores/novice'

defineProps<{
  /** 为什么这样填 / 这个值的含义 */
  text: string
}>()

const novice = useNoviceStore()

const open = ref(false)
const above = ref(false)
const pos = ref({ left: 8, top: 0 })
const btn = ref<HTMLElement | null>(null)
const pop = ref<HTMLElement | null>(null)

const POP_WIDTH = 250

const popStyle = computed(() => ({
  left: `${pos.value.left}px`,
  top: `${pos.value.top}px`,
  width: `${POP_WIDTH}px`
}))

function updatePos() {
  const el = btn.value
  if (!el) return
  const r = el.getBoundingClientRect()
  const left = Math.min(
    Math.max(8, r.left + r.width / 2 - POP_WIDTH / 2),
    window.innerWidth - POP_WIDTH - 8
  )
  // 下方放不下就翻到上方（用实际高度算，不靠 CSS transform，避免和入场动画打架）
  const height = pop.value?.offsetHeight ?? 120
  above.value = r.bottom + 8 + height > window.innerHeight
  pos.value = {
    left,
    top: above.value ? Math.max(8, r.top - 8 - height) : r.bottom + 8
  }
}

function toggle() {
  open.value = !open.value
}

function onDocClick(e: MouseEvent) {
  const target = e.target as Node
  if (btn.value?.contains(target) || pop.value?.contains(target)) return
  open.value = false
}

function onScroll() {
  updatePos()
}

watch(
  () => novice.enabled,
  (on) => {
    if (!on) open.value = false
  }
)

watch(open, async (v) => {
  if (v) {
    await nextTick()
    updatePos()
    document.addEventListener('click', onDocClick, true)
    window.addEventListener('scroll', onScroll, true)
    window.addEventListener('resize', updatePos)
  } else {
    document.removeEventListener('click', onDocClick, true)
    window.removeEventListener('scroll', onScroll, true)
    window.removeEventListener('resize', updatePos)
  }
})

onBeforeUnmount(() => {
  document.removeEventListener('click', onDocClick, true)
  window.removeEventListener('scroll', onScroll, true)
  window.removeEventListener('resize', updatePos)
})
</script>

<style lang="scss" scoped>
.dh {
  display: inline-flex;
  gap: 4px;
  align-items: center;
  margin-left: 4px;
  vertical-align: middle;
}

.dh__q {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 16px;
  height: 16px;
  padding: 0;
  border: 1px solid $color-border;
  border-radius: 50%;
  background: $color-surface;
  font-size: 10px;
  font-weight: $font-weight-semibold;
  line-height: 1;
  color: $color-text-soft;
  cursor: help;

  &:hover {
    border-color: $accent-color;
    color: $accent-dark;
  }
}

.dh__pop {
  position: fixed;
  z-index: 320;
  padding: 10px 12px;
  border: 1px solid $color-border;
  border-radius: $radius-control;
  background: $color-surface;
  box-shadow: $shadow-lg;
  font-size: $font-size-xs;
  line-height: 1.7;
  color: $color-text-soft;
  animation: dh-in 0.16s ease-out both;
}

@keyframes dh-in {
  from {
    opacity: 0;
    transform: translateY(4px);
  }

  to {
    opacity: 1;
    transform: translateY(0);
  }
}

@media (prefers-reduced-motion: reduce) {
  .dh__pop {
    animation: none;
  }
}
</style>
