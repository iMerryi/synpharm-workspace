/**
 * 一键体验 · 引导式流程
 * ============================================================================
 * 与第一版最大的不同：**不再由我们的按钮替用户跑接口**，而是
 *   1. 把要填的内容准备好，直接填进平台的真实表单，并在悬浮窗里原样展示；
 *   2. 用高亮框指向页面上真实的按钮（创建项目 / 冻结基线 / 提交本批 / 评估并冻结 / 生成决策）；
 *   3. 用户自己点，页面执行成功后会发一条事件（见 utils/demoBridge.ts），
 *      我们据此记录「你做了什么」并把引导移到下一步。
 *
 * 状态放模块级单例：项目列表、小白指南、悬浮窗三处共用同一次体验；
 * 悬浮窗挂在 App.vue 上，切页不会中断。
 */
import { ref } from 'vue'
import { requirementApi } from '@/api/requirement'
import { waitDemoEvent, type DemoEventPayload, type DemoEventType } from '@/utils/demoBridge'
import type { ApiError } from '@/utils/request'

export type DemoLogStatus = 'doing' | 'done' | 'warn' | 'skip'

export interface DemoLogEntry {
  id: number
  /** 1~5，与 DEMO_STEPS.no 一致 */
  phase: number
  text: string
  status: DemoLogStatus
}

/** 提前准备好的、要填进平台表单的内容 */
export interface DemoPrepared {
  name: string
  targetId: number
  targetName: string
  modalityId: number
  modalityName: string
  minCandidates: number
  quotaGpuHours: number
  quotaWetLab: number
  /** 硬约束的一句话描述 */
  constraint: string
  /** 生成步骤会载入的示例种子 */
  sampleNames: string[]
}

/** 项目列表页据此把真实表单填好 */
export interface DemoPrefill {
  active: boolean
  name: string
  targetId: number
  modalityId: number
  minCandidates: number
  quotaGpuHours: number
  quotaWetLab: number
}

/** 要在页面上高亮的真实按钮（data-demo 的值） */
export interface DemoPointer {
  key: string
  label: string
}

export interface DemoRunResult {
  projectId: number
  decisionNo: string
  route: string
  summary: string
}

/* ------------------------------------------------------------------ */
/* 模块级单例状态                                                      */
/* ------------------------------------------------------------------ */

const running = ref(false)
const step = ref('')
const error = ref('')
const notice = ref('')
const logs = ref<DemoLogEntry[]>([])
/** 正在等用户点页面按钮 */
const waiting = ref(false)
const dockOpen = ref(false)
const collapsed = ref(false)
const currentPhase = ref(1)
const finishedPhases = ref<number[]>([])
const result = ref<DemoRunResult | null>(null)

const prepared = ref<DemoPrepared | null>(null)
const prefill = ref<DemoPrefill>({
  active: false,
  name: '',
  targetId: 0,
  modalityId: 0,
  minCandidates: 3,
  quotaGpuHours: 48,
  quotaWetLab: 8
})
const pointer = ref<DemoPointer | null>(null)

const projectId = ref(0)
const candidateId = ref(0)
/** 目标按钮暂时不可点时的原因（灰按钮不引导用户硬点） */
const blocked = ref('')

let logSeq = 0
let aborted = false
let runToken = 0
let cancelWait: (() => void) | null = null
let navigate: ((path: string) => void) | null = null

/* ------------------------------------------------------------------ */
/* 小工具                                                              */
/* ------------------------------------------------------------------ */

function pushLog(phase: number, text: string, status: DemoLogStatus = 'doing'): number {
  const id = ++logSeq
  logs.value.push({ id, phase, text, status })
  return id
}

function finishLog(id: number, text: string, status: DemoLogStatus = 'done') {
  const entry = logs.value.find((l) => l.id === id)
  if (!entry) return
  entry.text = text
  entry.status = status
}

/** 退出或出错时，把还挂着「进行中」的行收尾 */
function closeDoingLogs(text: string, status: DemoLogStatus = 'skip') {
  for (const entry of logs.value) {
    if (entry.status === 'doing') {
      entry.status = status
      entry.text = text
    }
  }
}

function completePhase(no: number) {
  finishedPhases.value = [...new Set([...finishedPhases.value, no])]
}

function go(path: string) {
  try {
    navigate?.(path)
  } catch {
    // 切页失败不中断：数据已写在系统里，用户可以自己点过去
  }
}

