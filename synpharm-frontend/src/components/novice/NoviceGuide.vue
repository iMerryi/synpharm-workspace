<template>
  <Teleport to="body">
    <div v-if="novice.guideOpen" class="gd" role="dialog" aria-modal="true" aria-label="小白指南" @click.self="onBackdrop">
      <div class="gd__card">
        <header class="gd__head">
          <div>
            <p class="gd__kicker">小白指南</p>
            <h2 class="gd__title">三分钟弄清楚：这是什么、从哪开始</h2>
          </div>
          <button
            type="button"
            class="gd__close"
            aria-label="关闭"
            :disabled="demo.running.value"
            :title="demo.running.value ? '体验进行中，完成后可关闭' : '关闭'"
            @click="close"
          >
            ×
          </button>
        </header>

        <div class="gd__body">
          <section v-if="!novice.enabled" class="gd__value">
            <p class="gd__value-lead">新药研发，第一步不是做实验，</p>
            <p class="gd__value-text">而是从成千上万个分子里，挑出少数值得试的。</p>
            <p class="gd__value-text">这个平台把「成千上万」缩小到「几十个」，并且告诉你：为什么是这几个。</p>
            <button type="button" class="btn btn--primary" @click="novice.setEnabled(true)">
              开启小白模式，边看边讲
            </button>
          </section>

          <section v-for="sec in GUIDE_SECTIONS" :key="sec.title" class="gd__section">
            <h3 class="gd__section-title">{{ sec.title }}</h3>
            <ul class="gd__list">
              <li v-for="(item, i) in sec.items" :key="i">{{ item }}</li>
            </ul>
          </section>

          <section class="gd__section">
            <h3 class="gd__section-title">一键体验 · 4 步</h3>
            <p class="gd__hint">
              点下面的按钮，系统会用一个真实靶点跑一条完整流程（会创建一条演示数据，随时可删）。
              每一步做完会停一下，讲完再做下一步。
            </p>

            <ol class="gd__steps">
              <li
                v-for="s in DEMO_STEPS"
                :key="s.no"
                class="gd__step"
                :class="`gd__step--${stepStatus(s.no)}`"
              >
                <span class="gd__no">{{ s.no }}</span>
                <div class="gd__step-main">
                  <p class="gd__action">{{ s.action }}</p>
                  <p class="gd__bubble">{{ s.bubble }}</p>
                </div>
                <span class="gd__state">{{ stepStatusLabel(s.no) }}</span>
              </li>
            </ol>

            <p v-if="demo.error.value" class="banner banner--danger">{{ demo.error.value }}</p>
            <p v-else-if="demo.step.value && !result" class="gd__progress">{{ demo.step.value }}</p>

            <!-- 结尾价值卡：把刚跑完的操作翻译成现实价值（可反复看） -->
            <div v-if="result" class="gd__ending">
              <p class="gd__ending-title">{{ ENDING_TEXT.title }}</p>
              <p class="gd__ending-path">{{ ENDING_TEXT.path }}</p>
              <ul class="gd__ending-list">
                <li v-for="(item, i) in ENDING_TEXT.items" :key="i">{{ item }}</li>
              </ul>
              <p class="gd__ending-note">{{ ENDING_TEXT.note }}</p>
            </div>
          </section>
        </div>

        <footer class="gd__foot">
          <template v-if="!demo.running.value && !result">
            <button type="button" class="btn btn--primary" @click="start">开始一键体验</button>
            <button type="button" class="btn" @click="close">先自己逛逛</button>
          </template>

          <template v-else-if="waiting">
            <button type="button" class="btn btn--primary" @click="continueNext">继续下一步 →</button>
          </template>

          <template v-else-if="demo.running.value">
            <span class="gd__running">进行中：{{ demo.step.value || '准备中…' }}</span>
          </template>

          <template v-else>
            <button v-if="result?.route" type="button" class="btn btn--primary" @click="goDecision">
              去看这次的决策 →
            </button>
            <button type="button" class="btn" @click="close">完成</button>
            <button type="button" class="btn" @click="restart">再跑一遍</button>
          </template>
        </footer>
      </div>
    </div>
  </Teleport>
