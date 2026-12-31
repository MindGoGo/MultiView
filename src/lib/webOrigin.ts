// 格子裡的影片是從網頁模式的哪個分頁開啟的（R184）。不依賴 DOM，方便測試。
import { youtubeVideoId } from './links'
import type { Progress } from './progress'

export interface WebOrigin {
  /** 網頁模式的分頁 id；重開程式後會改變，所以不保存 */
  tab: number
  /** 開啟時分頁的網址 */
  page: string
  /** 影片就在那一頁上（按「用格子開啟」）；從連結的右鍵選單開啟時為 false，回去時不接續時間 */
  onPage: boolean
}

/** 兩邊接續播放的位置：seconds 為 null 時不跳轉；live 時跳到直播最新位置 */
export interface ResumePoint {
  seconds: number | null
  live: boolean
}

/** 分頁還在同一頁：同一部 YouTube 影片（不管其他參數），或去掉 # 之後相同的網址 */
export function samePage(a: string, b: string): boolean {
  const id = youtubeVideoId(a)
  if (id) return id === youtubeVideoId(b)
  return a.split('#')[0] === b.split('#')[0]
}

/** fallback：播放器還沒回報進度時用的位置 */
export function resumePoint(p: Progress | null, fallback: number | null = null): ResumePoint {
  if (!p) return { seconds: fallback, live: false }
  if (p.live) return { seconds: null, live: true }
  // 播完了：從頭開始
  return { seconds: p.end > 0 && p.end - p.current < 1 ? 0 : p.current, live: false }
}
