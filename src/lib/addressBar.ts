// 網頁模式的網址列（R178）：判斷輸入的是網址還是搜尋文字。不依賴 DOM，方便測試。

export const HOME_URL = 'https://duckduckgo.com/'
export const searchUrl = (text: string) => `https://duckduckgo.com/?q=${encodeURIComponent(text)}`

export const isHttpUrl = (url: unknown): url is string => {
  if (typeof url !== 'string') return false
  try {
    return /^https?:$/.test(new URL(url).protocol)
  } catch {
    return false
  }
}

/** 主機名稱（可以有連接埠、路徑）：至少一個點而且最後一段不是純數字、IPv4、localhost */
const HOST = /^(localhost|\d{1,3}(\.\d{1,3}){3}|([^\s/:?#@.]+\.)+(?!\d+([:/?#]|$))[^\s/:?#@.]{2,})(:\d{1,5})?([/?#]\S*)?$/i

/** 輸入的文字 → 要開啟的網址；空白時為 null。其他通訊協定（file:、javascript: 等）當作搜尋文字 */
export function resolveAddress(input: string): string | null {
  const text = input.trim()
  if (!text) return null
  if (/^https?:\/\//i.test(text)) {
    if (!/\s/.test(text) && isHttpUrl(text)) return new URL(text).href
  } else if (HOST.test(text) && isHttpUrl(`https://${text}`)) return new URL(`https://${text}`).href
  return searchUrl(text)
}
