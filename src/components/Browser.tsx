// 網頁模式（R177–R180）：標籤列、網址列與分頁
import { useEffect, useRef, useState } from 'react'
import type { WinState } from '../../electron/preload'
import { HOME_URL, resolveAddress } from '../lib/addressBar'
import { closeTab, cycleTab, MAX_TABS, openTab, updateTab, type BrowseTabs } from '../lib/browseTabs'
import { youtubePageUrl, youtubeVideoId } from '../lib/links'
import type { Progress } from '../lib/progress'
import { samePage, type ResumePoint, type WebOrigin } from '../lib/webOrigin'
import { siteOf } from '../lib/tracking'
import type { BrowseAction } from '../lib/shortcuts'
import { BrowserTab, type TabHandle, type TabState } from './BrowserTab'
import { ModeSwitch } from './Toolbar'
import {
  BackIcon,
  CloseIcon,
  ExitFullscreenIcon,
  ForwardIcon,
  FullscreenIcon,
  GearIcon,
  HomeIcon,
  MinimizeIcon,
  PlusIcon,
  RefreshIcon,
  ShieldIcon
} from './icons'

/** 從格子回到網頁（R184）；n 改變時執行一次 */
export interface WebReturn {
  n: number
  origin: WebOrigin
  at: ResumePoint
}

interface Props {
  returnTo: WebReturn | null
  /** 正在網頁模式；false 時保留網頁但不顯示 */
  shown: boolean
  win: WinState
  state: BrowseTabs
  onState(fn: (s: BrowseTabs) => BrowseTabs): void
  onCells(): void
  /** 用格子開啟；progress 是網頁上的進度，從連結開啟時為 null */
  onOpenInCell(url: string, progress: Progress | null, web: WebOrigin): void
  shieldOff: string[]
  /** 關閉或恢復一個網站的阻擋；套用後才完成 */
  onShield(site: string): Promise<void>
  toast: string | null
  onToast(message: string): void
  onOpenSettings(): void
  /** 設定視窗開著：快捷鍵不作用（R96） */
  shortcutsOff: boolean
}

const EMPTY: Omit<TabState, 'url' | 'title'> = { loading: false, back: false, forward: false, video: false, error: null }

