<template>
  <Teleport to="body">
    <!-- 收起态：小球不挡页面，点开看「现在该点哪里」 -->
    <div
      v-if="demo.dockOpen.value && demo.collapsed.value"
      class="dd-ball"
      :class="{ 'dd-ball--waiting': demo.waiting.value }"
      :style="posStyle"
      @pointerdown="beginBallDrag"
    >
      <button
        type="button"
        class="dd-ball__main"
        :title="ballTitle"
        :aria-label="ballTitle"
        @click="onBallClick"
      >
        <span class="dd-ball__label">{{ ballLabel }}</span>
        <span class="dd-ball__sub">第 {{ demo.currentPhase.value }}/{{ total }} 步</span>
      </button>
      <button
        type="button"
        class="dd-ball__expand"
        title="展开体验面板"
        aria-label="展开体验面板"
        @click.stop="demo.expand()"
      >
        ⌃
      </button>
    </div>

    <!-- 展开态：可拖动面板，讲清「已填了什么 + 该点页面上哪个按钮」 -->
    <section v-else-if="demo.dockOpen.value" class="dd" :style="posStyle" role="dialog" aria-label="一键体验">
      <header class="dd__head" title="按住这里可以拖动面板" @pointerdown="beginDrag">
        <span class="dd__grip" aria-hidden="true">⠿</span>
        <div class="dd__head-text">
          <p class="dd__kicker">一键体验 · {{ phaseLabel }}</p>
          <p class="dd__title">{{ currentStep.action }}</p>
        </div>
        <button type="button" class="dd__icon" title="缩成小球" aria-label="缩成小球" @click="demo.collapse()">
          —
        </button>
        <button
          v-if="!demo.running.value"
          type="button"
          class="dd__icon"
          title="关闭"
          aria-label="关闭"
          @click="demo.close()"
        >
          ×
        </button>
      </header>

      <div ref="logBox" class="dd__body">
        <p class="dd__bubble">{{ currentStep.bubble }}</p>

        <!-- 填好的内容：不再让用户猜系统用了什么 -->
        <div v-if="facts.length" class="dd__facts">
          <p class="dd__facts-title">{{ factsTitle }}</p>
          <dl class="dd__facts-list">
            <div v-for="f in facts" :key="f.label" class="dd__fact">
              <dt>{{ f.label }}</dt>
              <dd>{{ f.value }}</dd>
            </div>
          </dl>
        </div>

        <!-- 目标按钮是灰的：先把原因说清楚，等它变亮再引导 -->
        <p v-if="demo.blocked.value" class="dd__blocked" role="status">
          <span class="dd__blocked-dot" aria-hidden="true" />
          {{ demo.blocked.value }}
        </p>

        <ul class="dd__logs" aria-live="polite">
          <li
            v-for="entry in demo.logs.value"
            :key="entry.id"
            class="dd__log"
            :class="`dd__log--${entry.status}`"
          >
            <span class="dd__mark" aria-hidden="true">
              <span v-if="entry.status === 'doing'" class="u-spinner dd__spinner" />
              <template v-else-if="entry.status === 'done'">✓</template>
              <template v-else-if="entry.status === 'warn'">!</template>
              <template v-else>–</template>
            </span>
            <span>{{ entry.text }}</span>
          </li>
        </ul>

        <p v-if="demo.error.value" class="banner banner--danger dd__banner">{{ demo.error.value }}</p>

        <div v-else-if="demo.result.value" class="dd__summary">
          <p class="dd__summary-title">这次你亲手完成了</p>
          <p class="dd__summary-text">{{ demo.result.value.summary }}</p>
        </div>
      </div>

      <footer class="dd__foot">
        <template v-if="demo.waiting.value">
          <span class="dd__cue">
            <span class="dd__cue-dot" aria-hidden="true" />
            {{ demo.pointer.value?.label || '请点页面上的高亮按钮' }}
          </span>
          <button type="button" class="btn dd__quit" @click="demo.quit()">退出体验</button>
        </template>

        <template v-else-if="demo.running.value">
          <span class="dd__running">
            <span class="u-spinner dd__spinner" />
            {{ demo.step.value || '准备中…' }}
          </span>
          <button type="button" class="btn dd__quit" @click="demo.quit()">退出体验</button>
        </template>

        <template v-else-if="demo.result.value">
          <button
            v-if="demo.result.value.route"
            type="button"
            class="btn btn--primary dd__btn"
            @click="goDecision"
          >
            去看这次决策 →
          </button>
          <button type="button" class="btn" @click="demo.openAndStart()">再走一遍</button>
          <button type="button" class="btn" @click="demo.close()">收起</button>
        </template>

        <template v-else>
          <button type="button" class="btn btn--primary dd__btn" @click="demo.openAndStart()">
            重新体验
          </button>
          <button type="button" class="btn" @click="demo.close()">关闭</button>
        </template>
      </footer>
    </section>

    <!-- 指向页面真实按钮的高亮框 -->
    <DemoPointer
      v-if="demo.pointer.value"
      :target="demo.pointer.value.key"
      :label="demo.pointer.value.label"
    />
  </Teleport>
