/**
 * 浮动面板拖拽
 * ============================================================================
 * 「小白指南」与「一键体验」两个悬浮窗共用：按住标题栏拖动、限制在视口内。
 * 这里只管位置，不管样式与内容。
 */
import { computed, ref } from 'vue'

export function useFloatingPanel() {
  const pos = ref<{ x: number; y: number } | null>(null)

  /** 拖过之后用 left/top 定位；没拖过就交给组件自己的默认角落 */
  const posStyle = computed(() =>
    pos.value
      ? { left: `${pos.value.x}px`, top: `${pos.value.y}px`, right: 'auto', bottom: 'auto' }
      : {}
  )

  function moveTo(root: HTMLElement, ev: PointerEvent, offsetX: number, offsetY: number) {
    const maxX = Math.max(8, window.innerWidth - root.offsetWidth - 8)
    const maxY = Math.max(8, window.innerHeight - root.offsetHeight - 8)
    pos.value = {
      x: Math.min(Math.max(8, ev.clientX - offsetX), maxX),
      y: Math.min(Math.max(8, ev.clientY - offsetY), maxY)
    }
  }

  /** 绑在标题栏的 pointerdown 上；标题栏里的按钮不参与拖动 */
  function beginDrag(e: PointerEvent) {
    if ((e.target as HTMLElement).closest('button')) return

    const root = e.currentTarget as HTMLElement
    const rect = root.getBoundingClientRect()
    const offsetX = e.clientX - rect.left
    const offsetY = e.clientY - rect.top
    pos.value = { x: rect.left, y: rect.top }

    const move = (ev: PointerEvent) => moveTo(root, ev, offsetX, offsetY)
    const stop = () => {
      window.removeEventListener('pointermove', move)
      window.removeEventListener('pointerup', stop)
      window.removeEventListener('pointercancel', stop)
    }
    window.addEventListener('pointermove', move)
    window.addEventListener('pointerup', stop)
    window.addEventListener('pointercancel', stop)
    e.preventDefault()
  }

  /** 形态切换（展开 ↔ 收起）后尺寸变化大，回到默认位置 */
  function resetPos() {
    pos.value = null
  }

  return { posStyle, beginDrag, moveTo, resetPos }
}