export function Browser(props: Props) {
  const { shown, win, state, toast } = props
  const handles = useRef(new Map<number, TabHandle>())
  /** 分頁的即時狀態，不保存 */
  const [live, setLive] = useState<Record<number, typeof EMPTY>>({})
  /** 重開程式後還原、還沒切過去的分頁：切過去才載入（AC-3c） */
  const [asleep, setAsleep] = useState<ReadonlySet<number>>(
    () => new Set(state.tabs.flatMap((t) => (t.id === state.active ? [] : [t.id])))
  )
  /** 網址列正在編輯的文字；沒有在編輯時為 null，顯示目前的網址 */
  const [draft, setDraft] = useState<string | null>(null)
  /** 網頁裡的影片正在全螢幕的分頁（AC-3e） */
  const [fullscreenTab, setFullscreenTab] = useState<number | null>(null)
  const fullscreenRef = useRef(fullscreenTab)
  fullscreenRef.current = fullscreenTab
  const addressRef = useRef<HTMLInputElement>(null)
  const stateRef = useRef(state)
  stateRef.current = state

  const tab = state.tabs.find((t) => t.id === state.active) ?? state.tabs[0]
  const now = live[tab.id] ?? EMPTY
  const site = siteOf(tab.url)
  const shieldOn = !site || !props.shieldOff.includes(site)
  const active = () => handles.current.get(stateRef.current.active)

  useEffect(() => {
    setAsleep((prev) => (prev.has(state.active) ? new Set([...prev].filter((id) => id !== state.active)) : prev))
    document.querySelector('.browser-tab.active')?.scrollIntoView({ inline: 'nearest', block: 'nearest' })
    setDraft(null)
  }, [state.active])

  /** 離開影片全螢幕：由網頁自己離開，視窗才會回到原本的狀態；網頁沒有回應時直接離開視窗全螢幕 */
  const leaveFullscreen = async () => {
    const id = fullscreenRef.current
    if (id === null) return
    fullscreenRef.current = null
    setFullscreenTab(null)
    if (!(await handles.current.get(id)?.exitFullscreen())) window.multiview.exitFullscreen()
  }
  // 切到其他分頁或格子時離開
  useEffect(() => {
    if (!shown || fullscreenRef.current !== state.active) void leaveFullscreen()
  }, [shown, state.active])
  // 用 F11 離開視窗全螢幕時，影片也一起離開
  useEffect(() => {
    if (!win.fullscreen) void leaveFullscreen()
  }, [win.fullscreen])

  const focusAddress = () => {
    addressRef.current?.focus()
    addressRef.current?.select()
  }
  const add = (url: string, opts?: { after?: number; background?: boolean; start?: number }) => {
    if (stateRef.current.tabs.length >= MAX_TABS) {
      props.onToast(`分頁最多 ${MAX_TABS} 個，請先關閉一些`)
      return
    }
    props.onState((s) => openTab(s, url, opts) ?? s)
  }
  const newTab = () => {
    add(HOME_URL)
    setTimeout(focusAddress, 0)
  }
  const close = async (id: number) => {
    // 關掉後就不能請網頁離開全螢幕，所以先離開
    if (fullscreenRef.current === id) await leaveFullscreen()
    props.onState((s) => closeTab(s, id))
    setLive(({ [id]: _, ...rest }) => rest)
  }
  const openInCell = () => {
    const h = active()
    props.onOpenInCell(tab.url, h?.getProgress() ?? null, { tab: tab.id, page: tab.url, onPage: true })
  }
  const toggleShield = () => {
    if (site) void props.onShield(site).then(() => active()?.reload())
  }

  const run = (action: BrowseAction) => {
    if (action === 'new') newTab()
    else if (action === 'close') void close(stateRef.current.active)
    else if (action === 'next' || action === 'prev') props.onState((s) => cycleTab(s, action === 'next' ? 1 : -1))
    else if (action === 'address') focusAddress()
    else active()?.[action]()
  }
  const latest = useRef({ run, add, onOpenInCell: props.onOpenInCell, shortcutsOff: props.shortcutsOff })
  latest.current = { run, add, onOpenInCell: props.onOpenInCell, shortcutsOff: props.shortcutsOff }
  useEffect(
    () =>
      window.multiview.onBrowse((e) => {
        if (e.type === 'key') {
          if (!latest.current.shortcutsOff) latest.current.run(e.action)
        } else {
          const opener = [...handles.current].find(([, h]) => h.webContentsId() === e.opener)?.[0]
          if (e.type === 'cell') {
            const { tabs, active: current } = stateRef.current
            const from = tabs.find((t) => t.id === (opener ?? current)) ?? tabs[0]
            latest.current.onOpenInCell(e.url, null, { tab: from.id, page: from.url, onPage: false })
          } else latest.current.add(e.url, { after: opener, background: e.background })
        }
      }),
    []
  )

  // 從格子回到網頁（R184）：分頁還在同一頁就切過去接續播放，否則用新分頁開啟。
  // 這個 effect 在各分頁解除暫停（BrowserTab 的 held）之後才執行
  const returnTo = props.returnTo
  useEffect(() => {
    if (!returnTo) return
    const { origin, at } = returnTo
    const from = stateRef.current.tabs.find((t) => t.id === origin.tab)
    if (from && samePage(from.url, origin.page)) {
      props.onState((s) => ({ ...s, active: from.id }))
      if (origin.onPage) handles.current.get(from.id)?.resume(at)
      return
    }
    const video = origin.onPage ? youtubeVideoId(origin.page) : null
    if (video) add(youtubePageUrl(video, at.seconds ?? 0), { after: from?.id })
    else add(origin.page, { after: from?.id, start: origin.onPage ? (at.seconds ?? undefined) : undefined })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [returnTo?.n])

  const submit = () => {
    const url = resolveAddress(draft ?? tab.url)
    if (!url) return
    setDraft(null)
    addressRef.current?.blur()
    active()?.navigate(url)
    active()?.focus()
  }

  const canOpen = now.video || youtubeVideoId(tab.url) !== null
  return (
    <div className={`browser ${fullscreenTab === tab.id ? 'html-fullscreen' : ''}`} style={{ visibility: shown ? 'visible' : 'hidden' }}>
      <div className="browser-tabs">
        <ModeSwitch mode="web" onMode={props.onCells} />
        <div className="tab-list" role="tablist">
          {state.tabs.map((t) => (
            <div
              key={t.id}
              role="tab"
              aria-selected={t.id === tab.id}
              className={`browser-tab ${t.id === tab.id ? 'active' : ''}`}
              title={t.title || t.url}
              onClick={() => props.onState((s) => ({ ...s, active: t.id }))}
              // 按滑鼠中鍵關閉
              onAuxClick={(e) => e.button === 1 && void close(t.id)}
            >
              <span className="browser-tab-title">{t.title || siteOf(t.url) || t.url}</span>
              <button
                aria-label="關閉分頁"
                title="關閉分頁（Ctrl+W）"
                onClick={(e) => {
                  e.stopPropagation()
                  void close(t.id)
                }}
              >
                <CloseIcon size={10} />
              </button>
            </div>
          ))}
        </div>
        <button className="tb-btn" title="新分頁（Ctrl+T）" aria-label="新分頁" onClick={newTab}>
          <PlusIcon />
        </button>
        <div className="browser-drag" />
        <button
          className="tb-btn"
          title={win.fullscreen ? '離開全螢幕 (F11)' : '全螢幕 (F11)'}
          aria-label={win.fullscreen ? '離開全螢幕' : '全螢幕'}
          onClick={window.multiview.toggleFullscreen}
        >
          {win.fullscreen ? <ExitFullscreenIcon /> : <FullscreenIcon />}
        </button>
        <button className="tb-btn" title="設定" aria-label="設定" onClick={props.onOpenSettings}>
          <GearIcon />
        </button>
        <div className="win-controls">
          <button className="win-btn" title="最小化" aria-label="最小化" onClick={window.multiview.minimize}>
            <MinimizeIcon />
          </button>
          <button className="win-btn close" title="關閉" aria-label="關閉" onClick={window.multiview.close}>
            <CloseIcon />
          </button>
        </div>
      </div>
      <div className="browser-bar">
        <button className="tb-btn" title="上一頁（Alt+←）" aria-label="上一頁" disabled={!now.back} onClick={() => run('back')}>
          <BackIcon />
        </button>
        <button className="tb-btn" title="下一頁（Alt+→）" aria-label="下一頁" disabled={!now.forward} onClick={() => run('forward')}>
          <ForwardIcon />
        </button>
        <button
          className="tb-btn"
          title={now.loading ? '停止載入' : '重新整理（Ctrl+R）'}
          aria-label={now.loading ? '停止載入' : '重新整理'}
          onClick={() => (now.loading ? active()?.stop() : run('reload'))}
        >
          {now.loading ? <CloseIcon /> : <RefreshIcon />}
        </button>
        <button className="tb-btn" title="首頁" aria-label="首頁" onClick={() => active()?.navigate(HOME_URL)}>
          <HomeIcon />
        </button>
        <button
          className={`tb-btn browser-shield ${shieldOn ? 'active' : ''}`}
          disabled={!site}
          aria-pressed={shieldOn}
          aria-label="阻擋廣告與追蹤器"
          title={
            shieldOn
              ? `正在阻擋廣告、追蹤器與第三方 cookie。${site ?? ''} 顯示不正常時，按一下關閉這個網站的阻擋`
              : `${site} 的阻擋已關閉，按一下恢復`
          }
          onClick={toggleShield}
        >
          <ShieldIcon off={!shieldOn} />
        </button>
        <input
          ref={addressRef}
          className="url-input browser-address"
          aria-label="網址或搜尋"
          placeholder="輸入網址，或用 DuckDuckGo 搜尋"
          spellCheck={false}
          value={draft ?? tab.url}
          onFocus={(e) => e.currentTarget.select()}
          onChange={(e) => setDraft(e.target.value)}
          onBlur={() => setDraft(null)}
          onKeyDown={(e) => {
            // 注音等輸入法選字時的 Enter 不送出
            if (e.nativeEvent.isComposing) return
            if (e.key === 'Enter') submit()
            else if (e.key === 'Escape') {
              setDraft(null)
              e.currentTarget.blur()
            }
          }}
        />
        {canOpen && (
          <button className="browser-open-cell" title="在格子裡播放這部影片" onClick={openInCell}>
            用格子開啟
          </button>
        )}
      </div>
      <div className="browser-pages">
        {toast && <div className="browser-toast">{toast}</div>}
        {state.tabs
          .filter((t) => !asleep.has(t.id))
          .map((t) => (
            <BrowserTab
              key={t.id}
              ref={(h) => {
                if (h) handles.current.set(t.id, h)
                else handles.current.delete(t.id)
              }}
              url={t.url}
              start={t.start}
              shown={shown && t.id === tab.id}
              held={!shown}
              onFullscreen={(on, crashed) => {
                if (on) setFullscreenTab(t.id)
                else if (fullscreenRef.current === t.id) {
                  setFullscreenTab(null)
                  // 網頁當掉時不會自己離開視窗全螢幕
                  if (crashed) window.multiview.exitFullscreen()
                }
              }}
              onState={({ url, title, ...rest }) => {
                if (url !== undefined) props.onState((s) => updateTab(s, t.id, { url }))
                if (title !== undefined) props.onState((s) => updateTab(s, t.id, { title }))
                setLive((prev) => {
                  const old = prev[t.id] ?? EMPTY
                  const changed = Object.entries(rest).some(([k, v]) => old[k as 'error'] !== v)
                  return changed ? { ...prev, [t.id]: { ...old, ...rest } } : prev
                })
              }}
            />
          ))}
        {now.error && (
          <div className="browser-error">
            <div>無法載入這個網頁</div>
            <div className="browser-error-detail">{now.error}</div>
            <button onClick={() => run('reload')}>重新載入</button>
          </div>
        )}
      </div>
    </div>
  )
}
