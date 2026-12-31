import fs from 'node:fs'
import { describe, expect, it } from 'vitest'
import { FiltersEngine, Request } from '@ghostery/adblocker'
import { HOME_URL, resolveAddress, searchUrl } from '../../src/lib/addressBar'
import {
  closeTab,
  createPopupGate,
  cycleTab,
  MAX_TABS,
  newBrowseTabs,
  normalizeTabs,
  openTab,
  POPUP_GESTURE_MS,
  restoreTabs,
  saveTabs,
  updateTab
} from '../../src/lib/browseTabs'
import { cellUrl, youtubeVideoId } from '../../src/lib/links'
import { pageMenuItems } from '../../src/lib/pageMenu'
import { defaultSettings, normalizeView } from '../../src/lib/settings'
import { browseShortcut } from '../../src/lib/shortcuts'
import { isPermissionAllowed, isShieldOff, isThirdParty, normalizeShieldOff, siteOf, withoutHeader } from '../../src/lib/tracking'

const ID = 'dQw4w9WgXcQ'

describe('網址列（AC-2a）', () => {
  it.each([
    ['https://example.com/a?b=1', 'https://example.com/a?b=1'],
    ['HTTP://example.com', 'http://example.com/'],
    ['example.com', 'https://example.com/'],
    [' www.youtube.com/watch?v=x ', 'https://www.youtube.com/watch?v=x'],
    ['localhost:3000/a', 'https://localhost:3000/a'],
    ['192.168.1.1', 'https://192.168.1.1/'],
    ['中文.tw', 'https://xn--fiq228c.tw/']
  ])('%s 當作網址', (input, url) => expect(resolveAddress(input)).toBe(url))
  it.each(['貓 影片', 'electron webview', '3.14', 'v0.10.0', 'hello', 'javascript:alert(1)', 'file:///C:/a.txt', 'a@b.com', 'example.com 評價', 'https://a b'])(
    '%s 當作搜尋',
    (input) => expect(resolveAddress(input)).toBe(searchUrl(input))
  )
  it('空白不處理', () => expect(resolveAddress('  ')).toBeNull())
})

describe('分頁（AC-3a、AC-3c）', () => {
  const three = () => restoreTabs({ tabs: ['a', 'b', 'c'].map((n) => ({ url: `https://${n}.com/`, title: n })), active: 1 })
  const urls = (s: { tabs: { url: string }[] }) => s.tabs.map((t) => t.url[8]).join('')

  it('新分頁接在指定的分頁右邊並切過去；背景開啟時不切', () => {
    const s = three()
    const next = openTab(s, 'https://x.com/', { after: s.tabs[0].id })!
    expect(urls(next)).toBe('axbc')
    expect(next.active).toBe(next.tabs[1].id)
    expect(openTab(s, 'https://x.com/', { background: true })!.active).toBe(s.active)
  })
  it('超過上限時不新增', () => {
    let s = newBrowseTabs()
    while (s.tabs.length < MAX_TABS) s = openTab(s, HOME_URL)!
    expect(openTab(s, HOME_URL)).toBeNull()
  })
  it('關閉目前的分頁時換到右邊，最右邊時換左邊；關閉其他分頁不影響目前的', () => {
    const s = three()
    const [a, b, c] = s.tabs.map((t) => t.id)
    expect(closeTab(s, b).active).toBe(c)
    expect(closeTab({ ...s, active: c }, c).active).toBe(b)
    expect(closeTab(s, a).active).toBe(b)
  })
  it('關掉最後一個時留下首頁', () => {
    const s = newBrowseTabs()
    const next = closeTab(s, s.active)
    expect(next.tabs.map((t) => t.url)).toEqual([HOME_URL])
    expect(next.active).toBe(next.tabs[0].id)
  })
  it('循環切換', () => {
    const s = three()
    expect(cycleTab(cycleTab(s, 1), 1).active).toBe(s.tabs[0].id)
    expect(cycleTab(cycleTab(s, -1), -1).active).toBe(s.tabs[2].id)
  })
  it('沒有改變時回傳同一個物件', () => {
    const s = three()
    expect(updateTab(s, s.active, { title: 'b' })).toBe(s)
    expect(updateTab(s, s.active, { title: 'z' }).tabs[1].title).toBe('z')
  })
  it('保存再還原後順序與目前的分頁相同', () => {
    const saved = saveTabs(three())
    expect(saveTabs(restoreTabs(normalizeTabs(JSON.parse(JSON.stringify(saved)))))).toEqual(saved)
  })
  it('設定檔壞掉時：去掉不是 http(s) 的分頁、限制數量、修正位置', () => {
    expect(normalizeTabs({ tabs: [{ url: 'file:///a' }, null, { url: 'https://a.com/', title: 1 }], active: 9 })).toEqual({
      tabs: [{ url: 'https://a.com/', title: '' }],
      active: 0
    })
    expect(normalizeTabs({ tabs: Array(50).fill({ url: 'https://a.com/' }) }).tabs).toHaveLength(MAX_TABS)
    // 目前的分頁跟著原本那一個，不會因為前面的被去掉而錯位
    const mixed = [{ url: 'blob:https://a.com/1' }, { url: 'https://b.com/' }, { url: 'https://c.com/' }]
    expect(normalizeTabs({ tabs: mixed, active: 1 }).active).toBe(0)
    expect(normalizeTabs({ tabs: mixed, active: 2 }).active).toBe(1)
    for (const bad of [null, 1, {}, { tabs: 'x' }]) expect(normalizeTabs(bad).tabs[0].url).toBe(HOME_URL)
  })
})

