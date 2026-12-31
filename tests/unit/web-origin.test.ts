// R184：從格子回到原本的網頁
import { describe, expect, it } from 'vitest'
import { openTab, newBrowseTabs, saveTabs } from '../../src/lib/browseTabs'
import { resumePoint, samePage } from '../../src/lib/webOrigin'

const A = 'dQw4w9WgXcQ'
const B = 'aaaaaaaaaaa'
describe('samePage（AC-8）', () => {
  it('YouTube 看影片代碼，其他參數不同也算同一頁', () => {
    expect(samePage(`https://www.youtube.com/watch?v=${A}`, `https://www.youtube.com/watch?v=${A}&t=30s&list=x`)).toBe(true)
    expect(samePage(`https://www.youtube.com/watch?v=${A}`, `https://www.youtube.com/watch?v=${B}`)).toBe(false)
    expect(samePage(`https://www.youtube.com/watch?v=${A}`, 'https://www.youtube.com/')).toBe(false)
  })
  it('其他網站比對網址，不看 #', () => {
    expect(samePage('https://a.com/v#x', 'https://a.com/v')).toBe(true)
    expect(samePage('https://a.com/v?id=1', 'https://a.com/v?id=2')).toBe(false)
  })
})
it('接續的位置（AC-7）：一般影片用目前時間、播完從頭、直播到最新', () => {
  const p = { current: 40, start: 0, end: 100, live: false }
  expect(resumePoint(p)).toEqual({ seconds: 40, live: false })
  expect(resumePoint({ ...p, current: 99.8 })).toEqual({ seconds: 0, live: false })
  expect(resumePoint({ ...p, live: true })).toEqual({ seconds: null, live: true })
  expect(resumePoint(null, 12)).toEqual({ seconds: 12, live: false })
})
it('新分頁的開始位置不保存（AC-8）', () => {
  const s = openTab(newBrowseTabs(), 'https://a.com/', { start: 40 })!
  expect(s.tabs[1].start).toBe(40)
  expect(saveTabs(s).tabs[1]).toEqual({ url: 'https://a.com/', title: '' })
})
