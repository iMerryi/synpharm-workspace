<template>
  <Teleport to="body">
    <div v-if="visible" class="first" role="dialog" aria-modal="true" :aria-label="intro.title">
      <div class="first__card">
        <p class="first__kicker">SynPharm · 第一次见面</p>
        <h2 class="first__title">{{ intro.title }}</h2>
        <p class="first__desc">{{ intro.desc }}</p>

        <div class="first__actions">
          <button type="button" class="first__btn first__btn--primary" @click="choose(true)">
            {{ intro.novice }}
          </button>
          <button type="button" class="first__btn" @click="choose(false)">
            {{ intro.pro }}
          </button>
        </div>

        <p class="first__foot">选择会记住，之后可在侧栏或「个人中心」随时切换。</p>
      </div>
    </div>
  </Teleport>
</template>

<script setup lang="ts">
/**
 * 首次进入的二选一。
 *
 * 只在「已登录 + 需要登录的页面 + 还没选过」时出现：
 * 落地页与登录页不弹，避免还没看到产品就先做选择。
 */
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useNoviceStore } from '@/stores/novice'
import { NOVELTY_INTRO as intro } from '@/data/novice'

const auth = useAuthStore()
const novice = useNoviceStore()
const route = useRoute()

const visible = computed(
  () => auth.isLoggedIn && route.meta.requiresAuth === true && !novice.decided
)

function choose(enabled: boolean) {
  novice.choose(enabled)
}
</script>

<style lang="scss" scoped>
.first {
  position: fixed;
  inset: 0;
  z-index: $z-modal;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: $spacing-lg;
  background: rgba(15, 43, 44, 0.42);
  backdrop-filter: blur(2px);
}

.first__card {
  width: min(480px, 100%);
  padding: $spacing-xl;
  border: 1px solid $color-border;
  border-radius: $border-radius-xl;
  background: $color-surface;
  box-shadow: $shadow-xl;
}

.first__kicker {
  margin: 0 0 8px;
  font-size: $font-size-xs;
  letter-spacing: 0.08em;
  color: $accent-dark;
}

.first__title {
  margin: 0 0 $spacing-sm;
  font-size: $font-size-xl;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.first__desc {
  margin: 0 0 $spacing-lg;
  font-size: $font-size-sm;
  line-height: 1.9;
  color: $color-text-soft;
  /* 开场价值卡用空行分段：保留换行，别被折叠成一行 */
  white-space: pre-line;
}

.first__actions {
  display: flex;
  gap: $spacing-sm;
  flex-wrap: wrap;
}

.first__btn {
  flex: 1;
  min-width: 150px;
  padding: 9px 14px;
  border: 1px solid $color-border;
  border-radius: $radius-control;
  background: $color-surface;
  font-size: $font-size-sm;
  color: $color-text-soft;
  cursor: pointer;
  transition: border-color $transition-fast, background $transition-fast;

  &:hover {
    border-color: $accent-color;
    color: $accent-dark;
  }

  &--primary {
    border-color: $accent-color;
    background: $accent-color;
    color: #fff;

    &:hover {
      background: $accent-dark;
      color: #fff;
    }
  }

  &:focus-visible {
    outline: 2px solid $accent-light;
    outline-offset: 2px;
  }
}

.first__foot {
  margin: $spacing-md 0 0;
  font-size: $font-size-xs;
  color: $color-text-faint;
}
</style>
