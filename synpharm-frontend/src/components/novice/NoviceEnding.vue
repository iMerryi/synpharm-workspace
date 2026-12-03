<template>
  <aside v-if="novice.enabled && novice.endingOpen" class="nd" role="complementary" aria-label="本次体验小结">
    <button type="button" class="nd__close" aria-label="关闭" @click="novice.closeEnding()">×</button>
    <p class="nd__kicker">本次体验小结</p>
    <h3 class="nd__title">{{ ENDING_TEXT.title }}</h3>
    <p class="nd__path">{{ ENDING_TEXT.path }}</p>
    <ul class="nd__list">
      <li v-for="(item, i) in ENDING_TEXT.items" :key="i">{{ item }}</li>
    </ul>
    <p class="nd__note">{{ ENDING_TEXT.note }}</p>
  </aside>
</template>

<script setup lang="ts">
/**
 * 结尾价值卡（浮层，非弹窗）。
 *
 * 一键体验跑完后出现一次，把「刚才点了四步」翻译成「这件事在现实中意味着什么」。
 * 可随时关闭；关掉后按当前路由不再重复打扰（重新跑一次会再出现）。
 */
import { useNoviceStore } from '@/stores/novice'
import { ENDING_TEXT } from '@/data/novice'

const novice = useNoviceStore()
</script>

<style lang="scss" scoped>
.nd {
  position: fixed;
  right: $spacing-lg;
  bottom: $spacing-lg;
  z-index: $z-toast;
  width: min(380px, calc(100vw - #{$spacing-lg} * 2));
  padding: $spacing-md $spacing-md $spacing-sm;
  border: 1px solid $color-border;
  border-left: 3px solid $accent-color;
  border-radius: $border-radius-xl;
  background: $color-surface;
  box-shadow: $shadow-xl;
}

.nd__close {
  position: absolute;
  top: 8px;
  right: 10px;
  width: 22px;
  height: 22px;
  padding: 0;
  border: 0;
  border-radius: 6px;
  background: transparent;
  font-size: 15px;
  line-height: 1;
  color: $color-text-faint;
  cursor: pointer;

  &:hover {
    background: $bg-secondary;
    color: $color-text;
  }
}

.nd__kicker {
  margin: 0 0 6px;
  font-size: 10px;
  letter-spacing: 0.1em;
  color: $accent-dark;
}

.nd__title {
  margin: 0;
  padding-right: 20px;
  font-size: $font-size-base;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.nd__path {
  margin: 6px 0 $spacing-sm;
  font-size: $font-size-xs;
  letter-spacing: 0.08em;
  color: $accent-dark;
}

.nd__list {
  margin: 0;
  padding-left: 18px;
  font-size: $font-size-xs;
  line-height: 1.9;
  color: $color-text-soft;
}

.nd__note {
  margin: $spacing-sm 0 0;
  padding-top: $spacing-sm;
  border-top: 1px dashed $color-border-soft;
  font-size: $font-size-xs;
  font-weight: $font-weight-medium;
  line-height: 1.8;
  color: $color-text;
}
</style>
