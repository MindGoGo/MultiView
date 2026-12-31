// 載入 YouTube IFrame Player API。只宣告用得到的型別。

export interface YTPlayer {
  playVideo(): void
  pauseVideo(): void
  mute(): void
  unMute(): void
  setVolume(volume: number): void
  destroy(): void
  getCurrentTime(): number
  getDuration(): number
  seekTo(seconds: number, allowSeekAhead: boolean): void
  getPlayerState(): number
  getPlaybackQuality(): string
  getAvailableQualityLevels(): string[]
  /** 字幕（R31）：沒有正式文件，loadModule('captions') 後用 getOption / setOption('captions', ...) 控制 */
  loadModule(module: string): void
  getOption(module: string, option: string): unknown
  setOption(module: string, option: string, value: unknown): void
  /** 沒有公開文件，但實際有 title；直播時 isLive 為 true，allowLiveDvr 表示能不能倒轉 */
  getVideoData(): { title?: string; isLive?: boolean; allowLiveDvr?: boolean }
  /**
   * 沒有公開文件：播放器回報給頁面的最新狀態。直播的 getDuration 和 getCurrentTime 不同步，
   * 可回放範圍要用 progressState（R19）。
   */
  playerInfo?: {
    progressState?: { current: number; seekableStart: number; seekableEnd: number; isAtLiveHead?: boolean }
  }
}

export interface YTNamespace {
  Player: new (
    element: HTMLElement,
    options: {
      videoId: string
      width?: string
      height?: string
      playerVars?: Record<string, string | number>
      events?: {
        onReady?: (e: { target: YTPlayer }) => void
        onStateChange?: (e: { data: number; target: YTPlayer }) => void
        onError?: (e: { data: number }) => void
        /** 載入或卸載模組（例如字幕）後觸發 */
        onApiChange?: () => void
      }
    }
  ) => YTPlayer
}

declare global {
  interface Window {
    YT?: YTNamespace
    onYouTubeIframeAPIReady?: () => void
  }
}

let loading: Promise<YTNamespace> | null = null

/** 這麼久還沒準備好就算失敗（R175）：script 載入了、但它再載入的播放元件失敗時，不會有任何通知 */
const API_TIMEOUT_MS = 20000

export function loadYouTubeApi(): Promise<YTNamespace> {
  if (loading) return loading
  loading = new Promise((resolve, reject) => {
    const script = document.createElement('script')
    const fail = () => {
      clearTimeout(timer)
      loading = null
      script.remove()
      // 留著載入到一半的 YT，下次 iframe_api 會以為已經在載入而什麼都不做
      window.YT = undefined
      reject(new Error('無法載入 YouTube 播放器'))
    }
    const timer = setTimeout(fail, API_TIMEOUT_MS)
    window.onYouTubeIframeAPIReady = () => {
      clearTimeout(timer)
      resolve(window.YT!)
    }
    script.src = 'https://www.youtube.com/iframe_api'
    script.onerror = fail
    document.head.appendChild(script)
  })
  return loading
}

/** YT.PlayerState */
export const YT_STATE = { UNSTARTED: -1, ENDED: 0, PLAYING: 1, PAUSED: 2, BUFFERING: 3, CUED: 5 }
