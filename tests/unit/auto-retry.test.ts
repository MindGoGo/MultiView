// R175：載入失敗時的自動重試
import { describe, expect, it } from 'vitest'
import {
  AUTO_RETRY_DELAYS_MS,
  isTransientFailure,
  PlayIntent,
  retriesByApp,
  RETRY_RESET_MS,
  RetryCounter,
  retryLabel,
  STREAM_RETRY_DELAYS_MS,
  withJitter
} from '../../src/lib/autoRetry'
import { httpFailure, LOAD_TIMEOUT_MS } from '../../src/lib/webErrors'

describe('RetryCounter（AC-4）', () => {
  it('依序等 3、8、20 秒，第 4 次失敗才放棄', () => {
    const c = new RetryCounter()
    let now = 0
    for (const [i, delay] of AUTO_RETRY_DELAYS_MS.entries()) {
      expect(c.next(1, now, 0)).toEqual({ attempt: i + 1, delay })
      now += delay + 1000
    }
    expect(c.next(1, now, 0)).toBeNull()
    expect(c.next(1, now + 100, 0)).toBeNull()
  })
  it('每次都是載入逾時才失敗，仍然會放棄，不會一直重試', () => {
    const c = new RetryCounter()
    let now = 0
    for (const delay of AUTO_RETRY_DELAYS_MS) {
      expect(c.next(1, now, 0)).not.toBeNull()
      now += delay + LOAD_TIMEOUT_MS
    }
    expect(c.next(1, now, 0)).toBeNull()
  })
  it('重新載入後正常一段時間才又失敗：重新計算', () => {
    const c = new RetryCounter()
    c.next(1, 0, 0)
    expect(c.next(1, AUTO_RETRY_DELAYS_MS[0] + RETRY_RESET_MS, 0)?.attempt).toBe(1)
  })
  it('每一格分開計算，手動重新載入後重新計算', () => {
    const c = new RetryCounter()
    c.next(1, 0, 0)
    expect(c.next(2, 0, 0)?.attempt).toBe(1)
    c.reset(1)
    expect(c.next(1, 0, 0)?.attempt).toBe(1)
  })
  it('等待時間錯開最多 30%', () => {
    expect(withJitter(1000, 0)).toBe(1000)
    expect(withJitter(1000, 1)).toBe(1300)
  })
  it('AC-8：串流的重試間隔', () => expect(STREAM_RETRY_DELAYS_MS).toEqual([1500, 4000, 10000]))
  it('文字', () => expect(retryLabel(1)).toBe('載入失敗，正在重試（1/3）'))
})

describe('哪些錯誤自動重試（AC-4、AC-5）', () => {
  it.each([undefined, 'other', 'load'] as const)('%s 重試', (f) => expect(isTransientFailure(f)).toBe(true))
  it.each(['embed', 'missing', 'drm', 'http'] as const)('%s 不重試', (f) => expect(isTransientFailure(f)).toBe(false))
  it.each([400, 403, 404, 410])('網頁 %i 不重試', (n) => expect(httpFailure(n)).toBe('http'))
  it.each([408, 429, 500, 503])('網頁 %i 重試', (n) => expect(httpFailure(n)).toBe('load'))
  it('mp4、m3u8 由播放器自己重試', () => {
    expect(['youtube', 'web', 'mp4', 'hls'].map((k) => retriesByApp(k as 'mp4'))).toEqual([true, true, false, false])
  })
})

describe('PlayIntent（AC-3、AC-6）', () => {
  it('從來沒播放過：用原本的 autoplay，播放器就緒的「暫停」不算', () => {
    const p = new PlayIntent()
    p.onStatus(1, 'paused', 0)
    expect(p.get(1, false, 5000)).toBe(false)
    expect(p.get(1, true, 5000)).toBe(true)
  })
  it('播放後暫停：維持暫停', () => {
    const p = new PlayIntent()
    p.onStatus(1, 'playing', 0)
    p.onStatus(1, 'paused', 1000)
    expect(p.get(1, true, 5000)).toBe(false)
  })
  it('出錯前一刻播放器自己回報的暫停不算', () => {
    const p = new PlayIntent()
    p.onStatus(1, 'playing', 0)
    p.onStatus(1, 'paused', 5000)
    expect(p.get(1, false, 5010)).toBe(true)
  })
  it('使用者按暫停馬上生效；播完不再播放', () => {
    const p = new PlayIntent()
    p.onStatus(1, 'playing', 0)
    p.set(1, false)
    expect(p.get(1, true, 1)).toBe(false)
    p.onStatus(2, 'playing', 0)
    p.onStatus(2, 'ended', 1)
    expect(p.get(2, true, 1)).toBe(false)
  })
})