</template>

<script setup lang="ts">
/**
 * 一键体验 · 悬浮窗（引导式）
 *
 * 不替用户点按钮：面板只负责
 *   1. 展示「已经替你填好的内容」；
 *   2. 用高亮框指向页面上真实的按钮；
 *   3. 用户点完后，把「你做了什么」记下来并推进到下一步。
 *
 * 两种形态：可拖动的面板 / 角落小球。小球只是不挡视线，点开即回到面板。
 */
import { computed, nextTick, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useNoviceStore } from '@/stores/novice'
import { DEMO_STEPS } from '@/data/novice'
import { useOneClickDemo } from '@/composables/useOneClickDemo'
import { useFloatingPanel } from '@/composables/useFloatingPanel'
import DemoPointer from '@/components/novice/DemoPointer.vue'

const demo = useOneClickDemo()
const novice = useNoviceStore()
const router = useRouter()

const total = DEMO_STEPS.length
const logBox = ref<HTMLElement | null>(null)

// 切页动作交给组件：composable 只负责「该去哪」，不直接依赖路由实例
demo.setNavigator((path) => {
  void router.push(path)
})

const currentStep = computed(
  () => DEMO_STEPS.find((s) => s.no === demo.currentPhase.value) ?? DEMO_STEPS[0]
)

const phaseLabel = computed(() => {
  const no = demo.currentPhase.value || 1
  if (demo.waiting.value) return `第 ${no}/${total} 步 · 等你在页面上点`
  if (demo.finishedPhases.value.includes(no)) return `第 ${no}/${total} 步 · 已完成`
  return `第 ${no}/${total} 步`
})

const ballLabel = computed(() => {
  if (demo.waiting.value) return '点页面'
  if (demo.running.value) return '体验中'
  if (demo.result.value) return '看结果'
  if (demo.error.value) return '重试'
  return '一键体验'
})

const ballTitle = computed(() =>
  demo.waiting.value ? '展开看现在该点哪个按钮' : '展开一键体验面板'
)

