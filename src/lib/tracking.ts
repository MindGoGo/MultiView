// 防追蹤（R180）與網頁權限（R181）的判斷。不依賴 Electron，方便測試。
import { parse } from 'tldts-experimental'
import { isGoogleDomain } from './googleLogin'

/** 網址的可註冊網域（eTLD+1）；IP、localhost 用主機名稱；不是 http(s)、解析不了時為 null */
export function siteOf(url: string | null | undefined): string | null {
  if (!url || !/^(https?|wss?):/i.test(url)) return null
  const { hostname, domain } = parse(url, { allowPrivateDomains: true })
  return domain || hostname || null
}

/** 請求和最上層網頁是不是不同網站；判斷不出來時當作不是，不處理 cookie */
export function isThirdParty(url: string, topUrl: string | null | undefined): boolean {
  const a = siteOf(url)
  const b = siteOf(topUrl)
  if (!a || !b || a === b) return false
  // Google 與 YouTube 共用登入（R168），視為同一方
  return !(isGoogleDomain(a) && isGoogleDomain(b))
}

/** 使用者關閉阻擋的網站（R180 AC-9） */
export const isShieldOff = (topUrl: string | null | undefined, off: ReadonlySet<string>): boolean => {
  const site = siteOf(topUrl)
  return site !== null && off.has(site)
}

export const MAX_SHIELD_OFF = 500
export function normalizeShieldOff(raw: unknown): string[] {
  if (!Array.isArray(raw)) return []
  const sites = raw.filter((s): s is string => typeof s === 'string' && siteOf(`https://${s}/`) === s)
  return [...new Set(sites)].slice(-MAX_SHIELD_OFF)
}

/** 去掉指定的標頭（不分大小寫）；沒有時回傳 null，不用修改 */
export function withoutHeader<T>(headers: Record<string, T> | undefined, name: string): Record<string, T> | null {
  const entries = Object.entries(headers ?? {})
  const kept = entries.filter(([k]) => k.toLowerCase() !== name)
  return kept.length === entries.length ? null : Object.fromEntries(kept)
}

/** 允許網頁使用的權限；其他（相機、麥克風、位置、通知、開啟外部程式等）一律拒絕 */
const ALLOWED_PERMISSIONS = new Set(['fullscreen', 'clipboard-sanitized-write', 'mediaKeySystem'])
export const isPermissionAllowed = (permission: string) => ALLOWED_PERMISSIONS.has(permission)
