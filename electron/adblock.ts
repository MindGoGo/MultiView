// 網頁來源的廣告阻擋（R17）與防追蹤（R180）：擋下 EasyList、EasyPrivacy 中的請求、去掉第三方 cookie，並隱藏清單中的廣告元素。
// 清單隨程式打包（resources/easylist.txt、easyprivacy.txt），啟動時解析，不在執行時下載。
import fs from 'node:fs'
import path from 'node:path'
import { app, ipcMain, type Session } from 'electron'
import { FiltersEngine, Request } from '@ghostery/adblocker'
import { parse } from 'tldts-experimental'
import { isEmbeddedYouTube, shouldCheck, toFilterType } from '../src/lib/adblockRules'
import { isShieldOff, isThirdParty, withoutHeader } from '../src/lib/tracking'

let engine: FiltersEngine | null = null
/** 關閉廣告阻擋的網頁（webContents id） */
const disabled = new Set<number>()

/** 使用者關閉阻擋的網站（R180 AC-9） */
let shieldOff: ReadonlySet<string> = new Set()
export function setShieldOff(sites: string[]) {
  shieldOff = new Set(sites)
}

function listFile(name: string): string {
  return app.isPackaged
    ? path.join(process.resourcesPath, name)
    : path.join(app.getAppPath(), 'resources', name)
}

/** 解析打包的清單；讀不到時不阻擋，程式照常運作 */
export function loadAdblockList() {
  // 其中一份讀不到時，另一份照常作用
  const lists = ['easylist.txt', 'easyprivacy.txt'].flatMap((name) => {
    try {
      return [fs.readFileSync(listFile(name), 'utf8')]
    } catch (err) {
      console.error(`無法載入清單 ${name}`, err)
      return []
    }
  })
  if (lists.length === 0) return
  try {
    engine = FiltersEngine.parse(lists.join('\n'), { loadCosmeticFilters: true, loadNetworkFilters: true })
  } catch (err) {
    console.error('無法解析廣告清單', err)
  }
}

/** 每個網頁開始載入前由畫面設定（R17 AC2） */
export function setAdblockEnabled(webContentsId: number, enabled: boolean) {
  if (enabled) disabled.delete(webContentsId)
  else disabled.add(webContentsId)
}

export function forgetWebContents(webContentsId: number) {
  disabled.delete(webContentsId)
}

/** 只裝在網頁來源的網站資料區，YouTube 來源用的是另一個，不會經過這裡（R17 AC4） */
export function installAdblock(ses: Session) {
  ses.webRequest.onBeforeRequest((details, callback) => {
    const frameUrl = details.frame?.url
    // 用請求所屬的最上層框架判斷格子本身是不是 YouTube 網頁（R73）；換頁時也不會落差
    const topUrl = details.frame?.top?.url
    if (
      !engine ||
      isShieldOff(topUrl, shieldOff) ||
      !shouldCheck({ webContentsId: details.webContentsId, resourceType: details.resourceType, frameUrl, topUrl }, disabled)
    ) {
      callback({})
      return
    }
    const { match } = engine.match(
      Request.fromRawDetails({
        url: details.url,
        sourceUrl: frameUrl || details.referrer,
        type: toFilterType(details.resourceType) as Parameters<typeof Request.fromRawDetails>[0]['type']
      })
    )
    callback(match ? { cancel: true } : {})
  })

  // 第三方 cookie（R180 AC-8b）：請求不送出，回應的不儲存
  const stripCookies = (d: { url: string; webContentsId?: number; resourceType: string; frame?: Electron.WebFrameMain | null }) => {
    const topUrl = d.frame?.top?.url
    return (
      shouldCheck({ webContentsId: d.webContentsId, resourceType: d.resourceType, frameUrl: d.frame?.url, topUrl }, disabled) &&
      !isShieldOff(topUrl, shieldOff) &&
      // 內嵌 YouTube 播放器的框架本身；框架裡面的請求由 shouldCheck 排除
      !(d.resourceType === 'subFrame' && isEmbeddedYouTube(d.url, topUrl)) &&
      isThirdParty(d.url, topUrl)
    )
  }
  ses.webRequest.onBeforeSendHeaders((details, callback) => {
    const headers = stripCookies(details) ? withoutHeader(details.requestHeaders, 'cookie') : null
    callback(headers ? { requestHeaders: headers } : {})
  })
  ses.webRequest.onHeadersReceived((details, callback) => {
    const headers = stripCookies(details) ? withoutHeader(details.responseHeaders, 'set-cookie') : null
    callback(headers ? { responseHeaders: headers } : {})
  })

  // 網頁中的偵測程式依頁面上出現的 class / id 來要隱藏廣告元素的樣式
  ipcMain.handle('adblock:cosmetics', (event, dom: { url: string; classes: string[]; ids: string[]; hrefs: string[] }) => {
    const frameUrl = event.senderFrame?.url ?? dom.url
    const topUrl = event.senderFrame?.top?.url
    if (!engine || disabled.has(event.sender.id) || isShieldOff(topUrl, shieldOff) || isEmbeddedYouTube(frameUrl, topUrl)) return ''
    const { hostname, domain } = parse(dom.url)
    if (!hostname) return ''
    const { styles } = engine.getCosmeticsFilters({
      url: dom.url,
      hostname,
      domain: domain ?? '',
      classes: dom.classes,
      ids: dom.ids,
      hrefs: dom.hrefs,
      getBaseRules: false,
      getInjectionRules: false,
      getExtendedRules: false
    })
    return styles
  })
}
