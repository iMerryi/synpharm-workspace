/**
 * 新手模式 · 文案配置
 * ============================================================================
 * 按《新手模式设计方案》第五节的约定：术语表与提示文案**集中在这一个文件**，
 * 加新词只改这里，不改页面。
 *
 * 三条写作约束（验收里会逐条对照）：
 *   1. 说人话：不堆术语，一句话讲清「这是什么 / 为什么点它」
 *   2. 不越界：不提湿实验承诺、专利、临床结论
 *   3. 可复用：页面提示条、术语词典、4 步向导共用同一份文字
 */

/** 页面提示条：进任何页面，顶部一条「这一页是干嘛的」 */
export interface PageTip {
  /** 路由 name（与 router/index.ts 保持一致） */
  routeName: string
  /** 一句话说明 */
  text: string
}

export const PAGE_TIPS: PageTip[] = [
  {
    routeName: 'Projects',
    text: '先建一个「档案」，装下这次要研究的目标。后面的需求、候选、决策都挂在它下面。'
  },
  {
    routeName: 'Baseline',
    text: '定好「什么算合格」，后面每一步都用同一把尺子；锁定后不再改。'
  },
  {
    routeName: 'Generation',
    text: '从分子堆里筛一批可能的；被淘汰的也留下原因，方便回头查。'
  },
  {
    routeName: 'Evaluation',
    text: '给候选做体检：短板在哪、能往哪个方向改，都在这里看。'
  },
  {
    routeName: 'Decision',
    text: '名额有限，排好队——先做哪几个，时间和钱就花在哪。'
  },
  {
    routeName: 'Design',
    text: '在画布上手动改分子结构，改完立刻看到指标怎么变。'
  },
  {
    routeName: 'Library',
    text: '先选一把「锁」——要攻击的靶点；分子和抗体序列也在这里取。'
  },
  {
    routeName: 'EvaluationSystem',
    text: '给一个分子或一段序列，让 AI 判断它和靶点结合得怎么样。'
  },
  {
    routeName: 'EvaluationRecords',
    text: '翻以前的评价记录，比较不同分子差在哪里。'
  },
  {
    routeName: 'Visualization',
    text: '把分子的三维形状和预测结果放在一起看，判断它像不像能结合。'
  },
  {
    routeName: 'TaskDetail',
    text: '看这条任务跑到哪一步、结果放在哪。'
  },
  {
    routeName: 'ResultDetail',
    text: '看这次预测的完整数据与置信度说明。'
  },
  {
    routeName: 'Profile',
    text: '账号信息与使用情况；「小白模式」也可以在这里随时开关。'
  },
  {
    routeName: 'Glossary',
    text: '把专业词翻译成大白话，边看边查。'
  }
]

/** 取某页的提示条文案；没有配置就返回空字符串（页面不显示提示条） */
export function pageTip(routeName: string | symbol | null | undefined): string {
  if (!routeName) return ''
  return PAGE_TIPS.find((t) => t.routeName === routeName)?.text ?? ''
}

/** 页面提示条右侧的「下一步」按钮：按当前项目拼目标地址 */
export interface PageNext {
  label: string
  to: string
}

export const PAGE_NEXT: Record<string, (projectId: number | null) => PageNext | null> = {
  Projects: () => ({ label: '新建一个项目', to: '/projects?create=1' }),
  Baseline: (id) => (id ? { label: '去生成候选', to: `/design/projects/${id}/generation` } : null),
  Evaluation: (id) => (id ? { label: '去生成决策', to: `/design/projects/${id}/decision` } : null),
  Decision: (id) => (id ? { label: '回到项目列表', to: '/projects' } : null),
  Library: () => ({ label: '拿这些数据建项目', to: '/projects?create=1' }),
  EvaluationSystem: () => ({ label: '去看历史记录', to: '/evaluation/records' }),
  EvaluationRecords: () => ({ label: '去做一次评价', to: '/evaluation' })
}

/* ------------------------------------------------------------------ */
/* 术语词典                                                            */
/* ------------------------------------------------------------------ */

export interface GlossaryTerm {
  /** 稳定的键，页面用 `<TermTip term="baseline" />` 引用 */
  key: string
  /** 术语本身（页面上显示的原词） */
  term: string
  /** 大白话解释 */
  plain: string
  /** 补充一句：为什么它重要 / 用的时候注意什么 */
  why?: string
}

