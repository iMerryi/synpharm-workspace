<template>
  <div v-if="term" ref="rootRef" class="term">
    <slot />
    <button
      type="button"
      class="term__mark"
      :aria-label="`解释：${term.term}`"
      :aria-expanded="open"
      @click.stop="toggleOpen"
    >
      ?
    </button>

    <div v-if="open" class="term__pop" role="dialog" :aria-label="`${term.term} 的解释`">
      <p class="term__pop-head">{{ term.term }}</p>
      <p class="term__pop-plain">{{ term.plain }}</p>
      <p v-if="term.why" class="term__pop-why">{{ term.why }}</p>
    </div>
  </div>
</template>

<script setup lang="ts">
/**
 * 术语「？」：新手模式下自动点亮，点开是大白话。
 *
 * 专业模式（新手模式关闭）下整个组件不渲染 —— 页面只剩术语本身，
 * 这正是《新手模式设计方案》二节的「术语」一行。
 *
 * 未登记的术语不显示「？」：宁可少一个入口，也不要弹出一个空框。
 */
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useNoviceStore } from '@/stores/novice'
import { findTerm } from '@/data/novice'

const props = defineProps<{
  /** 术语键（见 data/novice.ts 的 GLOSSARY.key）或术语原文 */
  term: string
}>()

const novice = useNoviceStore()
const rootRef = ref<HTMLElement | null>(null)
const open = ref(false)

const term = computed(() => (novice.enabled ? findTerm(props.term) : undefined))

function toggleOpen() {
  open.value = !open.value
}

/** 点空白处收起：浮层里没有需要保留的输入，点到外面就该关 */
function onDocClick(e: MouseEvent) {
  if (!open.value) return
  if (rootRef.value && !rootRef.value.contains(e.target as Node)) open.value = false
}

function onEsc(e: KeyboardEvent) {
  if (e.key === 'Escape') open.value = false
}

onMounted(() => {
  document.addEventListener('click', onDocClick)
  document.addEventListener('keydown', onEsc)
})

onBeforeUnmount(() => {
  document.removeEventListener('click', onDocClick)
  document.removeEventListener('keydown', onEsc)
})
</script>

<style lang="scss" scoped>
.term {
  position: relative;
  display: inline-flex;
  align-items: center;
  gap: 4px;
}

/* 「？」做成一枚小小的圆形标记，不抢标题的字重 */
.term__mark {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  width: 15px;
  height: 15px;
  padding: 0;
  border: 1px solid rgba($accent-color, 0.45);
  border-radius: 50%;
  background: rgba($accent-color, 0.1);
  font-size: 10px;
  font-weight: $font-weight-semibold;
  line-height: 1;
  color: $accent-dark;
  cursor: pointer;
  transition: background $transition-fast, border-color $transition-fast;

  &:hover {
    border-color: $accent-color;
    background: rgba($accent-color, 0.2);
  }

  &:focus-visible {
    outline: 2px solid $accent-light;
    outline-offset: 1px;
  }
}

.term__pop {
  position: absolute;
  top: calc(100% + 6px);
  left: 0;
  z-index: $z-dropdown;
  width: 264px;
  padding: 10px 12px;
  border: 1px solid $color-border;
  border-radius: $radius-control;
  background: $color-surface;
  box-shadow: $shadow-lg;
  text-align: left;
  font-weight: $font-weight-normal;
  letter-spacing: normal;
}

.term__pop-head {
  margin: 0 0 4px;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.term__pop-plain {
  margin: 0;
  font-size: $font-size-sm;
  line-height: 1.6;
  color: $color-text-soft;
}

.term__pop-why {
  margin: 6px 0 0;
  padding-top: 6px;
  border-top: 1px dashed $color-border-soft;
  font-size: $font-size-xs;
  line-height: 1.6;
  color: $color-text-faint;
}
</style>
