/**
 * 新手模式 · 全局状态
 * ============================================================================
 * 纯前端能力：不调后端、断网可用（对应《新手模式设计方案》第五节）。
 *
 * 只有两个持久化事实：
 *   - `novice_mode`    ：开关状态，'1' 开 / '0' 关
 *   - `novice_decided` ：是否已经做过「首次进入」的二选一
 *
 * 其余（指南弹窗是否打开）是会话内的界面状态，刷新即回到内容页，不持久化。
 */
import { defineStore } from 'pinia'

const MODE_KEY = 'novice_mode'
const DECIDED_KEY = 'novice_decided'

function read(key: string): string | null {
  try {
    return localStorage.getItem(key)
  } catch {
    // 隐私模式下 localStorage 可能不可用：退回默认值，不影响主流程
    return null
  }
}

function write(key: string, value: string): void {
  try {
    localStorage.setItem(key, value)
  } catch {
    // 同上：存不下就不存，当前会话内仍然生效
  }
}

export const useNoviceStore = defineStore('novice', {
  state: () => {
    const mode = read(MODE_KEY)
    return {
      /** 新手模式是否开启 */
      enabled: mode === '1',
      /**
       * 是否已做过首次选择。
       * 兼容旧版：只要本地已存在开关值，就视为选过，不再弹首次窗口。
       */
      decided: read(DECIDED_KEY) === '1' || mode !== null,
      /** 「小白指南」弹窗 */
      guideOpen: false,
      /** 结尾价值卡（跑完一键体验后，在结果页浮出一次） */
      endingOpen: false
    }
  },

  getters: {
    /** 语义别名：模板里读 `novice.isNovice` 比 `enabled` 更不容易误解 */
    isNovice: (state) => state.enabled
  },

  actions: {
    /** 首次进入时的二选一；两个选项都会把 decided 置为 true */
    choose(enabled: boolean) {
      this.enabled = enabled
      this.decided = true
      write(MODE_KEY, enabled ? '1' : '0')
      write(DECIDED_KEY, '1')
    },

    /** 顶部/侧栏开关：即时生效，不刷新页面 */
    toggle() {
      this.setEnabled(!this.enabled)
    },

    setEnabled(enabled: boolean) {
      this.enabled = enabled
      write(MODE_KEY, enabled ? '1' : '0')
      // 手动拨过开关也算做过选择，避免之后再弹首次窗口
      if (!this.decided) {
        this.decided = true
        write(DECIDED_KEY, '1')
      }
    },

    openGuide() {
      this.guideOpen = true
    },

    closeGuide() {
      this.guideOpen = false
    },

    /** 展示结尾价值卡 */
    openEnding() {
      this.endingOpen = true
    },

    closeEnding() {
      this.endingOpen = false
    }
  }
})