export const GLOSSARY: GlossaryTerm[] = [
  {
    key: 'target',
    term: '靶点',
    plain: '药物作用的对象，通常是体内一个蛋白质。',
    why: '想清楚「要打谁」，后面的筛选才有方向。'
  },
  {
    key: 'modality',
    term: '分子形式',
    plain: '你要找的药长什么样：小分子、抗体、多肽等。',
    why: '形式不同，能算的指标和能做的改动都不一样。'
  },
  {
    key: 'baseline',
    term: '基线',
    plain: '开工前写下的要求：想找什么样的药、哪些条件不能破。',
    why: '它锁定之后就只读不改，保证后面每一步都用同一把尺子。'
  },
  {
    key: 'freeze',
    term: '冻结',
    plain: '把当前要求存成一份不能再改的存档。',
    why: '冻结的这份才是生成与评估的唯一依据，改了要求要重新冻结。'
  },
  {
    key: 'constraint',
    term: '约束',
    plain: '一条硬性或柔性的条件，比如分子量必须在 150~600 之间。',
    why: '硬约束破了就直接淘汰，柔约束只在打分时扣分。'
  },
  {
    key: 'hard-rule',
    term: '硬约束',
    plain: '不能破的条件，破了这个候选就出局。',
    why: '至少要有一条硬约束，基线才能冻结。'
  },
  {
    key: 'candidate',
    term: '候选',
    plain: 'AI 筛出来的一批「可能合适」的分子，还没定论。',
    why: '每个候选都保留了被留下或被淘汰的原因，可以回查。'
  },
  {
    key: 'generation',
    term: '候选生成',
    plain: '按基线要求跑一批候选出来。',
    why: '这一步是筛选，不是凭空造新结构。'
  },
  {
    key: 'round',
    term: '轮次',
    plain: '一次完整的「生成 → 评估」循环，第二轮可以在第一轮基础上继续。',
    why: '换轮次不会覆盖上一轮的数据。'
  },
  {
    key: 'funnel',
    term: '漏斗',
    plain: '候选从多到少的逐级筛选过程，每一级都写清筛掉了多少、为什么。',
    why: '看不懂结果时先看漏斗，能定位卡在哪一级。'
  },
  {
    key: 'metric',
    term: '指标',
    plain: '给分子打分的各个维度，比如分子量、类药性、结合可能性。',
    why: '每个指标有自己的方向和权重，综合得分是把它们按权重加起来。'
  },
  {
    key: 'composite',
    term: '综合得分',
    plain: '把所有指标按权重折算成一个总分，便于排序。',
    why: '总分高不代表每一项都好，点开明细看单项。'
  },
  {
    key: 'qed',
    term: 'QED',
    plain: '一个 0~1 的类药性打分，越接近 1 越像「能做成药」的分子。',
    why: '它是综合得分的主项之一。'
  },
  {
    key: 'sa-score',
    term: '合成可及性',
    plain: '这个分子好不好做出来，1 分最容易、10 分最难。',
    why: '太难的分子即使指标好，也未必值得继续投入。'
  },
  {
    key: 'pains',
    term: 'PAINS',
    plain: '一类「看起来能起作用但多半是假阳性」的结构片段。',
    why: '命中越多越可疑，会直接拉低得分。'
  },
  {
    key: 'dti',
    term: 'DTI',
    plain: '药物和靶点会不会结合、结合得有多可信。',
    why: '这是评价体系里最核心的一类判断。'
  },
  {
    key: 'ppi',
    term: 'PPI',
    plain: '两个蛋白质之间会不会互相作用。',
    why: '用于判断这条通路是否成立。'
  },
  {
    key: 'ddi',
    term: 'DDI',
    plain: '两种药同时吃会不会互相干扰。',
    why: '平台只覆盖已知范围内的药物，超出范围的会明确说明算不了。'
  },
  {
    key: 'confidence',
    term: '置信度',
    plain: '模型对这次判断有多有把握，一般 0~1，越高越可信。',
    why: '低置信度不等于错，但需要更多证据支撑。'
  },
  {
    key: 'affinity',
    term: '亲和力',
    plain: '药物和靶点结合得紧不紧。',
    why: '数值方向各家不同，平台统一按「越负越紧」展示。'
  },
  {
    key: 'pocket',
    term: '口袋',
    plain: '靶点蛋白表面一块凹进去的区域，药物通常结合在这里。',
    why: '看口袋比看整个蛋白更直观。'
  },
  {
    key: 'binding-pocket',
    term: '结合口袋',
    plain: '药物实际贴上去的那块区域。',
    why: '同一个靶点可能有多个口袋，要看清楚是哪一个。'
  },
  {
    key: 'smiles',
    term: 'SMILES',
    plain: '用一行字符表示分子结构的方式，例如 CC(=O)Oc1ccccc1C(=O)O。',
    why: '粘错一个字符就是另一个分子，粘贴后建议核对结构图。'
  },
  {
    key: 'inchikey',
    term: 'InChIKey',
    plain: '分子的「身份证号」，同样的结构永远得到同一个号码。',
    why: '平台靠它去重，避免同一个分子被算两次。'
  },
  {
    key: 'sequence',
    term: '序列',
    plain: '蛋白质由一串氨基酸组成，这串字母就是它的序列。',
    why: '序列太长或太短都可能算不了，平台会提示范围。'
  },
  {
    key: 'decision',
    term: '决策',
    plain: '把证据摆在一起，按规则排除、排序、挑出重点候选。',
    why: '决策只认已经评估冻结的候选，没评估过的不会进排名。'
  },
  {
    key: 'veto',
    term: '否决',
    plain: '触发某条规则时直接排除这个候选。',
    why: '每条否决都会写明是哪条规则、为什么触发。'
  },
  {
    key: 'quota',
    term: '名额',
    plain: '这一步最多能带几个候选进入下一步。',
    why: '名额有限时，排名靠前的先入选，其余进备选。'
  },
  {
    key: 'backup',
    term: '备选',
    plain: '排名够但名额不够时留下来的候选。',
    why: '前面的候选被放弃时，备选可以补上。'
  },
  {
    key: 'fingerprint',
    term: '回放指纹',
    plain: '一次决策的「存档码」，用它能把这次决策原样重演一遍。',
    why: '用于复核结论是否被改过。'
  },
  {
    key: 'evidence',
    term: '证据',
    plain: '支撑某个结论的数据与来源。',
    why: '结论要能指回证据，才经得起追问。'
  },
  {
    key: 'engine',
    term: '引擎',
    plain: '真正做计算的 AI 模型服务。',
    why: '引擎没接通时，页面会明确标出「未启用」，而不是给出假结果。'
  },
  {
    key: 'dataset',
    term: '数据集',
    plain: '一批同类的数据，比如一批靶点、一批分子。',
    why: '公共数据集由平台维护，私有数据集属于你自己。'
  },
  {
    key: 'grant',
    term: '授权',
    plain: '允许某个用户使用某个私有数据集。',
    why: '没授权的数据集不会出现在别人的列表里。'
  }
]