function say(text: string) {
  step.value = text
}

/** 等页面发来「用户已完成某个真实操作」的事件 */
function waitEvent(type: DemoEventType): Promise<DemoEventPayload> {
  return new Promise((resolve, reject) => {
    cancelWait = waitDemoEvent(
      type,
      (payload) => {
        cancelWait = null
        resolve(payload)
      },
      () => {
        cancelWait = null
        reject(new Error('aborted'))
      }
    )
  })
}

/**
 * 高亮页面按钮并等用户点它。
 * 先实时确认按钮不是灰的；灰着就把原因说清楚，等它变亮再引导。
 * 这一行日志会在等待期间转圈，用户点成功后变成「你已…」。
 */
async function awaitClick(
  phase: number,
  event: DemoEventType,
  key: string,
  label: string,
  doingText: string,
  doneText: (p: DemoEventPayload) => string,
  reason = ''
): Promise<DemoEventPayload> {
  if (aborted) throw new Error('aborted')
  await waitTargetEnabled(key, reason)
  const logId = pushLog(phase, doingText, 'doing')
  pointer.value = { key, label }
  waiting.value = true
  say(label)
  try {
    const payload = await waitEvent(event)
    finishLog(logId, doneText(payload))
    return payload
  } finally {
    waiting.value = false
    pointer.value = null
    blocked.value = ''
  }
}

/** 读「提交本批」按钮上的 data-seeds：用户可能已经自己选好了 */
function currentSeedCount(): number {
  const el = document.querySelector<HTMLElement>('[data-demo="submit-generation"]')
  return Number(el?.dataset.seeds ?? 0)
}

/** 按钮是否处于不可点状态（原生 disabled / aria-disabled / pointer-events: none） */
function isElementDisabled(el: HTMLElement): boolean {
  if (el.matches(':disabled')) return true
  if (el.getAttribute('aria-disabled') === 'true') return true
  return getComputedStyle(el).pointerEvents === 'none'
}

function sleep(ms: number) {
  return new Promise<void>((resolve) => window.setTimeout(resolve, ms))
}

/**
 * 实时盯着目标按钮：不在页面上就等页面加载；在但是灰的就把原因写进面板，
 * 按钮变亮后自动继续，不会让用户对着一个点不动的灰按钮发呆。
 */
async function waitTargetEnabled(key: string, reason: string) {
  while (!aborted) {
    const el = document.querySelector<HTMLElement>(`[data-demo="${key}"]`)
    if (el && !isElementDisabled(el)) {
      blocked.value = ''
      return
    }
    blocked.value =
      reason ||
      (el
        ? '页面上的按钮现在还是灰的，先按页面提示处理；按钮亮起来会自动提示你。'
        : '正在等页面准备好…')
    say('按钮还不可点，先按页面提示处理')
    await sleep(350)
  }
  throw new Error('aborted')
}

/* ------------------------------------------------------------------ */
/* 对外动作                                                            */
/* ------------------------------------------------------------------ */

function openAndStart() {
  dockOpen.value = true
  collapsed.value = false
  if (!running.value) void run()
}

/** 退出引导：用户想自己操作时用，流程停在原地，不再推进 */
function quit() {
  if (!running.value) {
    dockOpen.value = false
    return
  }
  aborted = true
  cancelWait?.()
  cancelWait = null
  closeDoingLogs('已退出体验，可以按自己的节奏继续操作')
  waiting.value = false
  pointer.value = null
  blocked.value = ''
  running.value = false
}

function close() {
  if (!running.value) dockOpen.value = false
}

function collapse() {
  collapsed.value = true
}

function expand() {
  collapsed.value = false
}

function setNavigator(fn: (path: string) => void) {
  navigate = fn
}

/* ------------------------------------------------------------------ */
/* 主流程                                                              */
/* ------------------------------------------------------------------ */

