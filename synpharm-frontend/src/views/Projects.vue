<template>
  <div class="pj">
  <Sidebar />
  <main class="pj__main">
    <div class="page">
    <PageHeader title="设计项目" subtitle="需求分析 → 生成 → 评估与编辑：每个阶段都在这里进入">
      <template #actions>
        <button type="button" class="btn" :disabled="loading" @click="loadAll">
          {{ loading ? '加载中…' : '刷新' }}
        </button>
        <button type="button" class="btn" :disabled="demo.running.value" @click="runDemo">
          {{ demo.running.value ? (demo.step.value || '体验中…') : '一键体验' }}
        </button>
        <button type="button" class="btn btn--primary" @click="toggleCreate">
          {{ showCreate ? '取消' : '+ 新建项目' }}
        </button>
      </template>
    </PageHeader>

    <NoviceTip />

    <p v-if="error" class="banner banner--danger">{{ error }}</p>
    <p v-if="notice" class="banner banner--ok">{{ notice }}</p>

    <!-- 新建项目：建完直接进基线页补齐八块，不用再回列表找入口 -->
    <section v-if="showCreate" class="create">
      <header class="create__head">
        <h3 class="create__title">新建项目</h3>
        <p class="create__hint">
          这里只填「能立项」的最小信息。建好后会直接进需求分析页补齐基线八块 ——
          八块不齐不允许冻结，而冻结的基线<TermTip term="baseline" />才是生成任务的唯一输入。
        </p>
      </header>

      <div class="create__grid">
        <label class="field field--wide">
          <span class="field__label">
            项目名称 *
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="体验用的固定名字，方便你在一堆项目里一眼认出这次演示；可以改成你自己的项目名。"
            />
          </span>
          <input v-model.trim="form.name" type="text" maxlength="200" class="field__control"
                 :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }"
                 placeholder="例：EGFR 小分子亲和力优化" />
        </label>
        <label class="field">
          <span class="field__label">
            分子形式 * <TermTip term="modality" />
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="选「小分子」，因为当前只有它能跑真实的指标计算和完整链路。"
            />
          </span>
          <SpSelect
            v-model.number="form.modalityId"
            block
            :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }"
            :options="modalityOptions"
            value-key="id"
            label-key="name"
            placeholder="选择分子形式"
          />
        </label>
        <label class="field">
          <span class="field__label">
            主靶点 * <TermTip term="target" />
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="优先 EGFR；靶点库里没有时改用第一个靶点，保证演示能完整走通。"
            />
          </span>
          <SpSelect
            v-model.number="form.targetId"
            block
            :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }"
            :options="targetOptions"
            value-key="id"
            label-key="name"
            placeholder="选择主靶点"
          />
        </label>
        <label class="field">
          <span class="field__label">
            最少候选数 * <TermTip term="candidate" />
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="至少 3 个，决策页才有得比，能排出「入选」和「备选」。"
            />
          </span>
          <input v-model.number="form.minCandidates" type="number" min="1" class="field__control"
                 :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }" />
        </label>
        <label class="field">
          <span class="field__label">
            作用机制
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="统一填「抑制剂」，让生成和评估有明确方向，演示数据不会太散。"
            />
          </span>
          <SpSelect
            v-model="form.moaCode"
            block
            :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }"
            :options="moaSelectOptions"
            placeholder="— 暂不指定 —"
          />
        </label>
        <label class="field">
          <span class="field__label">
            GPU 配额（小时）
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="给 48 小时，够一条生成 + 评估链路跑完；这是演示用的额度。"
            />
          </span>
          <input v-model.number="form.quotaGpuHours" type="number" min="0" class="field__control"
                 :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }" />
        </label>
        <label class="field">
          <span class="field__label">
            湿实验名额
            <DemoFieldHint
              v-if="demo.prefill.value.active"
              text="8 个湿实验名额，决策页的「名额」取的就是它。"
            />
          </span>
          <input v-model.number="form.quotaWetLab" type="number" min="0" class="field__control"
                 :class="{ 'demo-flash': demo.prefill.value.active && novice.enabled }" />
        </label>
      </div>

      <label class="create__check">
        <input v-model="form.withHardRule" type="checkbox" />
        <span>
          预置一条硬约束「分子量 150~600 Da」
          <em>（基线块4 至少要有一条硬约束才能冻结；建好后可在需求分析页改）</em>
          <DemoFieldHint
            v-if="demo.prefill.value.active"
            text="演示用最直观的一条硬约束：分子量 150~600 Da，太小或太大都不像能成药的分子。"
          />
        </span>
      </label>

      <p v-if="dictMissing.length" class="banner banner--warn"
         title="开发排查：执行 synpharm-deploy/scripts/apply-seeds.sh 补种子后刷新">
        当前无法创建项目：{{ dictMissing.join('、') }}为空。这通常表示系统初始化数据未导入，请联系管理员。
      </p>

      <div class="create__actions">
        <button type="button" class="btn btn--primary" :disabled="creating || !form.name || !form.modalityId || !form.targetId"
                data-demo="create-project"
                @click="createProject">
          {{ creating ? '创建中…' : '创建并去补齐基线 →' }}
        </button>
        <span class="create__tip">分子形式决定后续能算哪些指标、能做哪些编辑动作</span>
      </div>
    </section>

    <section v-if="!projects.length && !loading" class="empty">
      <EmptyState
        title="还没有项目"
        description="点右上角「一键体验」会先替你把项目信息填好，再用高亮框带你逐个点页面上的按钮：建项目 → 冻结基线 → 生成 → 评估冻结 → 决策。"
      >
        <button
          v-if="novice.isNovice"
          type="button"
          class="btn btn--primary"
          :disabled="demo.running.value"
          @click="runDemo"
        >
          {{ demo.running.value ? demo.step.value : '一键体验，先跑一遍看看' }}
        </button>
      </EmptyState>
    </section>

    <div v-else class="grid">
      <article v-for="p in projects" :key="p.id" class="card">
        <header class="card__head">
          <div>
            <h3 class="card__name">{{ p.name }}</h3>
            <p class="card__meta">
              <code>{{ p.projectNo }}</code>
              <span class="card__status">{{ p.status }}</span>
            </p>
          </div>
          <span class="card__id">#{{ p.id }}</span>
        </header>

        <!-- 进度：三个阶段的就绪状态一眼可见 -->
        <ul class="steps">
          <li class="step" :class="p.currentBaselineId ? 'step--done' : 'step--todo'">
            <span class="step__dot" />
            <span class="step__label">基线</span>
            <span class="step__state">{{ p.currentBaselineId ? '已冻结' : '未冻结' }}</span>
          </li>
          <li class="step" :class="p.currentRoundId ? 'step--done' : 'step--todo'">
            <span class="step__dot" />
            <span class="step__label">轮次</span>
            <span class="step__state">{{ p.currentRoundId ? `#${p.currentRoundId}` : '未开始' }}</span>
          </li>
          <li class="step" :class="(p.candidateStats?.total ?? 0) > 0 ? 'step--done' : 'step--todo'">
            <span class="step__dot" />
            <span class="step__label">候选</span>
            <span class="step__state">{{ p.candidateStats?.total ?? 0 }} 个</span>
          </li>
        </ul>

        <div class="card__links">
          <button type="button" class="link" @click="go(`/design/projects/${p.id}/baseline`)">
            需求基线 →
          </button>
          <button
            type="button"
            class="link"
            :class="{ 'link--disabled': !p.currentBaselineId }"
            :title="p.currentBaselineId ? '' : '先冻结基线才能生成'"
            @click="p.currentBaselineId && go(`/design/projects/${p.id}/generation`)"
          >
            候选生成 →
          </button>
          <button
            type="button"
            class="link"
            :class="{ 'link--disabled': !(p.candidateStats?.total ?? 0) }"
            :title="(p.candidateStats?.total ?? 0) ? '' : '先生成候选才能评估'"
            @click="openEvaluation(p)"
          >
            评估与编辑 →
          </button>
          <button
            type="button"
            class="link"
            :class="{ 'link--disabled': !p.currentBaselineId }"
            :title="p.currentBaselineId ? '装配证据 → 否决复核 → 分桶 → 名额' : '先冻结基线：决策只读已评估冻结的候选'"
            @click="p.currentBaselineId && go(`/design/projects/${p.id}/decision`)"
          >
            决策 →
          </button>
        </div>
      </article>
    </div>
  </div>
  </main>
