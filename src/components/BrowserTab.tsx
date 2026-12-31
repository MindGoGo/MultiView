// 網頁模式的一個分頁（R178）：沿用網頁來源的沙箱與「先空白頁、設定好阻擋再載入」的流程（R17）
import { forwardRef, useEffect, useImperativeHandle, useRef } from 'react'
import type { WebviewTag } from 'electron'
import { WEB_PARTITION, type WebReport, type WebState } from '../players/webTypes'
import { isLoadFailure } from '../lib/webErrors'
import type { Progress } from '../lib/progress'
import type { ResumePoint } from '../lib/webOrigin'
import { isHttpUrl } from '../lib/addressBar'

export interface TabState {
  url: string
  title: string
  loading: boolean
  back: boolean
  forward: boolean
  /** 找到主要影片（AC-5） */
  video: boolean
  /** 載入失敗的說明；沒有失敗時為 null */
  error: string | null
}

export interface TabHandle {
  /** 對應主程序的網頁編號；還沒建立時為 null */
  webContentsId(): number | null
  navigate(url: string): void
  back(): void
  forward(): void
  reload(): void
  stop(): void
  focus(): void
  /** 離開網頁裡影片的全螢幕；網頁沒有回應時為 false */
  exitFullscreen(): Promise<boolean>
  getProgress(): Progress | null
  /** 主要影片跳到指定的位置並播放（R184） */
  resume(at: ResumePoint): void
}

interface Props {
  url: string
  /** 第一次找到影片時從這個秒數播放（R184） */
  start?: number
  /** 目前的分頁，而且正在網頁模式 */
  shown: boolean
  /** 在格子模式：暫停並靜音 */
  held: boolean
  onState(patch: Partial<TabState>): void
  /** 網頁裡的影片進入、離開全螢幕（AC-3e） */
  onFullscreen(on: boolean, crashed?: boolean): void
}

const EXIT_FULLSCREEN_MS = 500

const stateOf = (held: boolean): WebState => ({
  v: held ? 2 : 1,
  mode: 'page',
  intent: 'play',
  volume: 100,
  muted: false,
  observe: true,
  hold: held
})

