// R176：多格同時載入時排隊
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { LOAD_SLOT_MS, LoadQueue } from '../../src/lib/loadQueue'
import { isTransientError } from '../../src/lib/ytdlp'

describe('LoadQueue（AC-9）', () => {
  beforeEach(() => void vi.useFakeTimers())
  afterEach(() => void vi.useRealTimers())
  const setup = () => {
    let queued: number[] = []
    const q = new LoadQueue((s) => (queued = [...s]))
    return { q, queued: () => queued }
  }

  it('最多 3 格同時載入，完成一格換下一格', () => {
    const { q, queued } = setup()
    q.add([1, 2, 3, 4, 5])
    expect(queued()).toEqual([4, 5])
    q.settle(2)
    expect(queued()).toEqual([5])
    q.settle(2)
    expect(queued()).toEqual([5])
  })
  it('超過 8 秒沒有結果就換下一格，9 格都會輪到', () => {
    const { q, queued } = setup()
    q.add([1, 2, 3, 4, 5, 6, 7, 8, 9])
    vi.advanceTimersByTime(LOAD_SLOT_MS - 1)
    expect(queued()).toHaveLength(6)
    vi.advanceTimersByTime(1)
    expect(queued()).toHaveLength(3)
    vi.advanceTimersByTime(LOAD_SLOT_MS)
    expect(queued()).toEqual([])
  })
  it('排隊中的格子可以直接離開隊伍，不占用名額', () => {
    const { q, queued } = setup()
    q.add([1, 2, 3, 4, 5])
    q.settle(4)
    expect(queued()).toEqual([5])
  })
})

describe('isTransientError（AC-10）', () => {
  it.each([
    'ERROR: [youtube] abc: Unable to download API page: The read operation timed out',
    'ERROR: [youtube] abc: Unable to download webpage: [Errno 11001] getaddrinfo failed',
    'ERROR: Unable to download webpage: HTTP Error 503: Service Unavailable',
    "ERROR: ('Connection aborted.', RemoteDisconnected('Remote end closed connection'))"
  ])('再試一次：%s', (s) => expect(isTransientError(s)).toBe(true))
  it.each([
    'ERROR: Unsupported URL: https://example.com',
    'ERROR: [youtube] abc: Private video. Sign in',
    'ERROR: Unable to download webpage: HTTP Error 403: Forbidden',
    'WARNING: timed out',
    ''
  ])('直接退回：%s', (s) => expect(isTransientError(s)).toBe(false))
})