</template>

<script setup lang="ts">
/**
 * 新手指南弹窗：解释层 + 一键体验 4 步向导。
 *
 * 「每步停一下讲人话」用 `onPhaseDone` 的 Promise 实现：第 1~3 步做完后流程挂起，
 * 等用户点「继续下一步」再继续。第 4 步做完直接出总结，不再多按一次。
 *
 * 关闭按钮在体验进行中禁用：流程已经真实写入了数据，中途关窗会让用户以为取消了，
 * 实际后台还在跑。
 */
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { useNoviceStore } from '@/stores/novice'
import { DEMO_STEPS, ENDING_TEXT, GUIDE_SECTIONS } from '@/data/novice'
import { useOneClickDemo, type DemoRunResult } from '@/composables/useOneClickDemo'

const novice = useNoviceStore()
const router = useRouter()
const demo = useOneClickDemo()

const result = ref<DemoRunResult | null>(null)
const waiting = ref(false)
const current = ref(0)
const finishedPhases = ref<number[]>([])

let continueResolver: (() => void) | null = null

function stepStatus(no: number): 'done' | 'current' | 'todo' {
  if (finishedPhases.value.includes(no)) return 'done'
  if (current.value === no) return 'current'
  return 'todo'
}

function stepStatusLabel(no: number): string {
  if (finishedPhases.value.includes(no)) return '完成'
  if (current.value === no) return waiting.value ? '等你继续' : '进行中'
  return '未开始'
}

async function start() {
  result.value = null
  waiting.value = false
  current.value = 1
  finishedPhases.value = []

  const runResult = await demo.run({
    onPhase: (p) => {
      current.value = p.no
      waiting.value = false
    },
    onPhaseDone: async (p) => {
      finishedPhases.value = [...finishedPhases.value, p.no]
      if (p.no < DEMO_STEPS.length) {
        await new Promise<void>((resolve) => {
          waiting.value = true
          continueResolver = () => {
            waiting.value = false
            resolve()
          }
        })
      }
    }
  })

  result.value = runResult
  waiting.value = false
}

function continueNext() {
  continueResolver?.()
  continueResolver = null
}

function restart() {
  result.value = null
  finishedPhases.value = []
  current.value = 0
  waiting.value = false
  void start()
}

function close() {
  if (demo.running.value) return
  novice.closeGuide()
}

function onBackdrop() {
  close()
}

function goDecision() {
  const to = result.value?.route
  if (novice.enabled) novice.openEnding()
  novice.closeGuide()
  if (to) router.push(to)
}
</script>

<style lang="scss" scoped>
.gd {
  position: fixed;
  inset: 0;
  z-index: $z-modal;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: $spacing-lg;
  background: rgba(15, 43, 44, 0.46);
  backdrop-filter: blur(2px);
}

.gd__card {
  display: flex;
  flex-direction: column;
  width: min(680px, 100%);
  max-height: 88vh;
  border: 1px solid $color-border;
  border-radius: $border-radius-xl;
  background: $color-surface;
  box-shadow: $shadow-xl;
}

.gd__head {
  display: flex;
  gap: $spacing-md;
  align-items: flex-start;
  justify-content: space-between;
  padding: $spacing-lg $spacing-lg $spacing-md;
  border-bottom: 1px solid $color-border-soft;
}

.gd__kicker {
  margin: 0 0 4px;
  font-size: 10px;
  letter-spacing: 0.1em;
  color: $accent-dark;
}

