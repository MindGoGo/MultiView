import { useEffect, useRef, useState, type CSSProperties } from 'react'
import { isYouTubeSite } from '../lib/source'
import { cellCount, cellRects, dividers, type Axis, type FracRect, type LayoutId, type Ratios } from '../lib/layout'
import { splitBlocked, treeDividers, treeRects, type LayoutNode, type SplitBlock, type SplitDir, type TreeDivider } from '../lib/layoutTree'
import { isVisible, type Slots, type Source } from '../lib/slots'
import type { AudioMenu, NavState, PlayerHandle, PlayStatus } from '../players/types'
import type { Failure } from '../lib/webErrors'
import type { Progress } from '../lib/progress'
import type { CaptionTrack } from '../lib/captions'
import type { Quality } from '../lib/quality'
import { brightnessFilter } from '../lib/brightness'
import { YouTubeSource, type YtMode } from '../players/YouTubeSource'
import type { WebMethod, YouTubeMethods } from '../lib/ytdlp'
import type { SkipAction, SponsorBlockSettings, SponsorSegment } from '../lib/sponsorBlock'
import { WebSource } from '../players/WebSource'
import { canBoost, effectiveVolume } from '../lib/volume'
import { VideoPlayer } from '../players/VideoPlayer'
import { WebPlayer } from '../players/WebPlayer'
import type { WebMode } from '../players/webTypes'
import { Cell } from './Cell'
import type { CellClick } from '../lib/cellClick'
import type { AudioIndicator } from '../lib/audioIndicator'
import { Divider } from './Divider'

const EPS = 1e-6
/** 分隔線寬 2px：每格在內側邊緣各內縮 1px（R3） */
export function rectStyle(r: FracRect): CSSProperties {
  const l = r.x > EPS ? 1 : 0
  const t = r.y > EPS ? 1 : 0
  const rr = r.x + r.w < 1 - EPS ? 1 : 0
  const b = r.y + r.h < 1 - EPS ? 1 : 0
  return {
    left: `calc(${r.x * 100}% + ${l}px)`,
    top: `calc(${r.y * 100}% + ${t}px)`,
    width: `calc(${r.w * 100}% - ${l + rr}px)`,
    height: `calc(${r.h * 100}% - ${t + b}px)`
  }
}

