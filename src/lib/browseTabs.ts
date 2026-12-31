// 網頁模式的分頁（R178）。不依賴 DOM，方便測試。
import { HOME_URL, isHttpUrl } from './addressBar'

export const MAX_TABS = 20

export interface BrowseTab {
  id: number
  /** 目前的網址；重開程式後還原用 */
  url: string
  title: string
  /** 載入後從這個秒數播放影片（R184）；不保存 */
  start?: number
}

export interface BrowseTabs {
  tabs: BrowseTab[]
  /** 目前分頁的 id */
  active: number
}

/** 設定檔裡的分頁；active 是位置 */
export interface SavedTabs {
  tabs: { url: string; title: string }[]
  active: number
}

let lastId = 0
const createTab = (url: string, title = ''): BrowseTab => ({ id: ++lastId, url, title })

/** 新增分頁；after 是接在哪個分頁右邊，沒有時放最後。超過上限時回傳 null */
export function openTab(
  s: BrowseTabs,
  url: string,
  { after, background = false, start }: { after?: number; background?: boolean; start?: number } = {}
): BrowseTabs | null {
  if (s.tabs.length >= MAX_TABS) return null
  const tab = { ...createTab(url), start }
  const at = s.tabs.findIndex((t) => t.id === after)
  const tabs = [...s.tabs]
  tabs.splice(at < 0 ? tabs.length : at + 1, 0, tab)
  return { tabs, active: background ? s.active : tab.id }
}

/** 關閉分頁：關掉目前的分頁時換到右邊那個，沒有時換左邊；關掉最後一個時留下一個首頁 */
export function closeTab(s: BrowseTabs, id: number): BrowseTabs {
  const i = s.tabs.findIndex((t) => t.id === id)
  if (i < 0) return s
  const tabs = s.tabs.filter((t) => t.id !== id)
  if (tabs.length === 0) return newBrowseTabs()
  return { tabs, active: s.active === id ? tabs[Math.min(i, tabs.length - 1)].id : s.active }
}

export function cycleTab(s: BrowseTabs, step: 1 | -1): BrowseTabs {
  const i = s.tabs.findIndex((t) => t.id === s.active)
  return { ...s, active: s.tabs[(i + step + s.tabs.length) % s.tabs.length].id }
}

export function updateTab(s: BrowseTabs, id: number, patch: Partial<Omit<BrowseTab, 'id'>>): BrowseTabs {
  const t = s.tabs.find((x) => x.id === id)
  if (!t || Object.entries(patch).every(([k, v]) => t[k as 'url'] === v)) return s
  return { ...s, tabs: s.tabs.map((x) => (x.id === id ? { ...x, ...patch } : x)) }
}

export const newBrowseTabs = (): BrowseTabs => {
  const tab = createTab(HOME_URL)
  return { tabs: [tab], active: tab.id }
}

export const DEFAULT_TABS: SavedTabs = { tabs: [{ url: HOME_URL, title: '' }], active: 0 }

export function normalizeTabs(raw: unknown): SavedTabs {
  const obj = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>
  const list: unknown[] = Array.isArray(obj.tabs) ? obj.tabs : []
  const savedActive = Number.isInteger(obj.active) ? (obj.active as number) : 0
  const tabs: SavedTabs['tabs'] = []
  /** 去掉不合法的分頁後，原本目前的分頁移到哪裡 */
  let active = 0
  list.forEach((t, i) => {
    const { url, title } = (typeof t === 'object' && t !== null ? t : {}) as Record<string, unknown>
    if (!isHttpUrl(url) || tabs.length >= MAX_TABS) return
    if (i <= savedActive) active = tabs.length
    tabs.push({ url, title: typeof title === 'string' ? title.slice(0, 300) : '' })
  })
  if (tabs.length === 0) return { ...DEFAULT_TABS }
  return { tabs, active }
}

export function restoreTabs(saved: SavedTabs): BrowseTabs {
  const tabs = saved.tabs.map((t) => createTab(t.url, t.title))
  return { tabs, active: tabs[saved.active].id }
}

export const saveTabs = (s: BrowseTabs): SavedTabs => ({
  tabs: s.tabs.map(({ url, title }) => ({ url, title })),
  active: Math.max(0, s.tabs.findIndex((t) => t.id === s.active))
})

/** 網頁操作後這麼久以內要開的新視窗才開成分頁（R178 AC-3b） */
export const POPUP_GESTURE_MS = 1000
/** 每次操作（按下到放開）最多開一個新分頁 */
export function createPopupGate() {
  let at = -Infinity
  let used = false
  return {
    /** 按下滑鼠或按鍵：新的一次操作 */
    press: (now: number) => {
      at = now
      used = false
    },
    /** 放開：同一次操作；按住很久才放開時，從放開起重新計時 */
    release: (now: number) => {
      if (!used) at = now
    },
    allow: (now: number) => {
      const ok = now - at <= POPUP_GESTURE_MS
      at = -Infinity
      if (ok) used = true
      return ok
    }
  }
}
