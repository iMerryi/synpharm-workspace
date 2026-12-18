<template>
  <Teleport to="body">
    <!-- 收起态：一条小提示，点开回到面板 -->
    <button
      v-if="novice.guideOpen && collapsed"
      type="button"
      class="gp-pill"
      :style="posStyle"
      title="展开小白指南"
      @click="expand"
    >
      <span class="gp-pill__badge">小白指南</span>
      <span class="gp-pill__text">点开继续看</span>
    </button>

    <!-- 展开态：浮动面板，不铺遮罩，页面照常可见可点 -->
    <section
      v-else-if="novice.guideOpen"
      class="gp"
      :style="posStyle"
      role="dialog"
      aria-label="小白指南"
    >
      <header class="gp__head" title="按住这里可以拖动面板" @pointerdown="beginDrag">
        <span class="gp__grip" aria-hidden="true">⠿</span>
        <div class="gp__head-text">
          <p class="gp__kicker">小白指南</p>
          <p class="gp__title">三分钟弄清楚：这是什么、从哪开始</p>
        </div>
        <button
          type="button"
          class="gp__icon"
          title="收起成小条"
          aria-label="收起成小条"
          @click="collapse"
        >
          —
        </button>
        <button type="button" class="gp__icon" title="关闭" aria-label="关闭" @click="close">
          ×
        </button>
      </header>

      <div class="gp__body">
        <section v-if="!novice.enabled" class="gp__value">
          <p class="gp__value-lead">新药研发，第一步不是做实验，</p>
          <p class="gp__value-text">而是从成千上万个分子里，挑出少数值得试的。</p>
          <p class="gp__value-text">这个平台把「成千上万」缩小到「几十个」，并且告诉你：为什么是这几个。</p>
          <button type="button" class="btn btn--primary" @click="novice.setEnabled(true)">
            开启小白模式，边看边讲
          </button>
        </section>

        <section v-for="sec in GUIDE_SECTIONS" :key="sec.title" class="gp__section">
          <h3 class="gp__section-title">{{ sec.title }}</h3>
          <ul class="gp__list">
            <li v-for="(item, i) in sec.items" :key="i">{{ item }}</li>
          </ul>
        </section>

        <section class="gp__section">
          <h3 class="gp__section-title">一键体验 · {{ DEMO_STEPS.length }} 步</h3>
          <p class="gp__hint">
            点开始后本面板会收起，右下角出现体验面板：系统先把要填的内容准备并填进真实表单，
            再用高亮框指向页面上该点的按钮 —— 由你自己点，每一步都会记下你做了什么。
          </p>

          <ol class="gp__steps">
            <li v-for="s in DEMO_STEPS" :key="s.no" class="gp__step">
              <span class="gp__no">{{ s.no }}</span>
              <div class="gp__step-main">
                <p class="gp__action">{{ s.action }}</p>
                <p class="gp__bubble">{{ s.bubble }}</p>
              </div>
            </li>
          </ol>
        </section>
      </div>

      <footer class="gp__foot">
        <button type="button" class="btn btn--primary" @click="start">
          开始一键体验（我带你点）
        </button>
        <button type="button" class="btn" @click="collapse">先放一边</button>
      </footer>
    </section>
  </Teleport>
</template>

<script setup lang="ts">
/**
 * 小白指南 · 非阻塞浮动面板
 *
 * 从「全屏弹窗」改成「可拖动、可收起的小面板」：
 * 用户读指南时能同时看到后面的页面，不想看了收成一条小提示。
 * 拖拽逻辑与一键体验悬浮窗共用 `useFloatingPanel`。
 */
import { ref, watch } from 'vue'
import { useNoviceStore } from '@/stores/novice'
import { DEMO_STEPS, GUIDE_SECTIONS } from '@/data/novice'
import { useOneClickDemo } from '@/composables/useOneClickDemo'
import { useFloatingPanel } from '@/composables/useFloatingPanel'

const novice = useNoviceStore()
const demo = useOneClickDemo()

const { posStyle, beginDrag, resetPos } = useFloatingPanel()

const collapsed = ref(false)

// 每次重新打开都从面板形态开始，避免上次收起后只剩一条提示
watch(
  () => novice.guideOpen,
  (open) => {
    if (open) {
      collapsed.value = false
      resetPos()
    }
  }
)

function collapse() {
  collapsed.value = true
  resetPos()
}

function expand() {
  collapsed.value = false
  resetPos()
}

function start() {
  novice.closeGuide()
  demo.openAndStart()
}

function close() {
  novice.closeGuide()
}
</script>

<style lang="scss" scoped>
.gp {
  position: fixed;
  top: 84px;
  right: $spacing-lg;
  z-index: 250;
  display: flex;
  flex-direction: column;
  width: min(380px, calc(100vw - 32px));
  max-height: min(560px, calc(100vh - 120px));
  overflow: hidden;
  border: 1px solid $color-border;
  border-left: 3px solid $accent-color;
  border-radius: $border-radius-xl;
  background: $color-surface;
  box-shadow: $shadow-xl;
  animation: gp-rise 0.24s $ease-out both;
}

