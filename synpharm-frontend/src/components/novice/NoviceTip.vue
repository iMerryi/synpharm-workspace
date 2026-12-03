<template>
  <aside v-if="novice.enabled && text" class="novice-tip" aria-label="小白模式提示">
    <span class="novice-tip__badge" aria-hidden="true">小白模式</span>
    <p class="novice-tip__text">{{ text }}</p>
    <button v-if="next" type="button" class="novice-tip__next" @click="goNext">
      下一步：{{ next.label }} →
    </button>
  </aside>
</template>

<script setup lang="ts">
/**
 * 新手模式 · 页面提示条
 *
 * 放在页头下方，一句话交代「这一页是干嘛的」，右侧按当前项目给出下一步。
 * 新手模式关闭时整条不渲染（连占位都不要），页面回到原来的干净版式。
 */
import { computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useNoviceStore } from '@/stores/novice'
import { useFlowStore } from '@/stores/flow'
import { PAGE_NEXT, pageTip } from '@/data/novice'

const novice = useNoviceStore()
const flow = useFlowStore()
const route = useRoute()
const router = useRouter()

const text = computed(() => pageTip(route.name))

const next = computed(() => {
  const name = route.name ? String(route.name) : ''
  const make = PAGE_NEXT[name]
  return make ? make(flow.projectId) : null
})

function goNext() {
  if (next.value) router.push(next.value.to)
}
</script>

<style lang="scss" scoped>
.novice-tip {
  display: flex;
  flex-wrap: wrap;
  gap: $spacing-sm $spacing-md;
  align-items: center;
  padding: 10px $spacing-md;
  border: 1px solid rgba($accent-color, 0.22);
  border-radius: $radius-card;
  background: linear-gradient(90deg, rgba($accent-color, 0.08), rgba($accent-color, 0.02));
}

.novice-tip__badge {
  flex-shrink: 0;
  padding: 2px 8px;
  border-radius: $radius-pill;
  background: rgba($accent-color, 0.14);
  font-size: 10px;
  font-weight: $font-weight-semibold;
  letter-spacing: 0.04em;
  color: $accent-dark;
  white-space: nowrap;
}

.novice-tip__text {
  flex: 1;
  min-width: 220px;
  margin: 0;
  font-size: $font-size-sm;
  line-height: 1.6;
  color: $color-text-soft;
}

.novice-tip__next {
  flex-shrink: 0;
  padding: 5px 10px;
  border: 1px solid rgba($accent-color, 0.35);
  border-radius: $radius-control;
  background: $color-surface;
  font-size: $font-size-xs;
  font-weight: $font-weight-medium;
  color: $accent-dark;
  cursor: pointer;
  transition: background $transition-fast, border-color $transition-fast;

  &:hover {
    border-color: $accent-color;
    background: $color-brand-softer;
  }

  &:focus-visible {
    outline: 2px solid $accent-light;
    outline-offset: 1px;
  }
}
</style>
