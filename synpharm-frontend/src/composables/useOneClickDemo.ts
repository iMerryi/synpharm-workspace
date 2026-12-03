/**
 * 一键体验 · 把「建项目 → 冻结基线 → 跑候选 → 出决策」串成一条可复用的流程
 * ============================================================================
 * 原来这段逻辑写在 `views/Projects.vue` 的 `runDemo()` 里，只能由项目列表页的按钮触发。
 * 新手模式的 4 步向导也要跑同一条流程，所以抽到这里：
 *   - 项目列表页：一个按钮跑完，不暂停
 *   - 新手指南：每完成一步停一下，由 `onPhaseDone` 等用户点「继续」
 *
 * 不新增任何后端端点：用到的能力后端本来就有（`Projects.vue` 原注释同样强调这一点）。
 */
import { ref } from 'vue'
import { requirementApi } from '@/api/requirement'
import { generationApi } from '@/api/generation'
import { evaluationApi, editApi } from '@/api/evaluation'
import { manualCandidateApi } from '@/api/candidate'
import { decisionApi } from '@/api/decision'
import { DEMO_STEPS } from '@/data/novice'
import type { ApiError } from '@/utils/request'

export interface DemoPhaseInfo {
  /** 1~4，与 DEMO_STEPS.no 一致 */
  no: number
  action: string
  bubble: string
}

export interface DemoRunHooks {
  /** 细粒度进度（如「④ 冻结基线…」），用于按钮上的动态文案 */
  onStep?: (text: string) => void
  /** 某一阶段开始 */
  onPhase?: (phase: DemoPhaseInfo) => void
  /** 某一阶段完成；返回 Promise 时流程会等它 resolve 再继续（向导的「停下来讲人话」） */
  onPhaseDone?: (phase: DemoPhaseInfo) => Promise<void> | void
}

export interface DemoRunResult {
  projectId: number
  /** 决策编号；候选全被筛掉等情况下为空 */
  decisionNo: string
  /** 结束后应跳转的地址；没有决策则空 */
  route: string
  /** 给人看的一句话总结 */
  summary: string
}

function phase(no: number): DemoPhaseInfo {
  const step = DEMO_STEPS.find((s) => s.no === no) ?? DEMO_STEPS[0]
  return { no: step.no, action: step.action, bubble: step.bubble }
}

