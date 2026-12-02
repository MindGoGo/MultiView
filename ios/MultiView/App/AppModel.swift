import AVFoundation
import MediaPlayer
import MultiViewCore
import Observation
import UIKit
import WebKit

/// App 的狀態：版型、格子、聲音、播放器，以及設定檔與清單檔的保存（R123–R134）。
@MainActor
@Observable
final class AppModel {
    // MARK: 會保存的設定

    /// 設定的版型（固定或自訂，R175）。小螢幕時實際顯示的版型見 displayedLayout（R124）。
    private(set) var layout: LayoutChoice
    /// 自訂版型（R175），最多 5 個，iPhone 和 iPad 共用。
    private(set) var customLayouts: [CustomLayout]
    private(set) var ratios: [LayoutID: Ratios]
    private(set) var slots: Slots
    /// 總亮度（R41、R130）。
    private(set) var masterBrightness: Int
    /// YouTube 直播、一般影片的播放方式（R88、R135）。
    private(set) var youtubeMethods: YouTubeMethods
    /// 其他網站的播放方式（R102、R135）：網頁，或先用 yt-dlp。
    private(set) var webMethod: WebMethod
    /// SponsorBlock（R161）：yt-dlp 播放的 YouTube 一般影片自動跳過業配等片段。
    private(set) var sponsorBlock: SponsorBlockSettings
    /// 網頁格子目前的顯示方式（R13、R14），以來源的 id 為索引；不保存，重新開啟時從影片模式開始。
    private(set) var webModes: [Int: WebMode] = [:]
    /// 最愛、歷史、訂閱頻道（R141、R142）；存在清單檔，和設定檔分開。
    private(set) var lists: Lists
    /// 清單面板上次的那一邊和分頁（R58）。
    private(set) var listTab: ListTab

    // MARK: 畫面狀態（不保存）

    /// App 的畫面是不是大螢幕（規格第 3 節），由畫面回報。
    private(set) var isLarge = true
    /// 每個來源的播放狀態、進度、錯誤訊息，以來源的 id 為索引。
    private(set) var statuses: [Int: PlayStatus] = [:]
    private(set) var progress: [Int: PlaybackProgress] = [:]
    private(set) var errors: [Int: String] = [:]
    /// 每個來源的聲音軌選單（R135）；兩條以上的聲音軌才有。
    private(set) var audioMenus: [Int: AudioMenu] = [:]
    /// 每個來源的字幕選單（R131）；yt-dlp 播放、有字幕時才有。
    private(set) var captionMenus: [Int: CaptionMenu] = [:]
    /// 每個來源的 SponsorBlock 片段（進度條的色塊）與跳過提示（R161）。
    private(set) var sponsorSegments: [Int: [SponsorSegment]] = [:]
    private(set) var skipNotices: [Int: SkipNotice] = [:]
    /// 正在顯示操作列的格位（R127）。
    private(set) var activeCell: Int?
    /// 單格全螢幕時放大的格位（R20、R129）；不保存。
    private(set) var solo: Int?
    /// 拖曳換位中：被拖的格位，以及手指目前所在的格位（R125）。
    private(set) var swapFrom: Int?
    private(set) var swapOver: Int?
    private(set) var toolbarVisible = false
    /// 編輯自訂版型中（R175）。不保存。編輯中工具列一直顯示。
    private(set) var editingLayout = false
    /// 「刪除這個版型」的確認視窗開著（R175）。
    var confirmDeleteLayout = false
    /// 確認視窗要刪除的版型名稱：打開時記下，收起的動畫中標題才不會變成空的（R175 Review L4）。
    private(set) var deletingLayoutLabel = ""
    /// 畫面上方的提示文字，幾秒後自動消失。
    private(set) var toast: String?
    /// 目前使用的 yt-dlp 版本；還不知道時為 nil（R136）。
    private(set) var ytdlpVersion: String?
    /// 已經下載、重新開啟 App 後生效的版本。
    private(set) var ytdlpPendingVersion: String?
    private(set) var ytdlpUpdating = false
    /// 清單面板、設定畫面是不是開著。清單面板和 YouTube 小視窗用同一個位置，一次只開一個（R140）。
    var listPanelOpen = false {
        didSet {
            if listPanelOpen { hideCompanion() }
        }
    }
    /// YouTube 小視窗（R140）：是不是開著、目前的分頁、連結的格子（最後點過的 YouTube 格子）。
    private(set) var companionOpen = false
    private(set) var companionTab: CompanionTab = .search
    private(set) var companionCell: Int?
    /// 搜尋分頁點影片的方式（R162）：false 放進格子（原本的做法）；true 在小視窗裡直接看（網頁照常換頁、播放）。
    /// 是 App 自己的偏好設定（UserDefaults），不寫進和桌面版共用格式的設定檔。
    private(set) var companionBrowse = UserDefaults.standard.bool(forKey: AppModel.companionBrowseKey)
    /// 開啟 App 時，只有一格而且會上下排（iPhone 直向）就自動打開小視窗（R165）。App 自己的偏好設定（UserDefaults）。
    private(set) var companionOnLaunch = UserDefaults.standard.bool(forKey: AppModel.companionOnLaunchKey)
    /// 小視窗和影片上下排（R162：iPhone 直向、畫面上只有一格），由畫面回報。這時工具列照常自動隱藏；
    /// 點影片只出現格子的操作列，不出現上方的工具列（R163：工具列會蓋住大半部影片）。
    var companionStacked = false {
        didSet {
            // 編輯版型中工具列一直顯示（R175）
            if companionStacked, !oldValue, !editingLayout {
                toolbarVisible = false
            }
        }
    }
    /// 上下排時把小視窗往上拉成占滿畫面（R163）；往下拉回到上下排。關掉小視窗時重設。
    var companionExpanded = false
    /// 打開小視窗的話會上下排（iPhone 直向、只有一格），由畫面回報。這時在影片上往上滑就打開小視窗（R164）。
    var companionStackAvailable = false
    /// 上下排的小視窗正在打開（R167）：這時影片先停在畫面中間，RootView 再用動畫把影片移到上面。
    private(set) var companionOpening = false
    /// 每次上下排地打開小視窗加一（R167）：RootView 用來在打開的那一刻不做影片的動畫。
    private(set) var companionOpenSerial = 0
    /// 上下排的小視窗正在往下收起（R164）：收起的動畫中影片維持 16:9，小視窗離開後才放大回整個畫面。
    private(set) var companionClosingStacked = false
    /// 小視窗搜尋分頁的網頁（R162）：在這裡看影片時，App 要能暫停它。
    let companionBrowser = CompanionBrowser()
    var settingsOpen = false
    /// 從清單點了一筆、但沒有空格：等使用者選擇要取代哪一格（R64）。
    var pendingReplaceURL: String?

    // MARK: 內部

    @ObservationIgnored private var players: [Int: CellPlayer] = [:]
    /// 重新載入的網頁格子要沿用的顯示方式（以新來源的 id 為索引）。
    @ObservationIgnored private var pendingWebModes: [Int: WebMode] = [:]
    /// 訂閱頻道的最新影片與直播狀態（R142）。
    let subscriptions = SubscriptionStore()
    @ObservationIgnored private var titles: [Int: String] = [:]
    /// 設定檔裡這個版本還沒有畫面可以改的欄位，保存時原樣寫回。
    @ObservationIgnored private var baseSettings: Settings
    private let settingsURL: URL
    private let listsURL: URL
    /// 開啟 App 之後播放過的來源。還沒播放過的來源保留原本的觀看進度（R55）。
    @ObservationIgnored private var everPlayed: Set<Int> = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    /// 滑桿等彈出視窗開著時，操作列與工具列不自動隱藏。
    @ObservationIgnored private var controlsHeld = false
    /// 進入單格全螢幕時自動轉成了橫向，離開時要轉回直向。
    @ObservationIgnored private var rotatedForSolo = false
    /// 進入單格全螢幕前，`2` 版型是不是上下排列。全螢幕中按鉛筆時，複製的是回到分割畫面後看到的樣子（R175 Review M1）。
    @ObservationIgnored private var stackedBeforeSolo = false
    /// 畫面方向被固定了（工具列的旋轉按鈕）；圖示跟著改變。
    private(set) var orientationLocked = false
    /// 單格全螢幕（橫向）中打開小視窗時轉成了直向（R162：上面影片、下面小視窗），關掉小視窗時轉回橫向。
    @ObservationIgnored private var companionRotated = false
    /// 轉成直向之前的方向固定（nil 表示跟著裝置）；關掉小視窗、離開全螢幕時回到這個狀態。
    @ObservationIgnored private var companionRestoreLock: UIInterfaceOrientationMask?
    /// 小視窗的網頁開始播放影片時因此暫停的來源（R162）；關掉小視窗、切到其他分頁、改回「放進格子」時恢復播放。
    @ObservationIgnored private var companionPaused: Set<Int> = []