async function run(): Promise<void> {
  if (running.value) return
  const token = ++runToken
  running.value = true
  aborted = false
  result.value = null
  error.value = ''
  notice.value = ''
  logs.value = []
  finishedPhases.value = []
  waiting.value = false
  pointer.value = null
  blocked.value = ''
  projectId.value = 0
  candidateId.value = 0
  currentPhase.value = 1

  try {
    /* ---------- 准备要填入的内容（只读，不写数据） ---------- */
    let logId = pushLog(1, '准备要替你填好的内容…')
    const modalities = await requirementApi.listLibrary('MODALITY').catch(() => null)
    const modality = pickModality(modalities?.list ?? null)
    const target = await pickTarget()
    const demo: DemoPrepared = {
      name: `${target.name} 小分子演示`,
      targetId: target.id,
      targetName: target.name,
      modalityId: modality.id,
      modalityName: modality.name,
      minCandidates: 3,
      quotaGpuHours: 48,
      quotaWetLab: 8,
      constraint: '分子量 150~600 Da（硬约束）',
      sampleNames: ['阿司匹林', '布洛芬', '厄洛替尼']
    }
    prepared.value = demo
    prefill.value = {
      active: true,
      name: demo.name,
      targetId: demo.targetId,
      modalityId: demo.modalityId,
      minCandidates: demo.minCandidates,
      quotaGpuHours: demo.quotaGpuHours,
      quotaWetLab: demo.quotaWetLab
    }
    finishLog(
      logId,
      `已填好：项目「${demo.name}」· 靶点 ${demo.targetName} · ${demo.modalityName}`
    )
    go('/projects')

    /* ---------- 第 1 步：用户点「创建并去补齐基线」 ---------- */
    const created = await awaitClick(
      1,
      'project-created',
      'create-project',
      '点页面上的「创建并去补齐基线 →」',
      '等待你点「创建并去补齐基线 →」',
      (p) => `你已创建项目 #${p.projectId ?? '—'}`
    )
    projectId.value = created.projectId ?? 0
    prefill.value = { ...prefill.value, active: false }
    completePhase(1)

    /* ---------- 第 2 步：用户点「冻结基线」 ---------- */
    currentPhase.value = 2
    go(`/design/projects/${projectId.value}/baseline`)
    // 先读一次预检：冻结按钮是灰的时，把「差什么」直接写进面板，
    // 同时实时盯着按钮，变亮后自动恢复引导。
    const baselinePreview = await requirementApi.preview(projectId.value).catch(() => null)
    const blockReason =
      baselinePreview && !baselinePreview.ready
        ? `「冻结基线」还是灰的：还差 ${baselinePreview.gaps.length} 项 —— ` +
          `${baselinePreview.gaps.map((g) => g.message).join('；')}。` +
          '先按页面上的「去补」补齐，按钮亮了会自动提示你。'
        : ''
    await awaitClick(
      2,
      'baseline-frozen',
      'freeze-baseline',
      '点右上角的「冻结基线」',
      '等待你点「冻结基线」',
      (p) => `你已冻结基线 ${p.snapshotNo ?? ''}`.trim(),
      blockReason
    )
    completePhase(2)

    /* ---------- 第 3 步：开轮次 → 载入示例 → 提交本批 ---------- */
    currentPhase.value = 3
    go(`/design/projects/${projectId.value}/generation`)

    // 开了轮次才能生成；没有就引导用户点页面上的「开启第 1 轮」
    const project = await requirementApi.getProject(projectId.value).catch(() => null)
    if (!project?.currentRoundId) {
      await awaitClick(
        3,
        'round-opened',
        'open-round',
        '先点「开启第 1 轮」',
        '等待你点「开启第 1 轮」',
        (p) => `你已开启第 1 轮（#${p.roundId ?? '—'}）`
      )
    }

    // 种子：自己勾选、导入 SMILES、点「载入示例」都行。
    // 这里等的是「种子准备好了」这个结果，而不是某一次按钮点击，
    // 避免用户已经自己选好、教程却还卡在「载入示例」。
    pointer.value = { key: 'load-sample', label: '选 1~3 个种子（也可以点「载入示例」）' }
    waiting.value = true
    say('选好种子后自动继续')
    const seedLog = pushLog(3, '等你选好种子（自己选或点「载入示例」）', 'doing')
    try {
      const ready = currentSeedCount()
      if (ready > 0) {
        finishLog(seedLog, `你已选好 ${ready} 个种子`)
      } else {
        const seeds = await waitEvent('seeds-ready')
        finishLog(seedLog, `你已选好 ${seeds.count ?? 1} 个种子`)
      }
    } finally {
      waiting.value = false
      pointer.value = null
    }

    const submitted = await awaitClick(
      3,
      'generation-submitted',
      'submit-generation',
      '点「提交本批」',
      '等待你点「提交本批」',
      (p) => `你已提交生成批次 #${p.runId ?? '—'}`
    )
    candidateId.value = submitted.candidateId ?? 0
    completePhase(3)

    if (!candidateId.value) {
      notice.value =
        '项目已建好、基线已冻结，但本批没有保留的候选 —— 可以留在生成页看每条被筛掉的原因。'
      result.value = {
        projectId: projectId.value,
        decisionNo: '',
        route: '',
        summary: notice.value
      }
      go(`/design/projects/${projectId.value}/generation`)
      return
    }

    /* ---------- 第 4 步：用户点「评估并冻结」 ---------- */
    currentPhase.value = 4
    go(`/design/candidates/${candidateId.value}/evaluation?projectId=${projectId.value}`)
    await awaitClick(
      4,
      'evaluation-frozen',
      'freeze-evaluation',
      '点右上角的「评估并冻结」',
      '等待你点「评估并冻结」',
      (p) => `你已冻结候选 #${candidateId.value} 的评估 ${p.freezeNo ?? ''}`.trim()
    )
    completePhase(4)

    /* ---------- 第 5 步：用户点「生成决策」 ---------- */
    currentPhase.value = 5
    go(`/design/projects/${projectId.value}/decision`)
    const decision = await awaitClick(
      5,
      'decision-created',
      'create-decision',
      '点右上角的「生成决策」',
      '等待你点「生成决策」',
      (p) =>
        `你已生成决策 ${p.decisionNo ?? ''}：选中 ${p.selected ?? 0} · 备选 ${p.backup ?? 0} · 名额 ${p.capacity ?? '—'}`
    )
    completePhase(5)

    const summary =
      `完成：项目 #${projectId.value}、候选 #${candidateId.value} 已评估冻结、` +
      `决策 ${decision.decisionNo ?? ''}（名额 ${decision.capacity ?? '—'}，选中 ${decision.selected ?? 0}，备选 ${decision.backup ?? 0}）`
    notice.value = summary
    result.value = {
      projectId: projectId.value,
      decisionNo: decision.decisionNo ?? '',
      route: `/design/projects/${projectId.value}/decision`,
      summary
    }
  } catch (e) {
    if (!aborted) {
      closeDoingLogs('这一步没有完成', 'warn')
      error.value = `${step.value || '体验'}失败：${(e as ApiError)?.message || '未知错误'}`
    }
  } finally {
    // 用户退出后可能马上开了新一轮：旧流程收尾时不能把新一轮的状态清掉
    if (token !== runToken) return
    running.value = false
    waiting.value = false
    pointer.value = null
    blocked.value = ''
    step.value = ''
  }
}