/** 面板里展示「已填好/会用到」的内容：不让用户猜系统用了什么 */
const facts = computed<Array<{ label: string; value: string }>>(() => {
  const p = demo.prepared.value
  if (!p) return []
  const no = demo.currentPhase.value

  if (no === 1) {
    return [
      { label: '项目名', value: p.name },
      { label: '靶点', value: p.targetName },
      { label: '分子形式', value: p.modalityName },
      { label: '硬约束', value: p.constraint },
      { label: '配额', value: `GPU ${p.quotaGpuHours}h · 湿实验 ${p.quotaWetLab} 个` },
      { label: '最少候选', value: `${p.minCandidates} 个` }
    ]
  }
  if (no === 2) {
    return [
      { label: '基线', value: '沿用上一步建好的需求八块' },
      { label: '冻结后', value: '只读快照，生成与决策都只认它' }
    ]
  }
  if (no === 3) {
    return [
      { label: '示例种子', value: p.sampleNames.join('、') },
      { label: '批次性质', value: '导入后筛选（不生成新结构）' }
    ]
  }
  if (no === 4) {
    return [
      { label: '候选', value: `#${demo.candidateId.value}` },
      { label: '动作', value: '评估并冻结，决策只认冻结过的候选' }
    ]
  }
  return [
    { label: '候选', value: `#${demo.candidateId.value}` },
    { label: '规则', value: '按加权评分排名，名额取湿实验余额' }
  ]
})

const factsTitle = computed(() => (demo.currentPhase.value === 1 ? '已替你填好' : '这一步会用到'))

/** 体验开始后，收起上一轮在决策页的小结，避免和悬浮窗叠在一起 */
watch(
  () => demo.running.value,
  (running) => {
    if (running) novice.closeEnding()
  }
)

/** 日志新增或从「进行中」变成结果时，自动滚到底部 */
watch(
  () => demo.logs.value.map((l) => `${l.status}:${l.text}`).join('|'),
  async () => {
    await nextTick()
    const el = logBox.value
    if (el) el.scrollTop = el.scrollHeight
  }
)

/* ------------------------------ 拖动 ------------------------------ */

const { posStyle, beginDrag, moveTo, resetPos } = useFloatingPanel()

// 展开 / 收起时尺寸变化较大，回到默认角落，避免窗口一半在屏幕外
watch(() => demo.collapsed.value, resetPos)

/** 小球整体是一个按钮，用「移动超过 4px 才算拖动」来区分点击与拖动 */
let ballDragged = false

function beginBallDrag(e: PointerEvent) {
  const root = e.currentTarget as HTMLElement
  if ((e.target as HTMLElement).closest('.dd-ball__expand')) return

  const startX = e.clientX
  const startY = e.clientY
  const rect = root.getBoundingClientRect()
  const offsetX = startX - rect.left
  const offsetY = startY - rect.top
  ballDragged = false

  const move = (ev: PointerEvent) => {
    if (!ballDragged && Math.abs(ev.clientX - startX) + Math.abs(ev.clientY - startY) <= 4) return
    ballDragged = true
    moveTo(root, ev, offsetX, offsetY)
  }
  const stop = () => {
    window.removeEventListener('pointermove', move)
    window.removeEventListener('pointerup', stop)
    window.removeEventListener('pointercancel', stop)
  }
  window.addEventListener('pointermove', move)
  window.addEventListener('pointerup', stop)
  window.addEventListener('pointercancel', stop)
}

/* ------------------------------ 动作 ------------------------------ */

function onBallClick(e: MouseEvent) {
  // 刚刚是在拖球：这次点击只当作拖动结束
  if (ballDragged) {
    ballDragged = false
    e.preventDefault()
    e.stopPropagation()
    return
  }
  demo.expand()
}

function goDecision() {
  const to = demo.result.value?.route
  if (novice.enabled) novice.openEnding()
  demo.close()
  if (to) void router.push(to)
}
</script>

<style lang="scss" scoped>
.dd {
  position: fixed;
  right: $spacing-lg;
  bottom: $spacing-lg;
  z-index: 260;
  display: flex;
  flex-direction: column;
  width: min(360px, calc(100vw - 32px));
  max-height: min(560px, calc(100vh - 48px));
  overflow: hidden;
  border: 1px solid $color-border;
  border-radius: $border-radius-xl;
  background: $color-surface;
  box-shadow: $shadow-xl;
  animation: dd-rise 0.24s $ease-out both;
}