    /// 工具列的旋轉按鈕：轉成另一個方向並固定（關了自動旋轉也可以轉）；再按一次轉回來。
    func rotate() {
        rotatedForSolo = false
        companionRotated = false
        Orientation.lock(Orientation.isPortrait ? .landscape : .portrait)
        orientationLocked = true
        keepControlsVisible()
    }

    /// 解除固定，回到跟著裝置旋轉。
    func unlockOrientation() {
        companionRotated = false
        Orientation.lock(nil)
        orientationLocked = false
        keepControlsVisible()
    }

    /// 進入單格全螢幕時因此暫停的來源；離開時恢復播放。
    @ObservationIgnored private var soloPaused: Set<Int> = []
    /// 切到背景、或被其他 App 的聲音打斷時因此暫停的來源；回來時恢復播放。
    @ObservationIgnored private var backgroundPaused: Set<Int> = []
    @ObservationIgnored private var interruptionPaused: Set<Int> = []
    @ObservationIgnored private var inBackground = false
    /// 格子區域的大小與 `2` 版型是不是上下排列，由畫面回報（拖曳換位時用來找手指在哪一格）。
    @ObservationIgnored private var gridSize: CGSize = .zero
    /// `2` 版型是不是上下排列（小螢幕直向，R124）；版型圖示跟著畫。
    private(set) var gridStacked = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// 操作列與工具列在手指離開後多久隱藏（R127）。
    private static let controlsTimeout: Duration = .seconds(3)
    private static let toastTimeout: Duration = .seconds(3)
    /// 變更後多久寫入設定檔（R10 AC3：最晚 1 秒內）。
    private static let saveDelay: Duration = .milliseconds(300)
    /// 搜尋分頁點影片的方式（R162）存在 UserDefaults 的名稱。
    private static let companionBrowseKey = "companionBrowse"
    private static let companionOnLaunchKey = "companionOnLaunch"

    init(directory: URL? = nil) {
        let folder = directory ?? AppModel.defaultDirectory()
        settingsURL = folder.appendingPathComponent(FileStore.settingsFileName)
        listsURL = folder.appendingPathComponent(FileStore.listsFileName)

        let settings = FileStore.loadSettings(at: settingsURL)
        baseSettings = settings
        lists = FileStore.loadLists(at: listsURL)
        layout = settings.layout
        customLayouts = settings.customLayouts
        ratios = settings.ratios
        masterBrightness = settings.brightness
        youtubeMethods = AppModel.initialMethods(settings.youtubeMethods)
        webMethod = settings.webMethod
        sponsorBlock = settings.sponsorBlock
        listTab = settings.listTab
        // 還原的來源載入後維持暫停（R10 AC1）
        slots = SettingsBridge.restoreSlots(settings.slots)

        configureAudioSession()
        // 廣告阻擋的規則在背景準備（第一次開啟時要編譯，R138）
        AdBlocker.shared.prepare()
        observeAudioSession()
        configureRemoteCommands()
        startYtDlpAutoUpdate()
    }

    /// iOS 版預設用 yt-dlp 播放 YouTube（R135：實測拿得到 720p，而且原生播放器才能多格同時出聲）。
    /// 0.0.7 以前的版本沒有這個選項，設定檔裡存的是「內嵌播放器」，所以第一次改成預設值。
    private static func initialMethods(_ saved: YouTubeMethods) -> YouTubeMethods {
        let key = "youtubeMethodsDefaultApplied"
        if UserDefaults.standard.bool(forKey: key) {
            return saved
        }
        UserDefaults.standard.set(true, forKey: key)
        return YouTubeMethods(live: .ytdlp, vod: .ytdlp)
    }