</div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Sidebar from '@/components/Sidebar.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import SpSelect from '@/components/ui/SpSelect.vue'
import NoviceTip from '@/components/novice/NoviceTip.vue'
import TermTip from '@/components/novice/TermTip.vue'
import { requirementApi } from '@/api/requirement'
import { generationApi } from '@/api/generation'
import { useNoviceStore } from '@/stores/novice'
import { useOneClickDemo } from '@/composables/useOneClickDemo'
import { emitDemoEvent } from '@/utils/demoBridge'
import DemoFieldHint from '@/components/novice/DemoFieldHint.vue'
import type { ProjectBrief } from '@/api/requirement'
import type { ApiError } from '@/utils/request'

/**
 * 项目列表 —— 阶段 A~D 各页的唯一入口。
 *
 * 在此之前，基线 / 生成 / 评估三个页面都只认 URL 里的 id，用户只能手敲地址进去。
 * 「一键体验」把七个既有 API 串起来（建项目 → 冻结基线 → 开轮 → 生成 → 评估 → 诊断），
 * 不新增后端端点：这些能力本来就有，缺的只是把它们连起来的那条线。
 */
const router = useRouter()
const route = useRoute()
const novice = useNoviceStore()
/** 一键体验流程抽到 composable：项目列表与「新手指南」共用同一条链路 */
const demo = useOneClickDemo()