.dd__head {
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

.dd__grip {
  flex-shrink: 0;
  font-size: 12px;
  letter-spacing: -2px;
  color: $color-text-faint;
}

.dd__head-text {
  flex: 1;
  min-width: 0;
}

.dd__kicker {
  margin: 0;
  font-size: 10px;
  letter-spacing: 0.08em;
  color: $accent-dark;
}

.dd__title {
  margin: 2px 0 0;
  overflow: hidden;
  font-size: $font-size-sm;
  font-weight: $font-weight-semibold;
  color: $color-text;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.dd__icon {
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

.dd__body {
  flex: 1;
  min-height: 0;
  padding: 10px 12px;
  overflow-y: auto;
}

.dd__bubble {
  margin: 0 0 $spacing-sm;
  font-size: $font-size-xs;
  line-height: 1.65;
  color: $color-text-soft;
}

/* 已填好 / 这一步会用到 */
.dd__facts {
  margin-bottom: $spacing-sm;
  padding: $spacing-sm;
  border: 1px solid $color-border-soft;
  border-left: 3px solid $accent-color;
  border-radius: $radius-control;
  background: $bg-secondary;
}

.dd__facts-title {
  margin: 0 0 6px;
  font-size: 10px;
  font-weight: $font-weight-semibold;
  letter-spacing: 0.06em;
  color: $accent-dark;
}

.dd__facts-list {
  display: flex;
  flex-direction: column;
  gap: 4px;
  margin: 0;
}

.dd__fact {
  display: flex;
  gap: 8px;
  font-size: $font-size-xs;
  line-height: 1.5;

  dt {
    flex-shrink: 0;
    width: 56px;
    color: $color-text-faint;
  }

  dd {
    flex: 1;
    min-width: 0;
    margin: 0;
    color: $color-text;
    word-break: break-all;
  }
}

.dd__blocked {
  display: flex;
  gap: 8px;
  align-items: flex-start;
  margin: 0 0 $spacing-sm;
  padding: $spacing-sm;
  border: 1px solid rgba($warning-color, 0.35);
  border-radius: $radius-control;
  background: rgba($warning-color, 0.08);
  font-size: $font-size-xs;
  line-height: 1.65;
  color: $color-text;
}

.dd__blocked-dot {
  flex-shrink: 0;
  width: 6px;
  height: 6px;
  margin-top: 6px;
  border-radius: 50%;
  background: $warning-color;
}

.dd__logs {
  display: flex;
  flex-direction: column;
  gap: 6px;
  max-height: 150px;
  margin: 0;
  padding: 0;
  overflow-y: auto;
  list-style: none;
}

.dd__log {
  display: flex;
  gap: 8px;
  align-items: flex-start;
  font-size: $font-size-xs;
  line-height: 1.55;
  color: $color-text-soft;
  animation: dd-log-in 0.2s ease-out both;

  &--warn {
    color: $warning-color;
  }

  &--skip {
    color: $color-text-faint;
  }
}

.dd__mark {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  width: 14px;
  height: 14px;
  margin-top: 1px;
  border-radius: 50%;
  font-size: 9px;
  font-weight: $font-weight-semibold;
}

.dd__log--done .dd__mark {
  color: $success-color;
  background: rgba($success-color, 0.12);
}

.dd__log--warn .dd__mark {
  color: $warning-color;
  background: rgba($warning-color, 0.14);
}

.dd__log--skip .dd__mark {
  color: $color-text-faint;
  background: $bg-tertiary;
}

.dd__spinner {
  width: 12px;
  height: 12px;
  border-width: 1.5px;
}

.dd__banner {
  margin: $spacing-sm 0 0;
}

.dd__summary {
  margin-top: $spacing-sm;
  padding: $spacing-sm;
  border: 1px solid $color-border-soft;
  border-left: 3px solid $accent-color;
  border-radius: $radius-control;
  background: $bg-secondary;
}

.dd__summary-title {
  margin: 0;
  font-size: $font-size-xs;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.dd__summary-text {
  margin: 4px 0 0;
  font-size: $font-size-xs;
  line-height: 1.7;
  color: $color-text-soft;
}

.dd__foot {
  display: flex;
  flex-wrap: wrap;
  gap: $spacing-sm;
  align-items: center;
  padding: 10px 12px;
  border-top: 1px solid $color-border-soft;
}

.dd__btn {
  flex-shrink: 0;
}

.dd__cue {
  display: inline-flex;
  flex: 1;
  gap: 8px;
  align-items: center;
  min-width: 150px;
  font-size: $font-size-xs;
  line-height: 1.5;
  color: $accent-dark;
}

.dd__cue-dot {
  flex-shrink: 0;
  width: 8px;
  height: 8px;
  border-radius: 50%;
  background: $accent-color;
  animation: dd-cue 1.2s ease-in-out infinite;
}

.dd__quit {
  flex-shrink: 0;
  padding: 4px 10px;
  font-size: $font-size-xs;
}

.dd__running {
  display: inline-flex;
  flex: 1;
  gap: 8px;
  align-items: center;
  font-size: $font-size-xs;
  color: $accent-dark;
}

/* ------------------------------ 小球 ------------------------------ */

.dd-ball {
  position: fixed;
  right: $spacing-lg;
  bottom: $spacing-lg;
  z-index: 260;
  width: 68px;
  height: 68px;
  border-radius: 50%;
  background: linear-gradient(145deg, $accent-light, $accent-dark);
  box-shadow: 0 12px 26px rgba(13, 148, 136, 0.34);
  cursor: grab;
  touch-action: none;

  &:active {
    cursor: grabbing;
  }

  &--waiting {
    animation: dd-pulse 2.4s $ease-in-out infinite;
  }
}

.dd-ball__main {
  display: flex;
  flex-direction: column;
  gap: 2px;
  align-items: center;
  justify-content: center;
  width: 100%;
  height: 100%;
  padding: 0;
  border: 0;
  border-radius: 50%;
  background: transparent;
  color: #fff;
  cursor: pointer;
}

.dd-ball__label {
  font-size: 12px;
  font-weight: $font-weight-semibold;
  letter-spacing: 0.02em;
}

.dd-ball__sub {
  font-size: 9px;
  opacity: 0.72;
}

.dd-ball__expand {
  position: absolute;
  top: -2px;
  right: -2px;
  width: 20px;
  height: 20px;
  padding: 0;
  border: 1px solid $color-border;
  border-radius: 50%;
  background: $color-surface;
  box-shadow: $shadow-sm;
  font-size: 10px;
  line-height: 1;
  color: $color-text-soft;
  cursor: pointer;

  &:hover {
    border-color: $accent-color;
    color: $accent-dark;
  }
}

/* ------------------------------ 动效 ------------------------------ */

@keyframes dd-rise {
  from {
    opacity: 0;
    transform: translateY(10px) scale(0.98);
  }

  to {
    opacity: 1;
    transform: none;
  }
}

@keyframes dd-log-in {
  from {
    opacity: 0;
    transform: translateY(3px);
  }

  to {
    opacity: 1;
    transform: none;
  }
}

@keyframes dd-pulse {
  0%,
  100% {
    box-shadow: 0 0 0 0 rgba(13, 148, 136, 0.42), 0 12px 26px rgba(13, 148, 136, 0.34);
  }

  50% {
    box-shadow: 0 0 0 12px rgba(13, 148, 136, 0), 0 12px 26px rgba(13, 148, 136, 0.34);
  }
}

@keyframes dd-cue {
  0%,
  100% {
    opacity: 1;
  }

  50% {
    opacity: 0.3;
  }
}

@media (prefers-reduced-motion: reduce) {
  .dd,
  .dd-ball--waiting,
  .dd__log,
  .dd__cue-dot {
    animation: none;
  }
}
</style>