/** 按 key 或术语原文查一条 */
export function findTerm(keyOrTerm: string): GlossaryTerm | undefined {
  return GLOSSARY.find((t) => t.key === keyOrTerm || t.term === keyOrTerm)
}

/* ------------------------------------------------------------------ */
/* 一键体验 · 4 步向导                                                  */
/* ------------------------------------------------------------------ */

export interface DemoStep {
  /** 序号，从 1 开始 */
  no: number
  /** 界面上会发生什么 */
  action: string
  /** 气泡里说的话（给完全不懂的人听） */
  bubble: string
}

export const DEMO_STEPS: DemoStep[] = [
  {
    no: 1,
    action: '建一个体验项目',
    bubble: '项目信息已经替你填好，点页面下方的「创建并去补齐基线 →」。'
  },
  {
    no: 2,
    action: '冻结基线',
    bubble: '点右上角「冻结基线」，把这次的要求锁定成一份只读快照。'
  },
  {
    no: 3,
    action: '生成一批候选',
    bubble: '选 1~3 个种子（点「载入示例」也行），再点「提交本批」。'
  },
  {
    no: 4,
    action: '评估并冻结候选',
    bubble: '点右上角「评估并冻结」——决策只认冻结过的候选。'
  },
  {
    no: 5,
    action: '生成决策',
    bubble: '点右上角「生成决策」，看名额、入选与备选。'
  }
]

/* ------------------------------------------------------------------ */
/* 首次进入弹窗 / 新手指南                                              */
/* ------------------------------------------------------------------ */

export const NOVELTY_INTRO = {
  title: '新药研发，第一步不是做实验',
  desc:
    '而是从成千上万个分子里，挑出少数值得试的。\n\n' +
    '这个平台把「成千上万」缩小到「几十个」，并且告诉你：为什么是这几个。',
  novice: '开启小白模式，边看边讲（推荐）',
  pro: '不用，直接进系统'
}

/** 结尾价值卡：4 步跑完后出现，把「刚才的操作」翻译成「现实价值」 */
export const ENDING_TEXT = {
  title: '你刚刚完成了一次完整的早期筛选',
  path: '锁 → 标准 → 捞针 → 体检 → 取舍',
  items: [
    '原本要人工翻很久的分子，先被缩小到少数几个。',
    '每个「淘汰」和「保留」都有理由，能被复核。',
    '实验资源优先投向更值得的候选。'
  ],
  note: '平台不替代实验，也不保证成药。它做的是：把范围缩小，把依据留下。'
}

export const GUIDE_SECTIONS: Array<{ title: string; items: string[] }> = [
  {
    title: '这是什么平台',
    items: [
      '一句话：给一个靶点，帮你从一大堆候选分子里筛出值得继续研究的几个。',
      '它做的是「在大海里捞针」——先把范围缩小，再由人来判断。'
    ]
  },
  {
    title: '三条主线怎么用',
    items: [
      '药物设计：建项目 → 写要求 → 筛候选 → 打分改分子 → 排优先级。',
      '评价工作台：直接给一个分子或一段序列，让 AI 判断结合可能性。',
      '资料库与 3D：公共数据随取随用，三维结构帮助判断。'
    ]
  },
  {
    title: '四个词先认识',
    items: [
      '靶点：药物要作用的那个蛋白质。',
      '基线：开工前写下的要求，锁定后不再变。',
      '候选：AI 筛出来、还没定论的分子。',
      '决策：把证据排好队，挑出重点的几个。'
    ]
  }
]