const projects = ref<ProjectBrief[]>([])
const loading = ref(false)
const error = ref('')
const notice = ref('')

// ---------------------------------------------------------------- 新建项目

const showCreate = ref(false)
const creating = ref(false)
/** 从靶点库跳来时带过来的靶点；下拉加载完后才可能命中，先记着 */
const pendingTargetId = ref(0)
const modalityOptions = ref<Array<{ id: number; code: string; name: string }>>([])
const targetOptions = ref<Array<{ id: number; name: string }>>([])
const moaOptions = ref<Array<{ code: string; name: string }>>([])
/** 字典/靶点为空：不是用户操作问题，是系统初始化数据没导入 */
const dictMissing = ref<string[]>([])
/** MOA 下拉：首项是显式的「暂不指定」，与原来空 value 的语义一致 */
const moaSelectOptions = computed(() => [
  { value: '', label: '— 暂不指定 —' },
  ...moaOptions.value.map((o) => ({ value: o.code, label: o.name }))
])

const form = ref({
  name: '',
  modalityId: 0,
  targetId: 0,
  minCandidates: 3,
  moaCode: '',
  quotaGpuHours: 48,
  quotaWetLab: 8,
  withHardRule: true
})

function toggleCreate() {
  showCreate.value = !showCreate.value
  if (showCreate.value) {
    void prepareForm()
  }
}

/** 从靶点库带过来时自动展开表单并选中靶点：`/projects?targetId=16&create=1` */
function applyQueryPrefill() {
  const targetId = Number(route.query.targetId ?? 0)
  const wantsCreate = route.query.create === '1'
  if (!targetId && !wantsCreate) return

  if (wantsCreate || targetId) showCreate.value = true
  if (targetId) {
    pendingTargetId.value = targetId
    form.value.targetId = targetId
  }
  if (showCreate.value) void prepareForm()
}

/** 下拉选项一次拉齐；失败不阻断页面，但要记下「哪一项没拉到」 */
async function prepareForm() {
  if (modalityOptions.value.length) return
  const missing: string[] = []
  try {
    const [mod, moa, targets] = await Promise.all([
      requirementApi.listLibrary('MODALITY').catch(() => { missing.push('分子形式字典'); return null }),
      requirementApi.listLibrary('MOA').catch(() => { missing.push('作用机制字典'); return null }),
      requirementApi.listTargets().catch(() => { missing.push('靶点库'); return null })
    ])
    modalityOptions.value = (mod?.list ?? []).map((m) => ({ id: m.id, code: m.code, name: m.name }))
    moaOptions.value = (moa?.list ?? []).map((m) => ({ code: m.code, name: m.name }))
    targetOptions.value = (targets?.list ?? []).map((t) => ({ id: t.id, name: t.name }))

    // 接口成功但返回空，同样是「数据未初始化」
    if (!modalityOptions.value.length) missing.push('分子形式字典')
    if (!targetOptions.value.length) missing.push('靶点库')
    dictMissing.value = [...new Set(missing)]

    // 默认值：小分子 + EGFR（没有就第一个）；从靶点库带来的靶点优先
    const small = modalityOptions.value.find((m) => /SMALL/i.test(m.code)) ?? modalityOptions.value[0]
    if (small && !form.value.modalityId) form.value.modalityId = small.id
    const fromLibrary = targetOptions.value.find((t) => t.id === pendingTargetId.value)
    const egfr = fromLibrary ?? targetOptions.value.find((t) => t.name === 'EGFR') ?? targetOptions.value[0]
    if (egfr && !form.value.targetId) form.value.targetId = egfr.id
  } catch (e) {
    error.value = (e as ApiError)?.message || '加载下拉选项失败'
  }
}