.gp__head {
  display: flex;
  gap: $spacing-sm;
  align-items: center;
  padding: 10px 12px;
  border-bottom: 1px solid $color-border-soft;
  background: linear-gradient(90deg, rgba($accent-color, 0.08), $color-surface 72%);
  cursor: grab;
  touch-action: none;

  &:active {
    cursor: grabbing;
  }
}

.gp__grip {
  flex-shrink: 0;
  font-size: 12px;
  letter-spacing: -2px;
  color: $color-text-faint;
}

.gp__head-text {
  flex: 1;
  min-width: 0;
}

.gp__kicker {
  margin: 0;
  font-size: 10px;
  letter-spacing: 0.08em;
  color: $accent-dark;
}

.gp__title {
  margin: 2px 0 0;
  overflow: hidden;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.gp__icon {
  flex-shrink: 0;
  width: 22px;
  height: 22px;
  padding: 0;
  border: 1px solid $color-border;
  border-radius: 6px;
  background: $color-surface;
  font-size: 12px;
  line-height: 1;
  color: $color-text-faint;
  cursor: pointer;

  &:hover {
    border-color: $accent-color;
    color: $accent-dark;
  }
}

.gp__body {
  flex: 1;
  min-height: 0;
  padding: $spacing-md;
  overflow-y: auto;
}

/* 未开启时先看到价值，再决定开不开 */
.gp__value {
  padding: $spacing-sm $spacing-md;
  border: 1px solid $color-border-soft;
  border-radius: $radius-control;
  background: $bg-secondary;
}

.gp__value-lead {
  margin: 0;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gp__value-text {
  margin: 6px 0 0;
  font-size: $font-size-sm;
  line-height: 1.7;
  color: $color-text-soft;
}

.gp__value .btn {
  margin-top: $spacing-sm;
}

.gp__section + .gp__section {
  margin-top: $spacing-md;
}

.gp__section-title {
  margin: 0 0 6px;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gp__list {
  margin: 0;
  padding-left: 18px;
  font-size: $font-size-xs;
  line-height: 1.8;
  color: $color-text-soft;
}

.gp__hint {
  margin: 0 0 $spacing-sm;
  font-size: $font-size-xs;
  line-height: 1.7;
  color: $color-text-faint;
}

.gp__steps {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}

.gp__step {
  display: flex;
  gap: 10px;
  align-items: center;
  padding: 7px 9px;
  border: 1px solid $color-border-soft;
  border-radius: $radius-control;
  background: $color-surface;
}

.gp__no {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  width: 20px;
  height: 20px;
  border: 1px solid $color-border;
  border-radius: 50%;
  font-size: 10px;
  font-weight: $font-weight-semibold;
  color: $color-text-soft;
}

.gp__step-main {
  flex: 1;
  min-width: 0;
}

.gp__action {
  margin: 0;
  font-size: $font-size-sm;
  font-weight: $font-weight-medium;
  color: $color-text;
}

.gp__bubble {
  margin: 2px 0 0;
  font-size: $font-size-xs;
  line-height: 1.5;
  color: $color-text-faint;
}

.gp__foot {
  display: flex;
  flex-wrap: wrap;
  gap: $spacing-sm;
  align-items: center;
  padding: 10px $spacing-md;
  border-top: 1px solid $color-border-soft;
}

/* 收起后的小条 */
.gp-pill {
  position: fixed;
  top: 84px;
  right: $spacing-lg;
  z-index: 250;
  display: inline-flex;
  gap: 8px;
  align-items: center;
  padding: 8px 12px;
  border: 1px solid rgba($accent-color, 0.3);
  border-radius: $radius-pill;
  background: $color-surface;
  box-shadow: $shadow-lg;
  cursor: pointer;
  animation: gp-rise 0.24s $ease-out both;

  &:hover {
    border-color: $accent-color;
    background: $color-brand-softer;
  }
}

.gp-pill__badge {
  padding: 1px 7px;
  border-radius: $radius-pill;
  background: rgba($accent-color, 0.14);
  font-size: 10px;
  font-weight: $font-weight-semibold;
  letter-spacing: 0.04em;
  color: $accent-dark;
  white-space: nowrap;
}

.gp-pill__text {
  font-size: $font-size-xs;
  color: $color-text-soft;
}

@keyframes gp-rise {
  from {
    opacity: 0;
    transform: translateY(8px) scale(0.98);
  }

  to {
    opacity: 1;
    transform: none;
  }
}

@media (prefers-reduced-motion: reduce) {
  .gp,
  .gp-pill {
    animation: none;
  }
}
</style>