interface Props {
  /** 網頁模式中（R177）：格子保留但不顯示，所有來源當作隱藏的來源 */
  hidden: boolean
  /** 固定版型的代號，或自訂版型的切割樹（R170） */
  layout: LayoutId | LayoutNode
  /** 固定版型的比例（自訂版型的比例在切割樹裡） */
  ratios: Ratios
  slots: Slots
  statuses: Record<number, PlayStatus>
  /** 網頁來源錯誤狀態的種類，依來源 id（R16） */
  failures: Record<number, Failure>
  registerPlayer(id: number, handle: PlayerHandle | null): void
  onStatus(id: number, status: PlayStatus, failure?: Failure): void
  onSubmitUrl(index: number, text: string): string | null
  onRemove(index: number): void
  onRetry(index: number): void
  /** 齒輪選單的「重新載入」（R175） */
  onReload(index: number): void
  /** 自動重試中的來源 id → 第幾次（R175） */
  retrying: Record<number, number>
  /** 還在排隊、先不建立播放器的來源 id（R176） */
  queued: ReadonlySet<number>
  /** YouTube 網站頁面換到影片頁（R57）；from 是點影片前的頁面網址（R63） */
  onYouTubeVideo(id: number, url: string, from: string): void
  /** 回到 YouTube 頁面（R63） */
  onBack(index: number): void
  /** 回到網頁模式的分頁（R184） */
  onReturnToWeb(index: number): void
  /** 「YouTube ▾」選單（R66） */
  onYouTubeMenu(index: number, key: string): void
  /** 快轉、倒轉（R51） */
  onSkip(index: number, seconds: number): void
  /** 用方向鍵跳轉的格子與次數，那一格顯示操作區（R51） */
  poke: { index: number; n: number }
  /** 改用 YouTube 網頁播放（R48） */
  onUseYoutubeWeb(index: number): void
  onDividerDrag(axis: Axis, index: number, pos: number, containerPx: number): void
  onDividerReset(axis: Axis, index: number, containerPx: number): void
  /** 自訂版型的分隔線（R170） */
  onTreeDividerDrag(d: TreeDivider, pos: number, containerPx: number): void
  onTreeDividerReset(d: TreeDivider, containerPx: number): void
  /** 編輯版型中（R170）：格子顯示編號與「左右切」「上下切」「刪除這格」 */
  editing: boolean
  onSplitCell(index: number, dir: SplitDir): void
  onRemoveCell(index: number): void
  /** 拖曳換位中：來源格與目前游標下的格子（R6） */
  move: { from: number; over: number | null } | null
  onMoveStart(index: number): void
  onMoveOver(index: number | null): void
  onMoveEnd(target: number | null): void
  onFocusAudio(index: number): void
  /** 循環播放的開關（R174） */
  onToggleLoop(index: number): void
  /** 在影片格子上按左鍵、右鍵的效果（R171） */
  cellClick: CellClick
  /** 左上角「這一格有聲音」的標示（R173） */
  audioIndicator: AudioIndicator
  onToggleMute(index: number): void
  onVolume(index: number, volume: number): void
  /** 處於「直接操作播放器」的格子（R3） */
  direct: number | null
  onDirect(index: number): void
  /** 網頁來源的顯示模式，依來源 id（R13、R14） */
  webModes: Record<number, WebMode>
  onWebMode(id: number, mode: WebMode): void
  onToggleWebMode(index: number): void
  onToggleAdblock(index: number): void
  getProgress(index: number): Progress | null
  onSeek(index: number, seconds: number): void
  /** 單格全螢幕的格位（R20） */
  solo: number | null
  onToggleSolo(index: number): void
  onTogglePlay(index: number): void
  onLoaded(id: number): void
  /** 網頁來源能不能上一頁／下一頁，依來源 id（R28） */
  navStates: Record<number, NavState>
  onNavState(id: number, state: NavState): void
  onNav(index: number, back: boolean): void
  /** 從清單拖曳中、游標下的格子（R21） */
  listOver: number | null
  isFavorite(url: string): boolean
  onToggleFavorite(index: number): void
  onQuality(index: number, quality: Quality): void
  getQualityOptions(index: number): number[]
  onCaptions(index: number, key: string | null): void
  /** 語音的選擇（R95） */
  onAudioLang(index: number, lang: string | null): void
  getAudioTracks(index: number): AudioMenu | null
  onBrightness(index: number, brightness: number): void
  /** 總亮度，和各格亮度相乘（R41） */
  masterBrightness: number
  getCaptionTracks(index: number): CaptionTrack[] | null
  /** YouTube 的播放方式（R88） */
  youtubeMethods: YouTubeMethods
  /** YouTube 格子目前的播放方式，依來源 id（R89） */
  ytModes: Record<number, YtMode>
  onYtMode(id: number, mode: YtMode): void
  /** 有格子從 yt-dlp 退回內嵌播放器（R90）或網頁（R103） */
  onYtFallback(kind: 'youtube' | 'web'): void
  /** 其他網站的播放方式（R102） */
  webMethod: WebMethod
  /** 按了「改用網頁」的來源 id（R103） */
  forcedWeb: ReadonlySet<number>
  onUseWebPage(index: number): void
  /** SponsorBlock（R161） */
  sponsorBlock: SponsorBlockSettings
  onSkipSegment(id: number, action: SkipAction): void
  /** 每一格的跳過提示，依來源 id */
  skipNotices: Record<number, { action: SkipAction; n: number }>
  onCancelSkip(index: number): void
  getSegments(index: number): SponsorSegment[]
  /** 工具列顯示中：最上面一列的跳過提示往下移 */
  toolbarShown: boolean
}

const FULL: FracRect = { x: 0, y: 0, w: 1, h: 1 }

/** 其他網站（R102 共用定義）：網頁來源，而且不是 YouTube 網站頁面、YouTube 網頁播放 */
export const isOtherSite = (s: Source) => !isYouTubeSite(s.url) && !s.youtubeWeb && !s.youtubePage

/** 隱藏的網頁來源不能用 display: none，<webview> 會因此重新載入，改成看不見（R4 AC3） */
const HIDDEN_WEB_STYLE: CSSProperties = { visibility: 'hidden', left: 0, top: 0, width: '100%', height: '100%' }

