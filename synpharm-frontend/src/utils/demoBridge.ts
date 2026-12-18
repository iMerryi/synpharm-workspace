/**
 * 一键体验 · 页面与悬浮窗之间的事件桥
 * ============================================================================
 * 体验改成「用户点平台上的真实按钮」之后，页面完成了动作要告诉悬浮窗一声，
 * 悬浮窗才知道可以把高亮移到下一个按钮。
 *
 * 约定：页面只在**真实操作成功**后发事件；失败不發，让用户先处理页面上的报错。
 */
export const DEMO_EVENT = 'synpharm:demo'

export type DemoEventType =
  | 'project-created'
  | 'baseline-frozen'
  | 'round-opened'
  | 'seeds-ready'
  | 'generation-submitted'
  | 'evaluation-frozen'
  | 'decision-created'

export interface DemoEventPayload {
  type: DemoEventType
  projectId?: number
  candidateId?: number
  runId?: number
  roundId?: number
  decisionNo?: string
  snapshotNo?: string
  freezeNo?: string
  count?: number
  selected?: number
  backup?: number
  capacity?: number | null
}

export function emitDemoEvent(payload: DemoEventPayload) {
  window.dispatchEvent(new CustomEvent<DemoEventPayload>(DEMO_EVENT, { detail: payload }))
}

/**
 * 等某一类事件。
 * @returns 取消等待的函数（用户中途退出体验时调用）
 */
export function waitDemoEvent(
  type: DemoEventType,
  onPayload: (payload: DemoEventPayload) => void,
  onCancel?: () => void
): () => void {
  const handler = (e: Event) => {
    const payload = (e as CustomEvent<DemoEventPayload>).detail
    if (!payload || payload.type !== type) return
    window.removeEventListener(DEMO_EVENT, handler)
    onPayload(payload)
  }
  window.addEventListener(DEMO_EVENT, handler)
  return () => {
    window.removeEventListener(DEMO_EVENT, handler)
    onCancel?.()
  }
}