    private static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("MultiView", isDirectory: true)
    }

    /// 多格可以同時出聲，不和其他 App 混音（R120、R128）。
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    // MARK: 版型

    /// 實際顯示的版型：小螢幕時 `2×2`、`3×3`、`1+3`、超過 4 格的自訂版型暫時用 `2` 顯示（R124、R175）。
    var displayedLayout: DisplayedLayout {
        ScreenRules.displayedLayout(layout, customs: customLayouts, isLarge: isLarge)
    }

    /// 畫面上的格數（不含單格全螢幕）。
    var visibleCount: Int {
        displayedLayout.cellCount
    }

    /// 畫面上只有一格（版型 `1` 或只有一格的自訂版型，R175）：小喇叭、上下排小視窗、換位的規則用。
    var isSingleCell: Bool {
        visibleCount == 1
    }

    var availableLayouts: [LayoutID] {
        ScreenRules.availableLayouts(isLarge: isLarge)
    }

    /// 工具列列出的自訂版型：小螢幕不列出超過 4 格的（R175）。
    var availableCustomLayouts: [CustomLayout] {
        ScreenRules.availableCustomLayouts(customLayouts, isLarge: isLarge)
    }

    func ratios(for layout: LayoutID) -> Ratios {
        ratios[layout] ?? Ratios.defaults(for: layout)
    }

    /// 每一格在格子區域裡的位置（0–1），依格子編號。
    func cellRects(_ shown: DisplayedLayout, stacked: Bool) -> [FracRect] {
        switch shown {
        case let .preset(layout): return LayoutMath.cellRects(layout, ratios(for: layout), stacked: stacked)
        case let .custom(custom): return LayoutTree.rects(custom.tree)
        }
    }

    func setScreen(isLarge: Bool) {
        guard self.isLarge != isLarge else { return }
        self.isLarge = isLarge
        pauseHiddenSources()
        // 變成小螢幕（iPad 分割畫面）、編輯中的版型超過 4 格而暫時用 `2` 顯示：離開編輯模式（R175）
        if editingLayout, case .preset = displayedLayout {
            finishEditLayout()
        }
    }

    func setLayout(_ layout: LayoutID) {
        setLayout(.preset(layout))
    }

    func setLayout(_ layout: LayoutChoice) {
        // 單格全螢幕時按版型：先回到分割畫面，再切換版型（R20 AC6）
        exitSolo()
        guard self.layout != layout else { return }
        // 編輯中選了其他版型：離開編輯模式（R175）
        finishEditLayout()
        self.layout = layout
        pauseHiddenSources()
        if let activeCell, !isVisible(activeCell) {
            self.activeCell = nil
        }
        let hidden = SlotRules.hiddenCount(slots, cellCount: visibleCount)
        if hidden > 0 {
            showToast("有 \(hidden) 個來源暫時隱藏")
        }
        scheduleSave()
    }

    // MARK: 自訂版型（R175）

    /// 編輯中的自訂版型；不在編輯模式、或畫面上不是自訂版型時為 nil。
    var editingCustom: CustomLayout? {
        guard editingLayout, case let .custom(custom) = displayedLayout else { return nil }
        return custom
    }

    /// 工具列的鉛筆：編輯目前的自訂版型；目前是固定版型時，先把畫面上看到的樣子複製成新的自訂版型。
    /// 單格全螢幕時先回到分割畫面；小視窗上下排時先關掉小視窗（格子區域太小，切不開）。
    func startEditLayout() {
        // 已經有 5 個、不能建立新的：只提示，不離開全螢幕、不關小視窗
        if case .preset = displayedLayout, customLayouts.count >= LayoutTree.maxCustomLayouts {
            showToast("自訂版型最多 \(LayoutTree.maxCustomLayouts) 個，請先刪除一個")
            keepControlsVisible()
            return
        }
        // 全螢幕中：`gridStacked` 是全螢幕時的值，轉回原本的方向、重新排版要等一下，用進入全螢幕前記下的值
        let stacked = solo != nil ? stackedBeforeSolo : gridStacked
        exitSolo()
        if companionStacked {
            hideCompanion()
        }
        if case let .preset(preset) = displayedLayout {
            let id = LayoutTree.nextCustomID(customLayouts)
            let tree = LayoutTree.presetToTree(preset, ratios(for: preset), stacked: stacked)
            customLayouts.append(CustomLayout(id: id, tree: tree))
            layout = .custom(id)
            showToast("已建立「\(LayoutTree.label(id))」")
            scheduleSave()
        }
        guard !editingLayout else { return }
        editingLayout = true
        cancelSwap()
        activeCell = nil
        // 編輯中工具列一直顯示（完成、刪除這個版型）
        hideTask?.cancel()
        toolbarVisible = true
    }

    /// 完成（也用於選了其他版型、打開小視窗）。
    func finishEditLayout() {
        guard editingLayout else { return }
        editingLayout = false
        confirmDeleteLayout = false
        keepControlsVisible()
    }

    /// 第 index 格能不能往 dir 切開；可以時回傳 nil。
    func splitBlock(_ index: Int, _ dir: SplitDir) -> LayoutTree.SplitBlock? {
        guard let custom = editingCustom else { return .small }
        return LayoutTree.splitBlocked(
            custom.tree, index, dir, width: gridSize.width, height: gridSize.height,
            maxCells: ScreenRules.maxCustomCells(isLarge: isLarge)
        )
    }

    /// 左右切／上下切：新的空白格在右邊（下面），影片跟著原本的格子走。不能切時提示原因。
    func splitCell(_ index: Int, _ dir: SplitDir) {
        guard let custom = editingCustom else { return }
        switch splitBlock(index, dir) {
        case .max:
            showToast(isLarge ? "最多 \(LayoutTree.maxCells) 格" : "小畫面最多 \(ScreenRules.smallMaxCustomCells) 格")
            return
        case .small:
            showToast("這一格太小，不能再切")
            return
        case nil:
            break
        }
        let before = slots
        updateCustomTree(custom.id, LayoutTree.splitCell(custom.tree, index, dir))
        slots = LayoutTree.slotsAfterSplit(slots, index, count: custom.cellCount)
        followSources(before)
        scheduleSave()
    }

    /// 刪除這格：空間交給相鄰的格子，這一格的影片變成暫時隱藏的來源。
    func removeCell(_ index: Int) {
        guard let custom = editingCustom, (0..<custom.cellCount).contains(index) else { return }
        guard custom.cellCount > 1 else {
            showToast("至少要有 1 格")
            return
        }
        let before = slots
        let hadSource = slots.indices.contains(index) && slots[index] != nil
        let tree = LayoutTree.removeCell(custom.tree, index)
        updateCustomTree(custom.id, tree)
        slots = LayoutTree.slotsAfterRemove(slots, index, count: LayoutTree.cellCount(tree))
        followSources(before)
        pauseHiddenSources()
        if hadSource {
            showToast("有 \(SlotRules.hiddenCount(slots, cellCount: visibleCount)) 個來源暫時隱藏")
        }
        scheduleSave()
    }

    /// 「刪除這個版型」：先跳出確認視窗。
    func requestDeleteLayout() {
        if let custom = editingCustom {
            deletingLayoutLabel = custom.label
            confirmDeleteLayout = true
        }
    }

    /// 確認刪除：換回預設版型 `2×2`，離開編輯模式。
    func deleteLayout() {
        confirmDeleteLayout = false
        guard let custom = editingCustom else { return }
        finishEditLayout()
        customLayouts.removeAll { $0.id == custom.id }
        layout = .default
        pauseHiddenSources()
        if let activeCell, !isVisible(activeCell) {
            self.activeCell = nil
        }
        let hidden = SlotRules.hiddenCount(slots, cellCount: visibleCount)
        showToast(hidden > 0 ? "已刪除「\(custom.label)」，有 \(hidden) 個來源暫時隱藏" : "已刪除「\(custom.label)」")
        scheduleSave()
    }

    /// 拖曳自訂版型的分隔線（編輯模式內外都可以）。pos：在格子區域裡的位置（0–1）；length：這個方向的長度（pt）。
    func moveTreeDivider(_ divider: TreeDivider, to pos: Double, length: Double) {
        guard case let .custom(custom) = displayedLayout else { return }
        updateCustomTree(custom.id, LayoutTree.moveDivider(custom.tree, divider, to: pos, containerLength: length))
        scheduleSave()
    }

    /// 雙擊自訂版型的分隔線：這條邊界回到這一組平分的位置。
    func resetTreeDivider(_ divider: TreeDivider, length: Double) {
        guard case let .custom(custom) = displayedLayout else { return }
        updateCustomTree(custom.id, LayoutTree.resetDivider(custom.tree, divider, containerLength: length))
        scheduleSave()
    }

    private func updateCustomTree(_ id: String, _ tree: LayoutNode) {
        guard let position = customLayouts.firstIndex(where: { $0.id == id }) else { return }
        customLayouts[position].tree = tree
    }

    /// 切開、刪除格子後：最後點過的格子、小視窗連結的格子跟著它的影片走；連結的是空白格時清掉。
    private func followSources(_ before: Slots) {
        func follow(_ index: Int?) -> Int? {
            guard let index, before.indices.contains(index), let id = before[index]?.id else { return nil }
            return slots.firstIndex { $0?.id == id }
        }
        activeCell = follow(activeCell)
        companionCell = follow(companionCell)
        solo = follow(solo)
    }

    func moveDivider(layout: LayoutID, axis: TrackAxis, index: Int, to position: Double, min: Double) {
        var current = ratios(for: layout)
        if axis == .cols {
            current.cols = LayoutMath.moveDivider(current.cols, index: index, to: position, min: min)
        } else {
            current.rows = LayoutMath.moveDivider(current.rows, index: index, to: position, min: min)
        }
        ratios[layout] = current
        scheduleSave()
    }

    func resetDivider(layout: LayoutID, axis: TrackAxis, index: Int, min: Double) {
        var current = ratios(for: layout)
        if axis == .cols {
            current.cols = LayoutMath.resetDivider(current.cols, index: index, min: min)
        } else {
            current.rows = LayoutMath.resetDivider(current.rows, index: index, min: min)
        }
        ratios[layout] = current
        scheduleSave()
    }

    func isVisible(_ index: Int) -> Bool {
        SlotRules.isVisible(index, cellCount: visibleCount, solo: solo)
    }

    // MARK: 單格全螢幕（R20、R129）

    /// 這一格占滿畫面，其他顯示中、正在播放的來源暫停。
    func enterSolo(_ index: Int) {
        guard solo == nil, slots.indices.contains(index), slots[index] != nil, isVisible(index) else { return }
        // 上下排時按全螢幕：關掉小視窗，照常轉成橫向的全螢幕（R164；R162 原本是不轉，看起來像沒有作用）
        if companionStacked {
            hideCompanion()
        }
        stackedBeforeSolo = gridStacked
        // iPhone 直向時轉成橫向（關了自動旋轉也一樣），離開時轉回來
        if UIDevice.current.userInterfaceIdiom == .phone, Orientation.locked == nil, Orientation.isPortrait {
            rotatedForSolo = true
            Orientation.lock(.landscape)
        }
        soloPaused = []
        for (position, source) in slots.enumerated() {
            guard let source, position != index, isVisible(position), statuses[source.id] == .playing else { continue }
            soloPaused.insert(source.id)
            players[source.id]?.pause()
        }
        solo = index
        cancelSwap()
        showControls(for: index)
        updatePictureInPicture()
    }

    /// 回到分割畫面；只有進入時正在播放的其他來源恢復播放。
    func exitSolo() {
        guard solo != nil else { return }
        solo = nil
        if rotatedForSolo {
            // 進入時是直向：轉回直向，再回到跟著裝置
            rotatedForSolo = false
            companionRotated = false
            Orientation.lock(.portrait)
            Orientation.lock(nil)
        } else if companionRotated {
            // 進入時是橫向、打開小視窗時轉成了直向（R162）：回到原本的方向固定（旋轉按鈕固定的方向，或跟著裝置）
            companionRotated = false
            Orientation.lock(companionRestoreLock)
        }
        for id in soloPaused {
            players[id]?.play()
        }
        soloPaused = []
        keepControlsVisible()
        updatePictureInPicture()
    }

    func toggleSolo(_ index: Int) {
        // 上下排時（R164）：全螢幕按鈕一律是「關掉小視窗、橫向全螢幕」。
        // 全螢幕中打開小視窗轉成直向的，關掉小視窗就轉回橫向的全螢幕
        if companionStacked, solo != nil {
            hideCompanion()
            return
        }
        if solo == nil {
            enterSolo(index)
        } else {
            exitSolo()
        }
    }

    // MARK: 拖曳換位（R125）

    /// 可不可以換位：只有一格、小螢幕的暫時版型、單格全螢幕、編輯版型時不行。
    var canSwap: Bool {
        solo == nil && !editingLayout && displayedLayout.choice == layout && !isSingleCell
    }

    func setGrid(size: CGSize, stacked: Bool) {
        gridSize = size
        if gridStacked != stacked {
            gridStacked = stacked
        }
    }

    func beginSwap(from index: Int) {
        guard canSwap, slots.indices.contains(index), slots[index] != nil else { return }
        swapFrom = index
        swapOver = index
        holdControls(true)
    }

    /// location：手指在格子區域裡的位置。
    func updateSwap(location: CGPoint) {
        guard swapFrom != nil, gridSize.width > 0, gridSize.height > 0 else { return }
        let x = location.x / gridSize.width
        let y = location.y / gridSize.height
        let rects = cellRects(displayedLayout, stacked: gridStacked)
        let over = rects.firstIndex { x >= $0.x && x < $0.x + $0.w && y >= $0.y && y < $0.y + $0.h }
        if swapOver != over {
            swapOver = over
        }
    }

    /// 放開：和手指所在的格子互換。放開在原本的格子或格子以外不發生變化（R6 AC3）。
    func endSwap() {
        defer { cancelSwap() }
        guard let from = swapFrom, let over = swapOver, from != over else { return }
        slots = SlotRules.swap(slots, from, over)
        if activeCell == from {
            activeCell = over
        }
        if companionCell == from {
            companionCell = over
        } else if companionCell == over {
            companionCell = from
        }
        scheduleSave()
    }

    func cancelSwap() {
        guard swapFrom != nil else { return }
        swapFrom = nil
        swapOver = nil
        holdControls(false)
    }

    // MARK: 來源

    /// 在格子放入網址（R126）。成功回傳 nil，失敗回傳要顯示的訊息。
    /// 已經有影片的格子是更換網址：保留靜音、音量、亮度（R2 AC8）。
    @discardableResult
    func setSource(_ text: String, at index: Int) -> String? {
        let url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard slots.indices.contains(index), let parsed = SourceParser.parse(url) else {
            return ListError.unsupported.message
        }
        var source = CellSource(url: url, parsed: parsed, autoplay: true, record: true)
        if let old = slots[index] {
            source.muted = old.muted
            source.volume = old.volume
            source.brightness = old.brightness
            // 字幕的選擇也沿用，新的影片依 R31 的規則找同一種語言（和桌面版相同）
            source.captions = old.captions
            releasePlayer(old.id)
        } else {
            // 已經有顯示中的來源有聲音時，新來源靜音（R7 AC1）
            source.muted = AudioRules.initialMuted(slots, cellCount: visibleCount)
        }
        slots = SlotRules.set(slots, index, source)
        scheduleSave()
        return nil
    }

    func removeSource(at index: Int) {
        guard slots.indices.contains(index), let source = slots[index] else { return }
        // 單格全螢幕時移除：回到分割畫面（R20 AC7）
        if solo == index {
            exitSolo()
        }
        releasePlayer(source.id)
        slots = SlotRules.set(slots, index, nil)
        if activeCell == index {
            activeCell = nil
        }
        scheduleSave()
    }

    /// 這個來源的播放器；第一次要用時才建立，之後沿用同一個。
    ///
    /// 只替目前還在格子裡的來源建立播放器。格子換成別的影片、或被移除時，畫面在更新的那一瞬間
    /// 可能還會畫一次舊的格子；這時如果建立播放器，舊影片會在背景重新載入、出聲，卻不在任何格子裡
    /// （2026-11-14 實測：從 YouTube 小視窗換影片時，被換掉的影片在背景重新播放）。
    func player(for source: CellSource) -> CellPlayer {
        if let player = players[source.id] {
            return player
        }
        guard slots.contains(where: { $0?.id == source.id }) else {
            return InertPlayer.shared
        }
        let player = makePlayer(source)
        let id = source.id
        player.onUpdate = { [weak self] update in
            self?.apply(update, id: id)
        }
        players[id] = player
        return player
    }

    private func makePlayer(_ source: CellSource) -> CellPlayer {
        switch source.parsed {
        case .youtube(let videoID):
            let player = YouTubeSourcePlayer(videoID: videoID, source: source, methods: youtubeMethods, sponsorBlock: sponsorBlock)
            player.onFallback = { [weak self] reason in
                self?.showToast("yt-dlp 無法播放，已改用內嵌播放器")
                self?.updateYtDlpAfterFailure(reason)
            }
            return player
        case .hls(let href):
            if let url = URL(string: href) {
                return NativePlayer(url: url, source: source, adaptive: true)
            }
        case .mp4(let href):
            if let url = URL(string: href) {
                return NativePlayer(url: url, source: source)
            }
        case .web(let href):
            if let url = URL(string: href) {
                return makeWebPlayer(url: url, source: source)
            }
        }
        // 網址判斷通過但系統無法使用的網址：顯示成空白的網頁
        return makeWebPlayer(url: URL(string: "about:blank") ?? URL(fileURLWithPath: "/"), source: source)
    }

    /// 網頁格子（R137）。YouTube 網站頁面以整頁模式顯示，點了影片就把這一格換成那部影片（R57）。
    private func makeWebPlayer(url: URL, source: CellSource) -> CellPlayer {
        let youtubeSite = SourceParser.isYouTubeSite(source.url)
        // 切換廣告阻擋而重新載入時，沿用切換前的顯示方式
        let mode: WebMode = pendingWebModes.removeValue(forKey: source.id) ?? (youtubeSite ? .page : .video)
        let id = source.id
        let player = WebSourcePlayer(url: url, source: source, mode: mode, interceptYouTube: youtubeSite, method: webMethod)
        // 播放器是在畫格子的時候建立的，畫面更新中不能改狀態，所以晚一點再記下顯示方式
        Task { [weak self] in
            guard let self, self.webModes[id] == nil else { return }
            self.webModes[id] = mode
        }
        player.onModeChange = { [weak self] mode in
            self?.webModes[id] = mode
        }
        player.onNotice = { [weak self] text in
            self?.showToast(text)
        }
        player.onYouTubeVideo = { [weak self] href in
            guard let self, let index = self.slots.firstIndex(where: { $0?.id == id }) else { return }
            if let message = self.setSource(href, at: index) {
                self.showToast(message)
            }
        }
        return player
    }

    // MARK: 網頁格子（R137、R138）

    /// 這一格現在顯示的是網頁（不是用 yt-dlp 播放、也不是解析中）時，回傳它的顯示方式。
    func webMode(of source: CellSource) -> WebMode? {
        guard source.parsed.kind == .web, let mode = webModes[source.id],
              (players[source.id] as? WebSourcePlayer)?.webPage != nil
        else { return nil }
        return mode
    }

    /// 這一格的手指操作直接交給網頁（整頁模式）。
    func isInteractive(_ source: CellSource) -> Bool {
        webMode(of: source) == .page
    }

    /// 「顯示整個網頁」／「只顯示影片」（R14）。
    func toggleWebMode(_ index: Int) {
        guard slots.indices.contains(index), let source = slots[index],
              let page = (players[source.id] as? WebSourcePlayer)?.webPage
        else { return }
        if page.mode == .page {
            page.requestVideoMode()
        } else {
            page.setMode(.page)
            webModes[source.id] = .page
        }
        keepControlsVisible()
    }

    /// 廣告阻擋的開關（R17、R138）：只影響這一格，網頁重新載入。
    func toggleAdblock(_ index: Int) {
        guard slots.indices.contains(index), let old = slots[index], old.parsed.kind == .web else { return }
        var next = CellSource(url: old.url, parsed: old.parsed, autoplay: statuses[old.id]?.showsPause ?? old.autoplay)
        next.muted = old.muted
        next.volume = old.volume
        next.brightness = old.brightness
        next.adblock = !old.adblock
        next.audioLang = old.audioLang
        next.captions = old.captions
        next.backURL = old.backURL
        if let mode = webModes[old.id] {
            pendingWebModes[next.id] = mode
        }
        releasePlayer(old.id)
        slots[index] = next
        showToast(next.adblock ? "廣告阻擋：開" : "廣告阻擋：關")
        keepControlsVisible()
        scheduleSave()
    }

    /// 改變其他網站的播放方式（R102）：網頁格子重新載入。
    func setWebMethod(_ method: WebMethod) {
        guard method != webMethod else { return }
        webMethod = method
        for (index, source) in slots.enumerated() {
            guard var source, source.parsed.kind == .web, !SourceParser.isYouTubeSite(source.url), players[source.id] != nil else { continue }
            source.autoplay = statuses[source.id]?.showsPause ?? false
            releasePlayer(source.id)
            slots[index] = source
        }
        scheduleSave()
    }

    private func releasePlayer(_ id: Int) {
        players[id]?.shutdown()
        players[id] = nil
        statuses[id] = nil
        progress[id] = nil
        errors[id] = nil
        audioMenus[id] = nil
        captionMenus[id] = nil
        sponsorSegments[id] = nil
        skipNotices[id] = nil
        titles[id] = nil
        everPlayed.remove(id)
        webModes[id] = nil
    }

    private func apply(_ update: PlayerUpdate, id: Int) {
        guard players[id] != nil else { return }
        if statuses[id] != update.status {
            statuses[id] = update.status
            updateIdleTimer()
            updatePictureInPicture()
        }
        if progress[id] != update.progress {
            progress[id] = update.progress
        }
        if errors[id] != update.errorMessage {
            errors[id] = update.errorMessage
        }
        if audioMenus[id] != update.audio {
            audioMenus[id] = update.audio
        }
        if captionMenus[id] != update.captions {
            captionMenus[id] = update.captions
        }
        let segments = update.sponsorSegments.isEmpty ? nil : update.sponsorSegments
        if sponsorSegments[id] != segments {
            sponsorSegments[id] = segments
        }
        if skipNotices[id] != update.skipNotice {
            skipNotices[id] = update.skipNotice
        }
        if let title = update.title {
            titles[id] = title
        }
        if update.status == .playing {
            everPlayed.insert(id)
        }
        if update.status == .playing || update.status == .paused {
            recordHistoryIfNeeded(id: id)
        }
    }

    /// 使用者放入的來源，第一次成功載入時記錄到歷史（R23）。
    private func recordHistoryIfNeeded(id: Int) {
        guard let index = slots.firstIndex(where: { $0?.id == id }), var source = slots[index], source.record else { return }
        source.record = false
        slots[index] = source
        let now = Date().timeIntervalSince1970 * 1000
        lists = ListRules.recordHistory(lists, url: source.url, title: titles[id], now: now)
        saveLists()
    }

    // MARK: YouTube 小視窗（R140）

    func toggleCompanion() {
        if companionOpen {
            closeCompanion()
        } else {
            // 編輯版型中打開小視窗：先離開編輯模式（上下排時格子區域會縮小，切不開，R175）
            finishEditLayout()
            listPanelOpen = false
            if companionSource == nil {
                // 還沒點過 YouTube 的格子：先連結第一個顯示中的 YouTube 格子
                companionCell = slots.indices.first { isVisible($0) && slots[$0]?.parsed.kind == .youtube }
            }
            companionOpen = true
            if companionStackAvailable {
                // 上下排地打開（R167）：影片從畫面中間往上移，和小視窗從下往上同時動
                companionOpening = true
                companionOpenSerial += 1
            }
            // iPhone 單格全螢幕（橫向）中打開：轉成直向，上面影片、下面小視窗（R162）；關掉小視窗時轉回橫向
            if solo != nil, UIDevice.current.userInterfaceIdiom == .phone, !Orientation.isPortrait {
                companionRotated = true
                companionRestoreLock = Orientation.locked
                Orientation.lock(.portrait)
            }
        }
        keepControlsVisible()
    }

    /// 打開小視窗的動畫開始後由 RootView 呼叫（R167）。
    func endCompanionOpening() {
        companionOpening = false
    }

    func closeCompanion() {
        hideCompanion()
    }

    func setCompanionOnLaunch(_ value: Bool) {
        guard companionOnLaunch != value else { return }
        companionOnLaunch = value
        UserDefaults.standard.set(value, forKey: AppModel.companionOnLaunchKey)
    }

    /// 開啟 App 後第一次量到畫面大小時呼叫（R165）：設定打開、而且會上下排（iPhone 直向、只有一格）就打開小視窗。
    func openCompanionOnLaunchIfNeeded() {
        guard companionOnLaunch, !companionOpen, companionStackAvailable else { return }
        toggleCompanion()
    }

    /// 在影片上往上滑（R164）：會上下排而且小視窗沒開時打開小視窗。
    func swipeUpCell() {
        guard !companionOpen, companionStackAvailable, !editingLayout else { return }
        toggleCompanion()
    }

    /// 關掉小視窗：網頁裡的影片暫停，因此暫停的格子恢復播放；全螢幕中打開時轉成了直向的，轉回橫向。
    private func hideCompanion() {
        guard companionOpen else { return }
        if companionStacked {
            companionClosingStacked = true
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                self?.companionClosingStacked = false
            }
        }
        companionOpen = false
        companionExpanded = false
        stopCompanionMedia()
        if companionRotated {
            companionRotated = false
            if solo != nil {
                Orientation.lock(.landscape)
                // 原本跟著裝置：轉回橫向後再解除固定（和離開全螢幕時轉回直向的做法相同）
                if companionRestoreLock == nil, !rotatedForSolo {
                    Orientation.lock(nil)
                }
            }
        }
    }

    func selectCompanionTab(_ tab: CompanionTab) {
        guard companionTab != tab else { return }
        // 離開搜尋分頁：在那裡看的影片暫停（看不到的網頁不出聲）
        if companionTab == .search {
            stopCompanionMedia()
        }
        companionTab = tab
    }

    /// 搜尋分頁點影片的方式（R162）：放進格子或在這裡看。
    func setCompanionBrowse(_ browse: Bool) {
        guard companionBrowse != browse else { return }
        companionBrowse = browse
        UserDefaults.standard.set(browse, forKey: AppModel.companionBrowseKey)
        if !browse {
            stopCompanionMedia()
        }
    }

    /// 小視窗開著、在搜尋分頁、而且是「在這裡看」。
    var companionBrowsing: Bool {
        companionOpen && companionBrowse && companionTab == .search
    }

    /// 小視窗的網頁開始播放有聲音的影片（R162）：正在播放的格子暫停，一次只聽一個。
    func companionMediaStarted() {
        guard companionBrowsing else { return }
        let playing = playingSourceIDs()
        guard !playing.isEmpty else { return }
        companionPaused.formUnion(playing)
        for id in playing {
            players[id]?.pause()
        }
    }

    /// 小視窗的網頁裡的影片暫停；因為它而暫停的格子恢復播放。
    private func stopCompanionMedia() {
        companionBrowser.pauseMedia()
        let paused = companionPaused
        companionPaused = []
        guard !paused.isEmpty, !inBackground else { return }
        // 網頁播放過影片後，再確認一次 App 的音訊設定（多格同時出聲、不和其他 App 混音）
        configureAudioSession()
        for id in paused {
            players[id]?.play()
        }
    }

    /// 在這裡看的影片放進格子（R162 的「放進格子」按鈕）：網頁裡的影片先暫停。
    func companionPushCurrent(_ href: String) {
        companionBrowser.pauseMedia()
        companionPaused = []
        companionOpenVideo(href, replaceLinkedCell: false)
    }

    /// 連結的格子裡的 YouTube 來源；格子被移除或換成別種來源時為 nil。
    private var companionSource: CellSource? {
        guard let cell = companionCell, slots.indices.contains(cell), let source = slots[cell],
              source.parsed.kind == .youtube
        else { return nil }
        return source
    }

    var companionVideoID: String? {
        guard case .youtube(let videoID)? = companionSource?.parsed else { return nil }
        return videoID
    }

    var companionTitle: String? {
        companionSource.flatMap { titles[$0.id] }
    }

    /// 在小視窗裡點了影片連結（R79、R80、R82）。
    /// replaceLinkedCell：推薦、留言分頁是換掉連結的格子；搜尋分頁是放進空格（沒有空格時詢問）。
    func companionOpenVideo(_ href: String, replaceLinkedCell: Bool) {
        guard let action = CompanionRules.linkAction(href: href, currentVideoID: replaceLinkedCell ? companionVideoID : nil) else { return }
        switch action {
        case .seek(let seconds):
            if let source = companionSource {
                players[source.id]?.seek(to: seconds)
            }
        case .play(let url):
            if replaceLinkedCell, let cell = companionCell, companionSource != nil {
                if let message = setSource(url, at: cell) {
                    showToast(message)
                }
            } else if let index = SlotRules.firstEmptyVisible(slots, cellCount: visibleCount, solo: solo) {
                if let message = setSource(url, at: index) {
                    showToast(message)
                } else {
                    companionCell = index
                }
            } else {
                pendingReplaceURL = url
            }
        }
    }

    // MARK: 清單（R141）

    private func saveLists() {
        try? FileStore.saveLists(lists, to: listsURL)
    }

    func setListTab(_ tab: ListTab) {
        guard listTab != tab else { return }
        listTab = tab
        scheduleSave()
    }

    func isFavorite(_ source: CellSource) -> Bool {
        ListRules.isFavorite(lists, url: source.url)
    }

    /// 操作列的星號：加入或移出最愛（R22）。名稱用影片的標題。
    func toggleFavorite(_ index: Int) {
        guard slots.indices.contains(index), let source = slots[index] else { return }
        if ListRules.isFavorite(lists, url: source.url) {
            lists = ListRules.removeFavorite(lists, url: source.url)
            showToast("已從最愛移除")
        } else {
            let name = ListRules.defaultName(url: source.url, title: titles[source.id])
            switch ListRules.addFavorite(lists, url: source.url, name: name, now: Date().timeIntervalSince1970 * 1000) {
            case .success(let next):
                lists = next
                showToast("已加入最愛")
            case .failure(let error):
                showToast(error.message)
            }
        }
        saveLists()
        keepControlsVisible()
    }

    /// 點清單的一筆：放進第一個顯示中的空格；沒有空格時讓使用者選擇要取代哪一格（R21、R64）。
    func openFromList(_ url: String) {
        if let index = SlotRules.firstEmptyVisible(slots, cellCount: visibleCount, solo: solo) {
            if let message = setSource(url, at: index) {
                showToast(message)
            } else {
                listPanelOpen = false
            }
        } else {
            pendingReplaceURL = url
        }
    }

    /// 從其他 App 送進來的網址（R126）：放進第一個顯示中的空格；沒有空格時讓使用者選擇要取代哪一格。
    func openExternalLink(_ link: String) {
        guard let target = ExternalLink.target(of: link) else { return }
        guard SourceParser.parse(target) != nil else {
            showToast(ListError.unsupported.message)
            return
        }
        exitSolo()
        if let index = SlotRules.firstEmptyVisible(slots, cellCount: visibleCount, solo: solo) {
            if let message = setSource(target, at: index) {
                showToast(message)
            } else {
                showToast("已放進第 \(index + 1) 格")
            }
        } else {
            pendingReplaceURL = target
        }
    }

    /// 目前顯示中、可以被取代的格位。
    var visibleSlotIndices: [Int] {
        slots.indices.filter { isVisible($0) }
    }

    func replaceSlot(_ index: Int, with url: String) {
        if let message = setSource(url, at: index) {
            showToast(message)
        } else {
            listPanelOpen = false
        }
    }

    /// 編輯清單的一筆；失敗時回傳要顯示的訊息（R21）。
    func editListItem(kind: ListKind, index: Int, url: String, name: String) -> String? {
        switch ListRules.editItem(lists, kind: kind, index: index, url: url, name: name) {
        case .success(let next):
            lists = next
            saveLists()
            return nil
        case .failure(let error):
            return error.message
        }
    }

    func deleteListItem(kind: ListKind, index: Int) {
        lists = ListRules.deleteItem(lists, kind: kind, index: index)
        saveLists()
    }

    func clearHistory(group: ListGroup) {
        lists = ListRules.clearHistory(lists, group: group)
        saveLists()
    }

    // MARK: 訂閱頻道（R142）

    /// 加入頻道：貼上頻道網址或影片網址（加入那部影片的頻道）。成功回傳 nil，失敗回傳要顯示的訊息（R59）。
    func addChannel(_ input: String) async -> String? {
        let notFound = "找不到這個頻道"
        guard let lookup = YouTubeFeed.channelLookup(input),
              let html = await subscriptions.fetchText(lookup.page),
              let info = YouTubeFeed.extractChannelInfo(html: html, kind: lookup.kind)
        else { return notFound }
        let now = Date().timeIntervalSince1970 * 1000
        switch ListRules.addChannel(lists, id: info.id, name: info.name, url: Channel.pageURL(id: info.id), now: now) {
        case .success(let next):
            lists = next
            saveLists()
            return nil
        case .failure(let error):
            return error.message
        }
    }

    func removeChannel(_ id: String) {
        lists = ListRules.removeChannel(lists, id: id)
        subscriptions.forget(id)
        saveLists()
    }

    /// 匯入 Google Takeout 的訂閱檔（subscriptions.csv），回傳要顯示的結果（R61）。
    func importTakeout(_ text: String) -> String {
        guard let channels = YouTubeFeed.parseTakeoutCSV(text) else {
            return "這個檔案不是 YouTube 訂閱清單"
        }
        let result = ListRules.addChannels(lists, channels, now: Date().timeIntervalSince1970 * 1000)
        lists = result.lists
        saveLists()
        return "已匯入 \(result.added) 個頻道（略過 \(result.skipped) 個已訂閱）"
    }

    // MARK: 匯入桌面版的設定與清單（R144）

    /// 用匯入的設定取代目前的版型、格子、聲音、亮度、播放方式。匯入後所有格子維持暫停。
    func importSettings(_ settings: Settings) {
        exitSolo()
        for source in slots.compactMap({ $0 }) {
            releasePlayer(source.id)
        }
        activeCell = nil
        finishEditLayout()
        layout = settings.layout
        customLayouts = settings.customLayouts
        ratios = settings.ratios
        masterBrightness = settings.brightness
        youtubeMethods = settings.youtubeMethods
        webMethod = settings.webMethod
        sponsorBlock = settings.sponsorBlock
        listTab = settings.listTab
        slots = SettingsBridge.restoreSlots(settings.slots)
        var base = settings
        base.slots = SettingsBridge.saveSlots(slots)
        baseSettings = base
        saveNow()
    }

    /// 把匯入的清單合併進目前的清單，回傳新增了幾筆。
    func importLists(_ imported: Lists) -> ListsImport.Summary {
        let result = ListsImport.merge(current: lists, imported: imported)
        lists = result.lists
        saveLists()
        return result.summary
    }

    /// 清除網站資料（Cookie、登入狀態，R139）。
    func clearWebsiteData() async {
        let store = WKWebsiteDataStore.default()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        showToast("已清除網站資料")
    }

    // MARK: 聲音（R128）

    /// 點一下有影片的格子：只有這一格有聲音，並顯示操作列與工具列（R127、R128）。
    ///
    /// 這一格的操作列已經顯示時，再點一下就收起來（和一般影片 App 相同）；聲音已經在這一格，不用再切換。
    func tapCell(_ index: Int) {
        guard slots.indices.contains(index), slots[index] != nil else { return }
        if activeCell == index, toolbarVisible || companionStacked {
            hideControls()
            return
        }
        // YouTube 小視窗跟著最後點過的 YouTube 格子（R140）
        if slots[index]?.parsed.kind == .youtube {
            companionCell = index
        }
        let wasPlaying = playingSourceIDs()
        slots = AudioRules.focus(slots, index)
        syncAudio()
        resumeIfInterrupted(wasPlaying)
        showControls(for: index)
        scheduleSave()
    }

    /// 喇叭：只切換這一格，不影響其他格子（多格聲音，R128）。
    func toggleMute(_ index: Int) {
        if AudioRules.unmutingSilencesOthers(slots, index, usesWebAudio: usesWebAudio) {
            showToast("內嵌播放器和網頁的格子同一時間只能有一格有聲音")
        }
        let wasPlaying = playingSourceIDs()
        slots = AudioRules.toggleMute(slots, index, usesWebAudio: usesWebAudio)
        syncAudio()
        resumeIfInterrupted(wasPlaying)
        keepControlsVisible()
        scheduleSave()
    }

    /// 這個來源現在是不是用網頁播放聲音。YouTube 用 yt-dlp 播放時是原生播放器，不算。
    private func usesWebAudio(_ source: CellSource) -> Bool {
        players[source.id]?.usesWebAudio ?? source.usesWebAudio
    }

    // MARK: yt-dlp 的版本與更新（R136）

    /// 開啟 App 後在背景檢查更新（距離上次檢查超過 24 小時才檢查），不顯示訊息。
    func startYtDlpAutoUpdate() {
        Task { [weak self] in
            // 先讓畫面和影片載入
            try? await Task.sleep(for: .seconds(5))
            await self?.refreshYtDlpVersion()
            if let outcome = await YtDlpUpdater.shared.autoUpdateIfNeeded() {
                self?.noteYtDlpUpdate(outcome)
            }
        }
    }

    /// 選單的「檢查更新」。
    /// yt-dlp 的更新來源（R136）：正式版或最新版。
    private(set) var ytdlpChannel: YtDlpChannel = YtDlpUpdater.channel

    /// 改變 yt-dlp 的更新來源：馬上檢查並下載那個來源的版本，重新開啟 App 後生效。
    func setYtDlpChannel(_ channel: YtDlpChannel) {
        guard channel != ytdlpChannel else { return }
        ytdlpChannel = channel
        YtDlpUpdater.channel = channel
        checkYtDlpUpdate()
    }

    func checkYtDlpUpdate() {
        guard !ytdlpUpdating else { return }
        ytdlpUpdating = true
        Task { [weak self] in
            let outcome = await YtDlpUpdater.shared.update(allowConstrainedNetwork: true)
            self?.ytdlpUpdating = false
            self?.noteYtDlpUpdate(outcome)
            self?.showToast(outcome.message)
        }
    }

    /// 解析失敗、看起來是 yt-dlp 太舊：在背景更新，下次開啟 App 生效。
    private func updateYtDlpAfterFailure(_ reason: String) {
        Task { [weak self] in
            if let outcome = await YtDlpUpdater.shared.updateAfterFailure(reason), case .updated = outcome {
                self?.noteYtDlpUpdate(outcome)
                self?.showToast(outcome.message)
            }
        }
    }

    private func noteYtDlpUpdate(_ outcome: YtDlpUpdater.Outcome) {
        if case .updated(let version) = outcome {
            ytdlpPendingVersion = version
        }
    }

    private func refreshYtDlpVersion() async {
        guard let text = try? await PythonRuntime.shared.call("versions"),
              let info = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
        else { return }
        ytdlpVersion = info["yt_dlp"] as? String
        // 有下載的新版、但 Python 沒有用到它：檔案壞了，刪掉之後重新下載
        let usesUpdate = (info["yt_dlp_updated"] as? Bool) == true
        if !usesUpdate, FileManager.default.fileExists(atPath: YtDlpUpdater.archiveURL.path) {
            YtDlpUpdater.discardArchive()
        }
    }

    /// 播放方式的小標示（R109），例如「yt-dlp」。
    func badge(of source: CellSource) -> String? {
        players[source.id]?.badge
    }

    /// 改變 YouTube 的播放方式（R88）：YouTube 格子從目前的位置重新載入。
    func setYouTubeMethods(_ methods: YouTubeMethods) {
        guard methods != youtubeMethods else { return }
        youtubeMethods = methods
        for (index, source) in slots.enumerated() {
            guard var source, source.parsed.kind == .youtube else { continue }
            if players[source.id] != nil {
                source.autoplay = statuses[source.id]?.showsPause ?? false
                source.resume = ProgressRules.resumePosition(progress[source.id]) ?? source.resume
                releasePlayer(source.id)
            }
            slots[index] = source
        }
        keepControlsVisible()
        scheduleSave()
    }

    private func playingSourceIDs() -> Set<Int> {
        Set(statuses.filter { $0.value == .playing }.keys)
    }

    /// 切換聲音時，iOS 可能把另一個網頁播放的格子暫停（實測）。那一格已經靜音，過一下再讓它繼續播。
    private func resumeIfInterrupted(_ wasPlaying: Set<Int>) {
        let candidates = slots.compactMap { $0 }.filter { usesWebAudio($0) && $0.muted && wasPlaying.contains($0.id) }.map(\.id)
        guard !candidates.isEmpty else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self else { return }
            for id in candidates where self.statuses[id] == .paused {
                // 這段時間內被使用者靜音以外的操作改動過的就不管
                guard let source = self.slots.compactMap({ $0 }).first(where: { $0.id == id }), source.muted else { continue }
                self.players[id]?.play()
            }
        }
    }

    func setVolume(_ index: Int, _ volume: Double) {
        slots = AudioRules.setVolume(slots, index, volume)
        syncAudio()
        scheduleSave()
    }

    func muteAll() {
        slots = AudioRules.muteAll(slots)
        syncAudio()
        keepControlsVisible()
        scheduleSave()
    }

    private func syncAudio() {
        for source in slots.compactMap({ $0 }) {
            guard let player = players[source.id] else { continue }
            player.setMuted(source.muted)
            player.setVolume(source.volume)
        }
        updatePictureInPicture()
    }

    // MARK: 畫質（R131）

    /// 畫質選單的選項（R131）。
    static let qualityOptions: [Quality] = [.auto, .height(1080), .height(720), .height(480), .height(360)]

    func supportsQuality(_ source: CellSource) -> Bool {
        // 播放器換成原生播放器（yt-dlp 解析完成）時，狀態會更新、畫面會重畫
        _ = statuses[source.id]
        return players[source.id]?.supportsQuality ?? false
    }

    func setQuality(_ index: Int, _ quality: Quality) {
        guard slots.indices.contains(index), var source = slots[index] else { return }
        source.quality = quality
        slots[index] = source
        players[source.id]?.setQuality(quality)
        showToast("畫質：\(quality.label)")
        keepControlsVisible()
        scheduleSave()
    }

    // MARK: SponsorBlock（R161）

    func segments(of source: CellSource) -> [SponsorSegment] {
        sponsorSegments[source.id] ?? []
    }

    func skipNotice(_ source: CellSource) -> SkipNotice? {
        skipNotices[source.id]
    }

    /// 跳過提示的「取消」：跳回片段開頭，這個片段之後不再跳。
    func undoSkip(_ index: Int) {
        guard slots.indices.contains(index), let source = slots[index] else { return }
        players[source.id]?.undoSkip()
    }

    /// 改變 SponsorBlock 的設定：每一格馬上套用，不用重新載入。
    func setSponsorBlock(_ settings: SponsorBlockSettings) {
        guard settings != sponsorBlock else { return }
        sponsorBlock = settings
        for player in players.values {
            player.setSponsorBlock(settings)
        }
        scheduleSave()
    }

    // MARK: 聲音軌（R135、桌面版 R95）

    func audioMenu(_ source: CellSource) -> AudioMenu? {
        audioMenus[source.id]
    }

    /// 換聲音軌：記住語言（存在來源的 audioLang），重開 App 或重新解析時沿用。
    func setAudioTrack(_ index: Int, _ option: AudioOption) {
        guard slots.indices.contains(index), var source = slots[index] else { return }
        source.audioLang = option.lang.isEmpty ? nil : option.lang
        slots[index] = source
        players[source.id]?.setAudioTrack(option)
        showToast("語音：\(option.label)")
        keepControlsVisible()
        scheduleSave()
    }

    // MARK: 字幕（R131；規則同桌面版 R31）

    func captionMenu(_ source: CellSource) -> CaptionMenu? {
        captionMenus[source.id]
    }

    /// 換字幕（track 為 nil 是關閉）：選的字幕存在來源的 captions，重開 App 或換影片時依 R31 的規則沿用。
    func setCaption(_ index: Int, _ track: CaptionTrack?) {
        guard slots.indices.contains(index), var source = slots[index] else { return }
        source.captions = track?.key
        slots[index] = source
        players[source.id]?.setCaption(track?.key)
        showToast("字幕：\(track?.label ?? "關閉")")
        keepControlsVisible()
        scheduleSave()
    }

    // MARK: 亮度（R130）

    func setBrightness(_ index: Int, _ value: Double) {
        guard slots.indices.contains(index), var source = slots[index] else { return }
        source.brightness = Brightness.normalize(value)
        slots[index] = source
        scheduleSave()
    }

    func setMasterBrightness(_ value: Double) {
        masterBrightness = Brightness.normalize(value)
        scheduleSave()
    }

    // MARK: 播放（R129）

    func status(of source: CellSource) -> PlayStatus {
        statuses[source.id] ?? .loading
    }

    func togglePlay(_ index: Int) {
        guard slots.indices.contains(index), let source = slots[index], let player = players[source.id] else { return }
        if status(of: source).showsPause {
            player.pause()
        } else {
            // 小視窗的網頁在播放時（R162）：那邊暫停，這一格播放
            companionBrowser.pauseMedia()
            companionPaused = []
            player.play()
        }
        keepControlsVisible()
    }

    /// 工具列的全部播放／暫停：只要有任何一格在播放就全部暫停，否則全部播放（R8、R9）。
    var toggleAllAction: PlaybackRules.ToggleAction {
        PlaybackRules.toggleAllAction(slots, cellCount: visibleCount, statuses: statuses, solo: solo)
    }

    func toggleAll() {
        let action = toggleAllAction
        for index in PlaybackRules.controllableIndices(slots, cellCount: visibleCount, statuses: statuses, solo: solo) {
            guard let source = slots[index], let player = players[source.id] else { continue }
            if action == .play {
                player.play()
            } else {
                player.pause()
            }
        }
        keepControlsVisible()
    }

    func seek(_ index: Int, fraction: Double) {
        guard slots.indices.contains(index), let source = slots[index], let current = progress[source.id] else { return }
        players[source.id]?.seek(to: ProgressRules.seekTarget(current, fraction: fraction))
        keepControlsVisible()
    }

    /// 快轉（正數）或倒轉（負數）。直播和沒有進度條的格子不作用，回傳 false（R51、R129）。
    @discardableResult
    func skip(_ index: Int, seconds: Double) -> Bool {
        guard slots.indices.contains(index), let source = slots[index], let current = progress[source.id],
              let target = ProgressRules.skipTarget(current, seconds: seconds)
        else { return false }
        players[source.id]?.seek(to: target)
        return true
    }

    // MARK: 背景播放、子母畫面、被其他聲音打斷（R128、R132）

    /// 顯示中、有聲音、正在播放的來源。
    private func audiblePlayingSources() -> [CellSource] {
        slots.enumerated().compactMap { index, source in
            guard let source, isVisible(index), source.isAudible, statuses[source.id] == .playing else { return nil }
            return source
        }
    }

    /// 只有一格有聲音、而且是原生播放器在播放時，回到主畫面自動用子母畫面繼續播這一格。
    private func updatePictureInPicture() {
        let audible = audiblePlayingSources()
        let candidate = audible.count == 1 ? audible[0].id : nil
        for (id, player) in players {
            player.setAutomaticPictureInPicture(id == candidate && !player.usesWebAudio)
        }
        updateNowPlaying(audible)
    }

    func startPictureInPicture(_ index: Int) {
        guard slots.indices.contains(index), let source = slots[index] else { return }
        players[source.id]?.startPictureInPicture()
    }

    func supportsPictureInPicture(_ source: CellSource) -> Bool {
        players[source.id]?.supportsPictureInPicture ?? false
    }

    /// 回到主畫面或鎖定螢幕：原生播放器中有聲音、正在播放的格子繼續播聲音，其他暫停。
    func didEnterBackground() {
        guard !inBackground else { return }
        inBackground = true
        saveNow()
        backgroundPaused = []
        for source in slots.compactMap({ $0 }) {
            guard let player = players[source.id] else { continue }
            let playing = statuses[source.id] == .playing
            let keepAudio = playing && source.isAudible && !player.usesWebAudio
            if playing, !keepAudio {
                backgroundPaused.insert(source.id)
            }
            player.didEnterBackground(keepAudio: keepAudio)
        }
    }

    /// 回到 App：因為切到背景而暫停的格子恢復播放。
    func willEnterForeground() {
        guard inBackground else { return }
        inBackground = false
        for player in players.values {
            player.willEnterForeground()
        }
        for id in backgroundPaused {
            players[id]?.play()
        }
        backgroundPaused = []
    }

    private func observeAudioSession() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let info = notification.userInfo
            let type = (info?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap { AVAudioSession.InterruptionType(rawValue: $0) }
            let options = (info?[AVAudioSessionInterruptionOptionKey] as? UInt).map { AVAudioSession.InterruptionOptions(rawValue: $0) }
            Task { @MainActor [weak self] in
                self?.handleInterruption(type: type, shouldResume: options?.contains(.shouldResume) ?? false)
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let reason = raw.flatMap { AVAudioSession.RouteChangeReason(rawValue: $0) }
            Task { @MainActor [weak self] in
                // 拔掉耳機時全部暫停（R128）
                if reason == .oldDeviceUnavailable {
                    self?.pauseAll()
                }
            }
        })
    }

    /// 其他 App 開始播放聲音（例如來電）時全部暫停；結束後系統表示可以恢復時，恢復原本在播的格子（R128）。
    private func handleInterruption(type: AVAudioSession.InterruptionType?, shouldResume: Bool) {
        switch type {
        case .began:
            // 在小視窗裡看影片時（R162）：當作網頁開始播放（不算被其他 App 打斷），記下暫停的格子，關掉小視窗時恢復
            if companionBrowsing {
                companionMediaStarted()
                return
            }
            interruptionPaused = Set(statuses.filter { $0.value == .playing }.keys)
            pauseAll()
        case .ended:
            if shouldResume {
                try? AVAudioSession.sharedInstance().setActive(true)
                for id in interruptionPaused {
                    players[id]?.play()
                }
            }
            interruptionPaused = []
        default:
            break
        }
    }

    private func pauseAll() {
        for player in players.values {
            player.pause()
        }
    }

    // MARK: 鎖定畫面與控制中心（R132）

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.remotePlay() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.remotePause() }
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.statuses.values.contains(.playing) {
                    self.remotePause()
                } else {
                    self.remotePlay()
                }
            }
            return .success
        }
    }

    /// 鎖定畫面按暫停：記下正在播放的格子，按播放時恢復它們。
    @ObservationIgnored private var remotePaused: Set<Int> = []

    private func remotePause() {
        remotePaused = Set(statuses.filter { $0.value == .playing }.keys)
        pauseAll()
    }

    private func remotePlay() {
        let targets = remotePaused.isEmpty ? Set(audibleSourceIDs()) : remotePaused
        for id in targets {
            players[id]?.play()
        }
        remotePaused = []
    }

    private func audibleSourceIDs() -> [Int] {
        slots.enumerated().compactMap { index, source in
            guard let source, isVisible(index), source.isAudible else { return nil }
            return source.id
        }
    }

    /// 只有一格有聲音時，鎖定畫面和控制中心顯示那一格的名稱。
    private func updateNowPlaying(_ audible: [CellSource]) {
        guard audible.count == 1, let source = audible.first else {
            if audible.isEmpty, !statuses.values.contains(.playing) { return }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "MultiView"]
            return
        }
        let title = titles[source.id] ?? ListRules.defaultName(url: source.url)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: title]
    }

    /// 不在目前版型裡的來源暫停（R4 AC3、R124）。回到版型裡時維持暫停。
    private func pauseHiddenSources() {
        for (index, source) in slots.enumerated() {
            guard let source, !isVisible(index) else { continue }
            players[source.id]?.pause()
        }
    }

    /// 播放中不自動鎖定螢幕（R123）。
    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = statuses.values.contains(.playing)
    }

    // MARK: 操作列與工具列（R127）

    func showControls(for index: Int?) {
        activeCell = index
        // 上下排時點影片只出現格子的操作列（R163）
        toolbarVisible = index == nil || !companionStacked
        restartHideTimer()
    }

    func hideControls() {
        hideTask?.cancel()
        activeCell = nil
        // 編輯版型中工具列一直顯示（R175）
        if !editingLayout {
            toolbarVisible = false
        }
    }

    /// 使用者還在操作：重新計算自動隱藏的時間。
    func keepControlsVisible() {
        if toolbarVisible || activeCell != nil {
            restartHideTimer()
        }
    }

    /// 滑桿等彈出視窗開啟或關閉時呼叫；開著的時候不自動隱藏。
    func holdControls(_ hold: Bool) {
        guard controlsHeld != hold else { return }
        controlsHeld = hold
        if hold {
            hideTask?.cancel()
        } else {
            keepControlsVisible()
        }
    }

    private func restartHideTimer() {
        hideTask?.cancel()
        // 編輯版型中工具列一直顯示（R175）；滑桿等彈出視窗的 holdControls 是開關，不和編輯共用
        guard !controlsHeld, !editingLayout else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: AppModel.controlsTimeout)
            guard !Task.isCancelled else { return }
            self?.activeCell = nil
            self?.toolbarVisible = false
        }
    }

    func showToast(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: AppModel.toastTimeout)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: 保存（R134）

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: AppModel.saveDelay)
            self?.saveNow()
        }
    }

    /// 立刻寫入設定檔。切到背景時也會呼叫（iOS 沒有「關閉程式」的時機）。
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil

        // 觀看進度：直播、播完、太接近開頭或結尾的不保存（R55）
        var positions: [Int: Double] = [:]
        for (index, source) in slots.enumerated() {
            guard let source else { continue }
            if !everPlayed.contains(source.id) {
                // 開啟 App 之後還沒播放過的來源：保留原本的進度（播放前播放器回報的位置是 0）
                if let resume = source.resume { positions[index] = resume }
            } else if let position = ProgressRules.resumePosition(progress[source.id], ended: statuses[source.id] == .ended) {
                positions[index] = position
            }
        }

        var settings = baseSettings
        settings.layout = layout
        settings.customLayouts = customLayouts
        settings.ratios = ratios
        settings.brightness = masterBrightness
        settings.youtubeMethods = youtubeMethods
        settings.webMethod = webMethod
        settings.sponsorBlock = sponsorBlock
        settings.listTab = listTab
        settings.slots = SettingsBridge.saveSlots(slots, positions: positions)
        baseSettings = settings
        try? FileStore.saveSettings(settings, to: settingsURL)
    }
}