export function Grid(props: Props) {
  const { layout, ratios, slots, statuses, solo } = props
  // 單格全螢幕時放大的那一格填滿整個畫面，其他格不顯示（R20）
  const layoutRects = typeof layout === 'string' ? cellRects(layout, ratios) : treeRects(layout)
  const count = cellCount(layout)
  // 編輯版型時要知道格子區域的大小，判斷切開後會不會太小（R170）
  const gridRef = useRef<HTMLDivElement>(null)
  const [size, setSize] = useState({ width: 0, height: 0 })
  useEffect(() => {
    const el = gridRef.current
    if (!el) return
    const update = () => setSize({ width: el.clientWidth, height: el.clientHeight })
    update()
    const ro = new ResizeObserver(update)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])
  const editInfo = (index: number) => {
    if (!props.editing || typeof layout === 'string') return null
    const block = (dir: SplitDir): SplitBlock => splitBlocked(layout, index, dir, size.width, size.height)
    return { row: block('row'), col: block('col'), canRemove: count > 1 }
  }
  const rects = solo === null ? layoutRects : layoutRects.map((_, i) => (i === solo ? FULL : null))

  // 播放器依 id 排序並固定在同一層，換位或切換版型時只改位置，不搬動 DOM，所以不會重新載入
  // 保留在背景的來源頁面也放在同一層，回到前景時 id 不變，網頁不會重新載入（R63）
  const placed = slots
    .flatMap((source, index) =>
      source
        ? [{ source, index, parked: false }, ...(source.back ? [{ source: source.back, index, parked: true }] : [])]
        : []
    )
    .sort((a, b) => a.source.id - b.source.id)

  return (
    <div className="grid" ref={gridRef} style={props.hidden ? { visibility: 'hidden' } : undefined}>
      {placed.map(({ source, index, parked }) => {
        const visible = !props.hidden && !parked && isVisible(index, layout, solo)
        const common = {
          ref: (h: PlayerHandle | null) => props.registerPlayer(source.id, h),
          muted: source.muted || parked,
          // 不能放大音量的來源最多 100%，保存的值不變（R98）
          volume: effectiveVolume(source.volume, canBoost(source, props.ytModes[source.id])),
          autoplay: source.autoplay,
          active: visible,
          startAt: source.resume,
          onStatus: (s: PlayStatus, f?: Failure) => props.onStatus(source.id, s, f),
          onLoaded: () => props.onLoaded(source.id)
        }
        return (
          <div
            key={source.id}
            className="player-box"
            data-slot={parked ? undefined : index}
            data-parked={parked ? index : undefined}
            style={{
              ...(visible
                ? rectStyle(rects[index] ?? FULL)
                : parked && rects[index]
                  ? // 背景的來源頁面維持那一格的大小，網頁不會重新排版，回去時停在原本的捲動位置（R63）
                    { ...rectStyle(rects[index]!), visibility: 'hidden' as const }
                  : source.parsed.kind === 'web'
                    ? HIDDEN_WEB_STYLE
                    : { display: 'none' }),
              // 亮度只套在播放器上，格子的操作按鈕在另一層，不受影響（R40）
              filter: brightnessFilter(source.brightness, props.masterBrightness)
            }}
          >
            {props.queued.has(source.id) ? null : source.parsed.kind === 'youtube' ? (
              <YouTubeSource
                key={source.reloads}
                videoId={source.parsed.videoId}
                quality={source.quality}
                captions={source.captions}
                audioLang={source.audioLang ?? null}
                methods={props.youtubeMethods}
                onMode={(mode) => props.onYtMode(source.id, mode)}
                onFallback={() => props.onYtFallback('youtube')}
                sponsorBlock={props.sponsorBlock}
                onSkipSegment={(action) => props.onSkipSegment(source.id, action)}
                {...common}
              />
            ) : source.parsed.kind === 'web' && isOtherSite(source) ? (
              <WebSource
                key={source.reloads}
                url={source.parsed.url}
                adblock={source.adblock}
                mode={props.webModes[source.id] ?? 'video'}
                onModeChange={(mode) => props.onWebMode(source.id, mode)}
                onNavState={(s) => props.onNavState(source.id, s)}
                parked={parked}
                method={props.webMethod}
                forceWeb={props.forcedWeb.has(source.id)}
                quality={source.quality}
                audioLang={source.audioLang ?? null}
                onMode={(mode) => props.onYtMode(source.id, mode)}
                onFallback={() => props.onYtFallback('web')}
                {...common}
              />
            ) : source.parsed.kind === 'web' ? (
              <WebPlayer
                key={source.reloads}
                url={source.parsed.url}
                adblock={source.adblock}
                mode={props.webModes[source.id] ?? 'video'}
                onModeChange={(mode) => props.onWebMode(source.id, mode)}
                onNavState={(s) => props.onNavState(source.id, s)}
                onYouTubeVideo={isYouTubeSite(source.url) ? (url, from) => props.onYouTubeVideo(source.id, url, from) : undefined}
                parked={parked}
                pauseOnStart={!!source.youtubePage && !source.autoplay}
                {...common}
              />
            ) : (
              <VideoPlayer key={source.reloads} kind={source.parsed.kind} url={source.parsed.url} quality={source.quality} {...common} />
            )}
          </div>
        )
      })}

      {rects.map((r, index) => {
        if (!r) return null
        const source = slots[index]
        return (
          <Cell
            key={index}
            index={index}
            style={rectStyle(r)}
            topRow={r.y < EPS}
            source={source}
            status={source ? (props.queued.has(source.id) ? 'loading' : statuses[source.id]) : undefined}
            queued={!!source && props.queued.has(source.id)}
            retrying={source ? (props.retrying[source.id] ?? null) : null}
            failure={source ? props.failures[source.id] : undefined}
            ytMode={source ? props.ytModes[source.id] : undefined}
            onSubmitUrl={props.onSubmitUrl}
            onRemove={props.onRemove}
            onRetry={props.onRetry}
            onReload={props.onReload}
            onBack={props.onBack}
            onReturnToWeb={props.onReturnToWeb}
            onYouTubeMenu={props.onYouTubeMenu}
            onSkip={props.onSkip}
            skipNotice={source ? (props.skipNotices[source.id] ?? null) : null}
            onCancelSkip={props.onCancelSkip}
            getSegments={props.getSegments}
            toolbarShown={props.toolbarShown}
            poke={props.poke.index === index ? props.poke.n : 0}
            onUseYoutubeWeb={props.onUseYoutubeWeb}
            canMove={count > 1 && solo === null}
            singleView={count === 1 || solo !== null}
            edit={editInfo(index)}
            onSplit={props.onSplitCell}
            onRemoveCell={props.onRemoveCell}
            moving={props.move?.from === index}
            dropTarget={
              (props.move !== null && props.move.over === index && props.move.from !== index) || props.listOver === index
            }
            onMoveStart={props.onMoveStart}
            onMoveOver={props.onMoveOver}
            onMoveEnd={props.onMoveEnd}
            onFocusAudio={props.onFocusAudio}
            onToggleLoop={props.onToggleLoop}
            cellClick={props.cellClick}
            audioIndicator={props.audioIndicator}
            onToggleMute={props.onToggleMute}
            onVolume={props.onVolume}
            direct={props.direct === index}
            onDirect={props.onDirect}
            webMode={source ? (props.webModes[source.id] ?? 'video') : 'video'}
            onToggleWebMode={props.onToggleWebMode}
            onToggleAdblock={props.onToggleAdblock}
            onUseWebPage={props.onUseWebPage}
            isSolo={solo === index}
            favorite={source ? props.isFavorite(source.url) : false}
            onToggleFavorite={props.onToggleFavorite}
            onQuality={props.onQuality}
            getQualityOptions={props.getQualityOptions}
            onCaptions={props.onCaptions}
            onAudioLang={props.onAudioLang}
            getAudioTracks={props.getAudioTracks}
            onBrightness={props.onBrightness}
            getCaptionTracks={props.getCaptionTracks}
            onToggleSolo={props.onToggleSolo}
            onTogglePlay={props.onTogglePlay}
            nav={source ? props.navStates[source.id] : undefined}
            onNav={props.onNav}
            getProgress={props.getProgress}
            onSeek={props.onSeek}
          />
        )
      })}

      {solo === null &&
        typeof layout === 'string' &&
        dividers(layout, ratios).map((d) => (
          <Divider
            key={`${d.axis}-${d.index}`}
            def={d}
            onDrag={(pos, px) => props.onDividerDrag(d.axis, d.index, pos, px)}
            onReset={(px) => props.onDividerReset(d.axis, d.index, px)}
          />
        ))}
      {solo === null &&
        typeof layout !== 'string' &&
        treeDividers(layout).map((d) => (
          <Divider
            key={`${d.path.join('.')}-${d.index}`}
            def={d}
            onDrag={(pos, px) => props.onTreeDividerDrag(d, pos, px)}
            onReset={(px) => props.onTreeDividerReset(d, px)}
          />
        ))}
    </div>
  )
}