it('新視窗只在使用者操作後開，每次操作最多一個（AC-3b）', () => {
  const g = createPopupGate()
  expect(g.allow(0)).toBe(false)
  g.press(1000)
  expect(g.allow(1000 + POPUP_GESTURE_MS)).toBe(true)
  // 同一次操作的放開不再給一次
  g.release(1100)
  expect(g.allow(1101)).toBe(false)
  // 按住很久才放開仍然能開一個
  g.press(3000)
  g.release(4800)
  expect(g.allow(4850)).toBe(true)
  expect(g.allow(4851)).toBe(false)
  g.press(5000)
  expect(g.allow(5001 + POPUP_GESTURE_MS)).toBe(false)
})

it('快捷鍵（AC-3d）', () => {
  const k = (key: string, mods = '') =>
    browseShortcut({ key, control: mods.includes('c'), alt: mods.includes('a'), shift: mods.includes('s') })
  expect([k('t', 'c'), k('W', 'c'), k('l', 'c'), k('r', 'c'), k('F5'), k('R', 'cs')]).toEqual(['new', 'close', 'address', 'reload', 'reload', 'reload'])
  expect([k('Tab', 'c'), k('Tab', 'cs'), k('ArrowLeft', 'a'), k('ArrowRight', 'a')]).toEqual(['next', 'prev', 'back', 'forward'])
  // 一般打字與 AltGr（Ctrl+Alt）不攔
  expect([k('t'), k(' '), k('Tab'), k('ArrowLeft'), k('l', 'ca'), k('t', 'cs')]).toEqual(Array(6).fill(null))
})

describe('用格子開啟（AC-6、AC-7c）', () => {
  it('YouTube 影片、Shorts、短網址轉成標準網址，其他網址不變', () => {
    const watch = `https://www.youtube.com/watch?v=${ID}`
    for (const u of [`${watch}&t=5s`, `https://youtu.be/${ID}`, `https://www.youtube.com/shorts/${ID}`, `https://m.youtube.com/shorts/${ID}?a=1`, `https://www.youtube.com/live/${ID}`])
      expect(cellUrl(u)).toBe(watch)
    expect(cellUrl('https://example.com/v')).toBe('https://example.com/v')
    expect(cellUrl('javascript:1')).toBeNull()
  })
  it('不是影片的 YouTube 頁面、假冒的網域沒有影片代碼', () => {
    expect(youtubeVideoId('https://www.youtube.com/@abc')).toBeNull()
    expect(youtubeVideoId(`https://notyoutube.com/shorts/${ID}`)).toBeNull()
  })
  it('右鍵選單：只有網頁模式的 http(s) 連結有「用格子開啟」「在新分頁開啟」', () => {
    const ctx = { isEditable: false, selectionText: '', linkURL: 'https://a.com/', editFlags: {}, canGoBack: false, canGoForward: false } as never as Parameters<typeof pageMenuItems>[0]
    const actions = (c: typeof ctx) => pageMenuItems(c).flatMap((i) => ('action' in i ? [i.action] : []))
    expect(actions({ ...ctx, browse: true }).slice(0, 2)).toEqual(['openCell', 'openTab'])
    expect(actions(ctx)).not.toContain('openCell')
    expect(actions({ ...ctx, browse: true, linkURL: 'mailto:a@b.c' })).not.toContain('openTab')
  })
})

