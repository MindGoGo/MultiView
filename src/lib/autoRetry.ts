// 載入失敗時的自動重試（R175）。不依賴 DOM，方便測試。
import type { PlayStatus } from '../players/types'
import type { ParsedSource } from './source'
import type { Failure } from './webErrors'

/** YouTube 內嵌播放器與網頁：第 1、2、3 次自動重試前等多久 */
export const AUTO_RETRY_DELAYS_MS = [3000, 8000, 20000]
/** mp4、m3u8、yt-dlp 的串流：播放器自己重試前等多久 */
export const STREAM_RETRY_DELAYS_MS = [1500, 4000, 10000]
/** 重新載入後過了這麼久才又失敗，當作新的一次，重新計算次數；要比網頁的載入逾時（30 秒）長 */
export const RETRY_RESET_MS = 60000
/** 錯誤前這麼短的時間內回報的「暫停」，是播放器出錯造成的，不是使用者按的 */
const ERROR_PAUSE_MS = 1000

/** 多格同時失敗時不要一起重試：在等待時間上多加最多 30% */
export const withJitter = (ms: number, random: number) => Math.round(ms * (1 + 0.3 * random))

/** 重新載入有機會好的錯誤；影片已刪除、禁止嵌入、DRM、網站明確拒絕（4xx）不算 */
export const isTransientFailure = (failure: Failure | undefined) =>
  failure === undefined || failure === 'load' || failure === 'other'

/** 由程式排定重試的來源；mp4、m3u8 由播放器自己重試（STREAM_RETRY_DELAYS_MS） */
export const retriesByApp = (kind: ParsedSource['kind']) => kind === 'youtube' || kind === 'web'

export const retryLabel = (attempt: number) => `載入失敗，正在重試（${attempt}/${AUTO_RETRY_DELAYS_MS.length}）`

/** 每個來源已經自動重試幾次 */
export class RetryCounter {
  private entries = new Map<number, { count: number; at: number }>()

  /** 失敗了：回傳這次是第幾次重試與要等多久；次數用完時回傳 null */
  next(id: number, now: number, random: number): { attempt: number; delay: number } | null {
    const e = this.entries.get(id)
    const count = e && now - e.at < RETRY_RESET_MS ? e.count : 0
    if (count >= AUTO_RETRY_DELAYS_MS.length) return null
    const delay = withJitter(AUTO_RETRY_DELAYS_MS[count], random)
    // 從重新載入的時間開始算
    this.entries.set(id, { count: count + 1, at: now + delay })
    return { attempt: count + 1, delay }
  }

  reset(id: number) {
    this.entries.delete(id)
  }
}

/** 使用者希望每個來源播放還是暫停：重新載入後維持原本的狀態 */
export class PlayIntent {
  private entries = new Map<number, { play: boolean; pausedAt: number | null }>()

  /** 使用者按了播放或暫停 */
  set(id: number, play: boolean) {
    this.entries.set(id, { play, pausedAt: null })
  }

  onStatus(id: number, status: PlayStatus, now: number) {
    const e = this.entries.get(id)
    if (status === 'playing') this.set(id, true)
    else if (status === 'ended') this.set(id, false)
    // 還沒播放過的「暫停」只是播放器剛就緒，不代表使用者的選擇；播放過的先記下時間
    else if (status === 'paused' && e?.play && e.pausedAt === null) e.pausedAt = now
  }

  /** initial：從來沒播放過時用來源的 autoplay */
  get(id: number, initial: boolean, now: number): boolean {
    const e = this.entries.get(id)
    if (!e) return initial
    return e.play && (e.pausedAt === null || now - e.pausedAt < ERROR_PAUSE_MS)
  }
}