.gd__title {
  margin: 0;
  font-size: $font-size-lg;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gd__close {
  flex-shrink: 0;
  width: 28px;
  height: 28px;
  padding: 0;
  border: 1px solid $color-border;
  border-radius: 7px;
  background: $color-surface;
  font-size: 16px;
  line-height: 1;
  color: $color-text-faint;
  cursor: pointer;

  &:hover:not(:disabled) {
    border-color: $error-color;
    color: $error-color;
  }

  &:disabled {
    cursor: not-allowed;
    opacity: 0.45;
  }
}

.gd__body {
  flex: 1;
  min-height: 0;
  padding: $spacing-md $spacing-lg;
  overflow-y: auto;
}

/* 未开启时先看到价值，再决定开不开 */
.gd__value {
  padding: $spacing-md;
  border: 1px solid $color-border-soft;
  border-radius: $radius-control;
  background: $bg-secondary;
}

.gd__value-lead {
  margin: 0;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gd__value-text {
  margin: 6px 0 0;
  font-size: $font-size-sm;
  line-height: 1.8;
  color: $color-text-soft;
}

.gd__value .btn {
  margin-top: $spacing-md;
}

/* 结尾价值卡 */
.gd__ending {
  margin-top: $spacing-lg;
  padding: $spacing-md;
  border: 1px solid $color-border-soft;
  border-left: 3px solid $accent-color;
  border-radius: $radius-control;
  background: $bg-secondary;
}

.gd__ending-title {
  margin: 0;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gd__ending-path {
  margin: 6px 0 $spacing-sm;
  font-size: $font-size-xs;
  letter-spacing: 0.08em;
  color: $accent-dark;
}

.gd__ending-list {
  margin: 0;
  padding-left: 18px;
  font-size: $font-size-xs;
  line-height: 1.9;
  color: $color-text-soft;
}

.gd__ending-note {
  margin: $spacing-sm 0 0;
  font-size: $font-size-xs;
  font-weight: $font-weight-medium;
  line-height: 1.8;
  color: $color-text;
}

.gd__section + .gd__section {
  margin-top: $spacing-lg;
}

.gd__section-title {
  margin: 0 0 6px;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gd__list {
  margin: 0;
  padding-left: 18px;
  font-size: $font-size-sm;
  line-height: 1.75;
  color: $color-text-soft;
}

.gd__hint {
  margin: 0 0 $spacing-sm;
  font-size: $font-size-xs;
  line-height: 1.7;
  color: $color-text-faint;
}

.gd__steps {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}

.gd__step {
  display: flex;
  gap: 10px;
  align-items: center;
  padding: 8px 10px;
  border: 1px solid $color-border-soft;
  border-radius: $radius-control;
  background: $color-surface;

  &--current {
    border-color: rgba($accent-color, 0.5);
    background: rgba($accent-color, 0.06);
  }

  &--done {
    border-color: rgba($success-color, 0.35);
    background: rgba($success-color, 0.05);
  }
}

.gd__no {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  width: 20px;
  height: 20px;
  border: 1px solid $color-border;
  border-radius: 50%;
  font-size: 10px;
  font-weight: $font-weight-semibold;
  color: $color-text-soft;
}

.gd__step--done .gd__no {
  border-color: $success-color;
  background: $success-color;
  color: #fff;
}

.gd__step--current .gd__no {
  border-color: $accent-color;
  background: $accent-color;
  color: #fff;
}

.gd__step-main {
  flex: 1;
  min-width: 0;
}

.gd__action {
  margin: 0;
  font-size: $font-size-sm;
  font-weight: $font-weight-medium;
  color: $color-text;
}

.gd__bubble {
  margin: 2px 0 0;
  font-size: $font-size-xs;
  line-height: 1.5;
  color: $color-text-faint;
}

.gd__state {
  flex-shrink: 0;
  font-size: 10px;
  color: $color-text-faint;
}

.gd__progress {
  margin: $spacing-sm 0 0;
  font-size: $font-size-xs;
  color: $accent-dark;
}

.gd__foot {
  display: flex;
  flex-wrap: wrap;
  gap: $spacing-sm;
  align-items: center;
  padding: $spacing-md $spacing-lg;
  border-top: 1px solid $color-border-soft;
}

.gd__running {
  font-size: $font-size-sm;
  color: $color-text-soft;
}
</style>