async function createProject() {
  if (creating.value) return
  creating.value = true
  error.value = ''
  notice.value = ''
  try {
    const created = await requirementApi.createProject({
      name: form.value.name,
      modalityId: form.value.modalityId,
      moaCode: form.value.moaCode || undefined,
      minCandidates: form.value.minCandidates,
      quotaGpuHours: form.value.quotaGpuHours,
      quotaWetLab: form.value.quotaWetLab,
      targets: [{ targetId: form.value.targetId, role: 'WILD_TYPE', isPrimary: true }],
      constraintRules: form.value.withHardRule
        ? [{
            ruleType: 'NUMERIC_RANGE',
            severity: 'HARD',
            params: { field: 'MolWt', min: 150, max: 600 },
            weight: 10,
            humanReadable: '分子量 150~600 Da'
          }]
        : undefined
    })
    // 按分子形式补入基线指标：只补缺失项，不覆盖用户调过的权重
    await requirementApi.initMetricsFromModality(created.id).catch(() => null)
    // 一键体验用：告诉悬浮窗「用户已经亲手建好项目」，可以引导下一步
    emitDemoEvent({ type: 'project-created', projectId: created.id })
    notice.value = `项目已创建（#${created.id}），去补齐基线八块后即可冻结`
    showCreate.value = false
    await loadAll()
    router.push(`/design/projects/${created.id}/baseline`)
  } catch (e) {
    error.value = (e as ApiError)?.message || '创建项目失败'
  } finally {
    creating.value = false
  }
}

async function loadAll() {
  loading.value = true
  error.value = ''
  try {
    const page = await requirementApi.listProjects()
    projects.value = page.list ?? []
  } catch (e) {
    error.value = (e as ApiError)?.message || '加载项目列表失败'
  } finally {
    loading.value = false
  }
}

/** 一键体验：把「已经准备好的内容」填进真实表单，让用户核对后自己点创建 */
async function applyDemoPrefill() {
  const p = demo.prefill.value
  if (!p.active) return
  showCreate.value = true
  await prepareForm()

  form.value.name = p.name || form.value.name
  form.value.modalityId = p.modalityId || form.value.modalityId
  form.value.targetId = p.targetId || form.value.targetId
  form.value.minCandidates = p.minCandidates
  form.value.quotaGpuHours = p.quotaGpuHours
  form.value.quotaWetLab = p.quotaWetLab
  form.value.withHardRule = true
  form.value.moaCode = 'INHIBITOR'
}

// 体验从别的页面开始时，回到本页后同样要能把表单填好
watch(
  () => demo.prefill.value,
  () => {
    if (demo.prefill.value.active) void applyDemoPrefill()
  },
  { deep: true }
)

onMounted(async () => {
  await loadAll()
  applyQueryPrefill()
  await applyDemoPrefill()
})

function go(path: string) {
  router.push(path)
}

/** 从生成页进评估：先查最新批次的保留候选 */
async function openEvaluation(p: ProjectBrief) {
  error.value = ''
  try {
    const runs = await generationApi.list(p.id)
    const latest = runs.list?.[0]
    if (!latest) {
      error.value = '该项目还没有生成批次'
      return
    }
    const logs = await generationApi.candidateLogs(latest.id, 'S7_QUOTA', 'KEPT')
    const candidateId = logs.find((l) => l.candidateId)?.candidateId
    if (!candidateId) {
      error.value = '该批次没有可评估的候选（可能全部被筛掉）'
      return
    }
    router.push({ path: `/design/candidates/${candidateId}/evaluation`, query: { projectId: String(p.id) } })
  } catch (e) {
    error.value = (e as ApiError)?.message || '打开评估页失败'
  }
}

// ---------------------------------------------------------------- 一键体验

/**
 * 一键体验入口：把流程交给右下角的 DemoDock。
 *
 * 体验过程中流程会自己切页，所以这里只负责把悬浮窗打开，不在本页等结果。
 */
function runDemo() {
  error.value = ''
  notice.value = ''
  demo.openAndStart()
}

</script>

<style lang="scss" scoped>
.pj {
  display: flex;
  min-height: 100vh;
  background: $bg-secondary;
}

.pj__main {
  flex: 1;
  padding: $spacing-lg $spacing-xl $spacing-2xl;
}

.page {
  display: flex;
  flex-direction: column;
  gap: $spacing-md;
}
.empty {
  padding: $spacing-2xl 0;
}

/* 一键体验：系统替你填过的文本框双闪两下，提示「这不是你自己的输入」 */
.demo-flash {
  animation: demo-field-flash 4.2s $ease-out infinite;
}

