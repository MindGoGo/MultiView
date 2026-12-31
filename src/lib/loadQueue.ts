// 多格同時載入時排隊（R176）。不依賴 DOM，方便測試。

/** 同時載入的格子數 */
export const LOAD_LIMIT = 3
/** 一格載入超過這麼久就不再等它，換下一格 */
export const LOAD_SLOT_MS = 8000

export class LoadQueue {
  private waiting: number[] = []
  private active = new Map<number, ReturnType<typeof setTimeout>>()

  /** onChange：還在排隊（先不要建立播放器）的來源 id */
  constructor(private onChange: (queued: ReadonlySet<number>) => void) {}

  add(ids: number[]) {
    for (const id of ids) {
      this.release(id)
      if (!this.waiting.includes(id)) this.waiting.push(id)
    }
    this.pump()
  }

  /** 載入完成、失敗，或不用再排隊（移除、使用者直接重新載入） */
  settle(id: number) {
    const i = this.waiting.indexOf(id)
    if (i >= 0) this.waiting.splice(i, 1)
    else if (!this.release(id)) return
    this.pump()
  }

  private release(id: number): boolean {
    clearTimeout(this.active.get(id))
    return this.active.delete(id)
  }

  private pump() {
    while (this.waiting.length && this.active.size < LOAD_LIMIT) {
      const id = this.waiting.shift()!
      this.active.set(
        id,
        setTimeout(() => this.settle(id), LOAD_SLOT_MS)
      )
    }
    this.onChange(new Set(this.waiting))
  }
}