export function useOneClickDemo() {
  const running = ref(false)
  const step = ref('')
  const error = ref('')
  const notice = ref('')

  function reset() {
    step.value = ''
    error.value = ''
    notice.value = ''
  }

  async function run(hooks: DemoRunHooks = {}): Promise<DemoRunResult | null> {
    if (running.value) return null
    running.value = true
    reset()

    const stamp = new Date().toTimeString().slice(0, 8).replace(/:/g, '')
    const say = (text: string) => {
      step.value = text
      hooks.onStep?.(text)
    }

    try {
      /* ---------- 第 1 步：建项目 ---------- */
      hooks.onPhase?.(phase(1))
      say('① 查靶点…')
      const modalities = await requirementApi.listLibrary('MODALITY').catch(() => null)
      const modalityId = pickModality(modalities?.list ?? null)
      const targetId = await pickTarget()

      say('② 建项目…')
      const created = await requirementApi.createProject({
        name: `演示项目 ${stamp}`,
        modalityId,
        moaCode: 'INHIBITOR',
        minCandidates: 3,
        quotaGpuHours: 48,
        quotaWetLab: 8,
        targets: [{ targetId, role: 'WILD_TYPE', isPrimary: true }],
        constraintRules: [
          {
            ruleType: 'NUMERIC_RANGE',
            severity: 'HARD',
            params: { field: 'MolWt', min: 150, max: 600 },
            weight: 10,
            humanReadable: 'MW 150~600'
          }
        ]
      })
      const projectId = created.id

      say('③ 补齐指标…')
      await requirementApi.initMetricsFromModality(projectId)
      await hooks.onPhaseDone?.(phase(1))

      /* ---------- 第 2 步：冻结基线 ---------- */
      hooks.onPhase?.(phase(2))
      say('④ 冻结基线…')
      const preview = await requirementApi.preview(projectId)
      if (!preview.ready) {
        error.value = `基线不完整，无法冻结：${preview.gaps.map((g) => g.message).join('；')}`
        return null
      }
      await requirementApi.freeze(projectId, preview.contentHash)

      say('⑤ 开轮次…')
      await requirementApi.openRound(projectId, 'demo')
      await hooks.onPhaseDone?.(phase(2))

      /* ---------- 第 3 步：跑候选 ---------- */
      hooks.onPhase?.(phase(3))
      say('⑥ 生成候选…')
      const runInfo = await generationApi.submit(projectId, {
        seeds: [
          { ref: 'IBU', smiles: 'CC(C)Cc1ccc(cc1)C(C)C(O)=O' },
          { ref: 'ASP', smiles: 'CC(=O)Oc1ccccc1C(=O)O' }
        ],
        seed: 42,
        idempotencyKey: `demo-${projectId}`
      })

      if (!runInfo.id) {
        error.value = '生成批次没有返回 id'
        return null
      }

      say('⑦ 评估冻结…')
      const logs = await generationApi.candidateLogs(runInfo.id, 'S7_QUOTA', 'KEPT')
      const candidateId = logs.find((l) => l.candidateId)?.candidateId
      if (!candidateId) {
        notice.value = '项目已建好且基线已冻结，但本批候选全部被筛掉 —— 可到生成页看筛除原因'
        await hooks.onPhaseDone?.(phase(3))
        return {
          projectId,
          decisionNo: '',
          route: '',
          summary: notice.value
        }
      }

      // 决策只认「已评估冻结」的候选，且至少两个才有排名与备选
      const keptIds = Array.from(new Set(logs.map((l) => l.candidateId).filter(Boolean))) as number[]
      let frozen = 0
      for (const id of keptIds) {
        try {
          await evaluationApi.freeze(id)
          frozen++
        } catch {
          // 单个候选冻结失败不该让整条演示中断
        }
      }
      if (!frozen) await evaluationApi.freeze(candidateId)

      say('⑧ 画布演示：建候选 + 派生一版…')
      let canvasCandidateId = 0
      let versionCandidateId = 0
      try {
        const canvas = await manualCandidateApi.create(projectId, 'CC(=O)Oc1ccccc1C(=O)O', '画布·阿司匹林')
        canvasCandidateId = canvas.candidateId
        await evaluationApi.freeze(canvasCandidateId)
        const version = await manualCandidateApi.createVersion(
          canvasCandidateId,
          'CC(=O)Oc1ccc(cc1)C(=O)O',
          '乙酰氧基从邻位挪到对位（演示写回）',
          'C4'
        )
        versionCandidateId = version.candidateId
        await evaluationApi.freeze(versionCandidateId)
      } catch (e) {
        // 引擎不可用时不该让整条演示失败：前面几步已经产生了可看的数据
        notice.value = `画布演示跳过（${(e as ApiError)?.message || '引擎不可用'}）；`
      }

      say('⑨ 缺口诊断…')
      const gaps = await editApi.diagnose(versionCandidateId || canvasCandidateId || candidateId)
      await hooks.onPhaseDone?.(phase(3))

      /* ---------- 第 4 步：生成决策 ---------- */
      hooks.onPhase?.(phase(4))
      say('⑩ 生成决策…')
      const decision = await decisionApi.create(projectId, { decisionNote: '一键体验生成的决策' })
      await hooks.onPhaseDone?.(phase(4))

      const summary =
        (notice.value || '') +
        `完成：项目 #${projectId}、冻结 ${frozen} 个生成候选` +
        (versionCandidateId ? ` + 画布候选 #${canvasCandidateId} → 派生 v2 #${versionCandidateId}` : '') +
        `、诊断 ${gaps.gaps.length} 项可修缺口、决策 ${decision.decisionNo}（名额 ${decision.capacity ?? '—'}，` +
        `选中 ${decision.selectedCount}，备选 ${decision.backupCount}）`
      notice.value = summary

      return {
        projectId,
        decisionNo: decision.decisionNo ?? '',
        route: `/design/projects/${projectId}/decision`,
        summary
      }
    } catch (e) {
      error.value = `${step.value}失败：${(e as ApiError)?.message || '未知错误'}`
      return null
    } finally {
      running.value = false
      step.value = ''
    }
  }

  return { running, step, error, notice, run, reset }
}

/** 取 EGFR；没有就用第一个靶点。靶点是项目必填项 */
async function pickTarget(): Promise<number> {
  const res = await requirementApi.listTargets()
  const list = res.list ?? []
  const picked = list.find((t) => t.name === 'EGFR') ?? list[0]
  if (!picked) {
    throw new Error('靶点库里没有可用靶点，无法建项目')
  }
  return picked.id
}

/** 分子形式下拉：优先小分子（当前只有小分子能做真指标计算） */
function pickModality(items: { code: string; name: string; id: number }[] | null): number {
  if (!items || !items.length) return 1
  const small = items.find((i) => /SMALL|小分子/i.test(`${i.code} ${i.name}`))
  return (small ?? items[0]).id
}