describe('防追蹤（AC-8、AC-9）', () => {
  const engine = FiltersEngine.parse(
    ['easylist', 'easyprivacy'].map((n) => fs.readFileSync(`resources/${n}.txt`, 'utf8')).join('\n')
  )
  const blocked = (url: string, type: 'script' | 'xhr', sourceUrl: string) =>
    engine.match(Request.fromRawDetails({ url, type, sourceUrl })).match

  it.each([
    'https://www.google-analytics.com/analytics.js',
    'https://www.googletagmanager.com/gtag/js?id=G-1',
    'https://connect.facebook.net/en_US/fbevents.js',
    'https://static.hotjar.com/c/hotjar-1.js',
    'https://sb.scorecardresearch.com/beacon.js'
  ])('擋下 %s', (url) => expect(blocked(url, 'script', 'https://example.com/')).toBe(true))
  it.each(['api/stats/watchtime?x=1', 'api/stats/playback?x=1', 'youtubei/v1/player'])('不擋 YouTube 的 %s', (path) =>
    expect(blocked(`https://www.youtube.com/${path}`, 'xhr', `https://www.youtube.com/watch?v=${ID}`)).toBe(false)
  )
  it('第三方：可註冊網域不同；Google 與 YouTube 視為同一方；判斷不出來時不算', () => {
    expect(isThirdParty('https://cdn.a.com/x', 'https://www.a.com/')).toBe(false)
    expect(isThirdParty('https://a.co.uk/x', 'https://b.co.uk/')).toBe(true)
    expect(isThirdParty('https://a.github.io/x', 'https://b.github.io/')).toBe(true)
    expect(isThirdParty('wss://t.com/x', 'https://a.com/')).toBe(true)
    expect(isThirdParty('https://accounts.google.com/x', 'https://www.youtube.com/')).toBe(false)
    expect(isThirdParty('https://www.google.com/x', 'https://a.com/')).toBe(true)
    expect(isThirdParty('https://a.com/x', undefined)).toBe(false)
    expect(isThirdParty('https://a.com/x', 'about:blank')).toBe(false)
  })
  it('標頭不分大小寫；沒有時不修改', () => {
    expect(withoutHeader({ Cookie: 'a', Accept: 'b' }, 'cookie')).toEqual({ Accept: 'b' })
    expect(withoutHeader({ Accept: 'b' }, 'cookie')).toBeNull()
    expect(withoutHeader(undefined, 'cookie')).toBeNull()
  })
  it('例外以可註冊網域判斷', () => {
    const off = new Set(['a.com'])
    expect(isShieldOff('https://www.a.com/x', off)).toBe(true)
    expect(isShieldOff('https://b.com/', off)).toBe(false)
    expect(isShieldOff(undefined, off)).toBe(false)
    expect(siteOf('http://127.0.0.1:80/')).toBe('127.0.0.1')
  })
  it('例外清單：去掉不合法與重複的', () => {
    expect(normalizeShieldOff(['a.com', 'a.com', 'www.b.com', 1, '', 'x y', 'localhost'])).toEqual(['a.com', 'localhost'])
    expect(normalizeShieldOff('a.com')).toEqual([])
  })
})

it('網頁權限（AC-10）', () => {
  for (const p of ['media', 'geolocation', 'notifications', 'openExternal', 'clipboard-read', 'midi', 'unknown'])
    expect(isPermissionAllowed(p)).toBe(false)
  for (const p of ['fullscreen', 'clipboard-sanitized-write', 'mediaKeySystem']) expect(isPermissionAllowed(p)).toBe(true)
})

it('設定（AC-1d、AC-9b）：舊的設定檔用預設值，新的欄位保留', () => {
  const old = normalizeView({})
  expect([old.mode, old.shieldOff, old.browseTabs]).toEqual(['cells', [], defaultSettings().browseTabs])
  const view = normalizeView({ mode: 'web', shieldOff: ['a.com'], browseTabs: { tabs: [{ url: 'https://a.com/', title: 'A' }], active: 0 } })
  expect([view.mode, view.shieldOff, view.browseTabs.tabs[0].title]).toEqual(['web', ['a.com'], 'A'])
})