@keyframes demo-field-flash {
  0%,
  24%,
  100% {
    box-shadow: none;
  }

  6%,
  18% {
    box-shadow: 0 0 0 3px rgba($accent-color, 0.22);
  }

  12% {
    box-shadow: none;
  }
}

@media (prefers-reduced-motion: reduce) {
  .demo-flash {
    animation: none;
  }
}

.create {
  padding: $spacing-md;
  border: 1px solid $color-border;
  border-radius: $radius-card;
  background: $color-surface;

  &__head {
    margin-bottom: $spacing-md;
  }

  &__title {
    margin: 0 0 6px;
    font-size: $font-size-lg;
    font-weight: $font-weight-semibold;
    color: $color-text;
  }

  &__hint {
    max-width: 760px;
    margin: 0;
    font-size: $font-size-sm;
    line-height: 1.6;
    color: $color-text-faint;
  }

  &__grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(190px, 1fr));
    gap: $spacing-sm;
  }

  &__check {
    display: flex;
    gap: $spacing-sm;
    align-items: flex-start;
    margin-top: $spacing-md;
    font-size: $font-size-sm;
    color: $color-text-soft;
    cursor: pointer;

    em {
      display: block;
      margin-top: 2px;
      font-size: $font-size-xs;
      font-style: normal;
      color: $color-text-faint;
    }
  }

  &__actions {
    display: flex;
    flex-wrap: wrap;
    gap: $spacing-md;
    align-items: center;
    margin-top: $spacing-md;
    padding-top: $spacing-md;
    border-top: 1px solid $color-border;
  }

  &__tip {
    font-size: $font-size-xs;
    color: $color-text-faint;
  }
}

.field {
  display: flex;
  flex-direction: column;
  gap: 4px;

  &--wide {
    grid-column: span 2;
  }

  &__label {
    font-size: $font-size-xs;
    color: $color-text-faint;
  }

  &__control {
    padding: 7px 9px;
    border: 1px solid $color-border;
    border-radius: $radius-control;
    font-size: $font-size-sm;
    color: $color-text;
    background: $color-surface;
  }
}

.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(340px, 1fr));
  gap: $spacing-md;
}

.card {
  display: flex;
  flex-direction: column;
  gap: $spacing-md;
  padding: $spacing-md;
  border: 1px solid $color-border;
  border-radius: $radius-card;
  background: $color-surface;
  box-shadow: $shadow-card;
  transition: box-shadow $transition-fast;

  &:hover {
    box-shadow: $shadow-card-hover;
  }

  &__head {
    display: flex;
    gap: $spacing-sm;
    align-items: flex-start;
    justify-content: space-between;
  }

  &__name {
    margin: 0 0 4px;
    font-size: $font-size-lg;
    font-weight: $font-weight-semibold;
    color: $color-text;
  }

  &__meta {
    display: flex;
    gap: $spacing-sm;
    margin: 0;
    font-size: $font-size-xs;
    color: $color-text-faint;

    code {
      font-family: monospace;
    }
  }

  &__status {
    padding: 0 6px;
    border-radius: $radius-pill;
    background: $color-surface-sunken;
  }

  &__id {
    font-family: monospace;
    font-size: $font-size-xs;
    color: $text-muted;
  }

  &__links {
    display: flex;
    flex-wrap: wrap;
    gap: $spacing-xs;
    margin-top: auto;
    padding-top: $spacing-sm;
    border-top: 1px solid $color-border-soft;
  }
}

.steps {
  display: flex;
  flex-direction: column;
  gap: 5px;
  margin: 0;
  padding: 0;
  list-style: none;
}

.step {
  display: flex;
  gap: $spacing-sm;
  align-items: center;
  font-size: $font-size-sm;

  &__dot {
    width: 7px;
    height: 7px;
    border-radius: 50%;
    background: $text-muted;
  }

  &__label {
    min-width: 40px;
    color: $color-text-soft;
  }

  &__state {
    font-size: $font-size-xs;
    color: $color-text-faint;
  }

  &--done {
    .step__dot {
      background: $success-color;
    }

    .step__state {
      color: $success-color;
    }
  }

  &--todo {
    .step__dot {
      background: rgba($text-muted, 0.5);
    }
  }
}

.link {
  padding: 4px 10px;
  border: 1px solid $color-border;
  border-radius: $radius-control;
  font-size: $font-size-xs;
  color: $color-brand-strong;
  background: $color-surface;
  cursor: pointer;

  &:hover:not(.link--disabled) {
    border-color: $color-brand;
    background: $color-brand-softer;
  }

  &--disabled {
    color: $text-muted;
    cursor: not-allowed;
  }
}
</style>