/* ------------------------------------------------------------------ */
/* 对外组合式                                                          */
/* ------------------------------------------------------------------ */

export function useOneClickDemo() {
  return {
    running,
    step,
    error,
    notice,
    logs,
    waiting,
    blocked,
    dockOpen,
    collapsed,
    currentPhase,
    finishedPhases,
    result,
    prepared,
    prefill,
    pointer,
    projectId,
    candidateId,
    openAndStart,
    quit,
    close,
    collapse,
    expand,
    setNavigator
  }
}

/* ------------------------------------------------------------------ */
/* 取数小工具                                                          */
/* ------------------------------------------------------------------ */

/** 取 EGFR；没有就用第一个靶点，并把名字一起带出来（界面要展示填了什么） */
async function pickTarget(): Promise<{ id: number; name: string }> {
  const res = await requirementApi.listTargets()
  const list = res.list ?? []
  const picked = list.find((t) => t.name === 'EGFR') ?? list[0]
  if (!picked) {
    throw new Error('靶点库里没有可用靶点，无法建项目')
  }
  return { id: picked.id, name: picked.name }
}

/** 分子形式下拉：优先小分子（当前只有小分子能做真指标计算） */
function pickModality(
  items: { code: string; name: string; id: number }[] | null
): { id: number; name: string } {
  if (!items || !items.length) return { id: 1, name: '小分子' }
  const small = items.find((i) => /SMALL|小分子/i.test(`${i.code} ${i.name}`))
  const picked = small ?? items[0]
  return { id: picked.id, name: picked.name }
}

/** 供其他页面判断是否处在体验中（暂未使用，保留给后续扩展） */
export function isDemoRunning() {
  return running.value
}
