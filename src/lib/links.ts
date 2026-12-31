// YouTube 播放器裡會開新視窗的連結（R45）。不依賴 DOM，方便測試。
import { parseSource } from './source'

export type LinkAction =
  /** 在直接操作中的那一格播放這部影片 */
  | { kind: 'play'; index: number; url: string }
  /** 用系統預設的瀏覽器開啟 */
  | { kind: 'external'; url: string }
  /** 不處理（不是 http／https） */
  | { kind: 'ignore' }

/** 放入格子的 YouTube 網址：去掉播放清單、開始時間等參數，歷史紀錄才不會重複 */
export function canonicalYouTubeUrl(videoId: string): string {
  return `https://www.youtube.com/watch?v=${videoId}`
}

/** YouTube 網頁模式的網址（R66）：這部影片的 YouTube 網頁，從指定的秒數開始 */
export function youtubePageUrl(videoId: string, seconds: number): string {
  const t = Math.floor(seconds)
  return `${canonicalYouTubeUrl(videoId)}${t > 0 ? `&t=${t}s` : ''}`
}

/** YouTube 影片網址（包括 Shorts，R179）的影片代碼；不是影片時為 null */
export function youtubeVideoId(url: string): string | null {
  const parsed = parseSource(url)
  if (parsed?.kind === 'youtube') return parsed.videoId
  if (parsed?.kind !== 'web') return null
  const u = new URL(parsed.url)
  if (!/(^|\.)youtube\.com$/i.test(u.hostname)) return null
  return /^\/shorts\/([\w-]{11})\/?$/.exec(u.pathname)?.[1] ?? null
}

/** 「用格子開啟」時放進格子的網址（R179）；不支援時為 null */
export function cellUrl(url: string): string | null {
  const id = youtubeVideoId(url)
  return id ? canonicalYouTubeUrl(id) : parseSource(url) ? url : null
}

/**
 * 決定連結的處理方式。
 * @param direct 直接操作中的格子；沒有時為 null
 * @param currentVideoId 那一格目前的 YouTube 影片代碼
 */
export function classifyLink(url: string, direct: number | null, currentVideoId: string | null): LinkAction {
  let parsed: URL
  try {
    parsed = new URL(url)
  } catch {
    return { kind: 'ignore' }
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return { kind: 'ignore' }
  const source = parseSource(url)
  if (source?.kind === 'youtube' && direct !== null && source.videoId !== currentVideoId) {
    return { kind: 'play', index: direct, url: canonicalYouTubeUrl(source.videoId) }
  }
  return { kind: 'external', url: parsed.href }
}