export const BrowserTab = forwardRef<TabHandle, Props>(function BrowserTab({ url, start, shown, held, onState, onFullscreen }, ref) {
  const hostRef = useRef<HTMLDivElement>(null)
  const viewRef = useRef<WebviewTag | null>(null)
  /** 網頁建立好、可以呼叫它的方法 */
  const ready = useRef(false)
  /** 要開啟的網址；網頁建立好之前先記著 */
  const wanted = useRef(url)
  /** 目前顯示的是載入失敗；重新載入要用 loadURL */
  const failed = useRef(false)
  const progress = useRef<Progress | null>(null)
  const startAt = useRef(start)
  const latest = useRef({ onState, onFullscreen, held })
  latest.current = { onState, onFullscreen, held }

  const load = (next: string) => {
    wanted.current = next
    latest.current.onState({ url: next, error: null, loading: true })
    // 載入失敗由 did-fail-load 處理
    if (ready.current) void viewRef.current?.loadURL(next).catch(() => undefined)
  }

  useEffect(() => {
    const view = document.createElement('webview') as WebviewTag
    view.setAttribute('partition', WEB_PARTITION)
    // 要有這個屬性，主程序才收得到開新視窗的要求；仍然一律擋下，改開新分頁（AC-3b）
    view.setAttribute('allowpopups', 'true')
    view.setAttribute('src', 'about:blank')
    view.className = 'web-view browser-view'
    viewRef.current = view
    let started = false
    let cleared = false
    const report = (patch: Partial<TabState>) => latest.current.onState(patch)
    const nav = () => {
      const current = view.getURL()
      if (current === 'about:blank') return
      // 內部先載入的空白頁不算一頁（R28）
      if (!cleared) {
        cleared = true
        view.clearHistory()
      }
      // 同一頁裡換了影片：上一部的時間不能用
      if (wanted.current !== current) progress.current = null
      wanted.current = current
      report({ url: current, back: view.canGoBack(), forward: view.canGoForward() })
    }
    const listeners: [string, (e: never) => void][] = [
      [
        'dom-ready',
        () => {
          view.setAudioMuted(latest.current.held)
          if (started) return
          started = true
          void window.multiview.initWeb(view.getWebContentsId(), { adblock: true, browse: true }).then(() => {
            if (!view.isConnected) return
            ready.current = true
            load(wanted.current)
          })
        }
      ],
      ['did-start-loading', () => started && report({ loading: true })],
      ['did-stop-loading', () => started && ready.current && report({ loading: false })],
      [
        'did-start-navigation',
        (e: Electron.DidStartNavigationEvent) => {
          if (!e.isMainFrame || e.isInPlace || e.url === 'about:blank') return
          progress.current = null
          failed.current = false
          report({ video: false, error: null })
        }
      ],
      ['did-navigate', nav],
      ['did-navigate-in-page', (e: Electron.DidNavigateInPageEvent) => e.isMainFrame && nav()],
      ['page-title-updated', (e: Electron.PageTitleUpdatedEvent) => view.getURL() !== 'about:blank' && report({ title: e.title })],
      [
        'did-fail-load',
        (e: Electron.DidFailLoadEvent) => {
          if (!isLoadFailure(e.errorCode, e.isMainFrame)) return
          failed.current = true
          // 重新載入的是失敗的這一頁，不是上一頁
          if (isHttpUrl(e.validatedURL)) wanted.current = e.validatedURL
          report({ url: wanted.current, error: e.errorDescription || `錯誤 ${e.errorCode}`, loading: false })
        }
      ],
      [
        'render-process-gone',
        () => {
          failed.current = true
          report({ error: '網頁已停止運作', loading: false, video: false })
          latest.current.onFullscreen(false, true)
        }
      ],
      ['enter-html-full-screen', () => latest.current.onFullscreen(true)],
      ['leave-html-full-screen', () => latest.current.onFullscreen(false)],
      [
        'ipc-message',
        (e: Electron.IpcMessageEvent) => {
          if (e.channel === 'mv:hello') view.send('mv:state', stateOf(latest.current.held))
          else if (e.channel === 'mv:nav') {
            // 滑鼠的上一頁、下一頁側鍵
            if (e.args[0] === true) view.goBack()
            else view.goForward()
          } else if (e.channel === 'mv:report') {
            const r = e.args[0] as WebReport
            progress.current = r.progress
            if (r.found && startAt.current !== undefined) {
              view.send('mv:resume', startAt.current, false)
              startAt.current = undefined
            }
            report({ video: r.found })
          }
        }
      ]
    ]
    listeners.forEach(([type, fn]) => view.addEventListener(type as 'dom-ready', fn as () => void))
    hostRef.current!.appendChild(view)
    return () => {
      listeners.forEach(([type, fn]) => view.removeEventListener(type as 'dom-ready', fn as () => void))
      ready.current = false
      view.remove()
      viewRef.current = null
    }
    // 網址只在建立時使用；之後由 navigate 換頁
  }, [])

  useEffect(() => {
    if (!ready.current) return
    viewRef.current?.setAudioMuted(held)
    viewRef.current?.send('mv:state', stateOf(held))
  }, [held])

  useImperativeHandle(ref, () => {
    const call = (fn: (v: WebviewTag) => void) => {
      if (ready.current && viewRef.current) fn(viewRef.current)
    }
    return {
      webContentsId: () => (ready.current ? (viewRef.current?.getWebContentsId() ?? null) : null),
      navigate: load,
      back: () => call((v) => v.canGoBack() && v.goBack()),
      forward: () => call((v) => v.canGoForward() && v.goForward()),
      // 載入失敗後用 loadURL 重新載入；一般情況用重新整理，保留捲動位置
      reload: () => call((v) => (failed.current ? load(wanted.current) : v.reload())),
      stop: () => call((v) => v.stop()),
      focus: () => call((v) => v.focus()),
      exitFullscreen: async () => {
        const view = viewRef.current
        if (!ready.current || !view) return false
        const exit = view.executeJavaScript('document.exitFullscreen().then(() => true, () => true)').catch(() => false)
        const timeout = new Promise<boolean>((resolve) => setTimeout(() => resolve(false), EXIT_FULLSCREEN_MS))
        return (await Promise.race([exit, timeout])) === true
      },
      getProgress: () => progress.current,
      resume: (at) => call((v) => v.send('mv:resume', at.seconds, at.live))
    }
  })

  // 不能用 display: none，<webview> 會因此重新載入（R4 AC3）
  return <div className="browser-page" ref={hostRef} style={{ visibility: shown ? 'visible' : 'hidden' }} />
})
