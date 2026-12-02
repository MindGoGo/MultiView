狀態：需求｜規格｜定版｜實作｜測試｜Review｜**完成**

# Android 版：自訂版型（手機也能自己切格子） 規格

- 功能代號：`android-custom-layouts`
- 前置規格：[android-app](android-app.md)（R149 版型與分隔線、R162–R167 只有一格時的規則）；桌面版的自訂版型 R170（`main` 分支的 `doc/specs/custom-layouts.md`，本分支沒有這個檔案，行為整理在下面第 3、4 節）。
- 需求編號：R175（`main` 的桌面版已用到 R174）。預計 Android 版本 0.0.25。
- 檔名沿用專案的慣例 `doc/specs/<功能>.md`（不加日期）。

## 1. 背景與目標

桌面版 0.9.0 起可以自己「左右切」「上下切」格子，做出自訂版型（R170）。Android 版只有 5 種固定版型，手機（小螢幕）更只能選 `1`、`2`。手機直向時想排成上中下 3 格這類版型，目前做不到；從桌面版匯入的自訂版型也會被換成預設版型。

目標：Android 版（手機和平板）可以建立、編輯、切換、刪除自訂版型，操作和桌面版 R170 相同；設定檔格式也和桌面版相同。

## 2. 範圍

**包含**：自訂版型的工具列按鈕、編輯模式（切開、刪除格子、拖曳分隔線）、儲存與還原、刪除版型、手機的格數上限、和桌面版設定檔相容。

**不包含**：
- iOS 版
- 自訂版型的名稱（固定叫「自訂 1」「自訂 2」…）、復原、完全自由擺放
- 改變固定版型本身；手機的固定版型仍然只有 `1`、`2`
- 轉向時自動左右和上下對調（自訂版型轉向時照原樣顯示）

## 3. 共用定義（同桌面版 R170）

- **切割樹**：每個節點是「一格」（`{"kind":"cell"}`），或是「左右排列」（`dir: "row"`）、「上下排列」（`dir: "col"`）的一組子節點（`{"kind":"split","dir":…,"sizes":[…],"children":[…]}`）。一組至少有 2 個子節點，`sizes` 是各子節點的比例，數量和子節點相同，每個都大於 0，總和為 1。
- **格子編號**：深度優先，先左後右、先上後下。例如「左 1 格、右邊上下 2 格」是 1 = 左、2 = 右上、3 = 右下；2×2 轉成的樹是 1 左上、2 右上、3 左下、4 右下，和固定版型一樣。
- **最小格子**：沿用 R149，寬至少 max(160dp, 10%)、高至少 max(90dp, 10%)（以格子區域的大小計算）。
- **格數上限**：大螢幕 9 格（等於格位數）；**小螢幕 4 格**。
- **大螢幕／小螢幕**：沿用 R149，寬和高都至少 600dp 是大螢幕。

## 4. 需求

### R175：Android 版的自訂版型

- 描述：
  - **工具列**：固定版型後面依序列出自訂版型（圖示是它的縮圖，依切割樹的格子位置與目前的比例畫出），接著是「編輯版型」按鈕（鉛筆圖示）。最多 5 個自訂版型，手機和平板共用同一份。
    - 小螢幕時，超過 4 格的自訂版型**不列出**。
  - **實際顯示的版型**：
    - 設定的版型是自訂版型、而且這個版型存在：大螢幕照樣顯示；小螢幕時，4 格以內照樣顯示，超過 4 格就暫時用 `2` 顯示（不改變設定的版型，回到大螢幕時恢復；同 R149 固定版型的做法，不顯示「有 N 個來源暫時隱藏」）。
    - 轉向時格子的位置和比例都不變（不做上下、左右對調）。轉向後格子比最小格子還小時照樣顯示，不自動調整比例（拖曳分隔線時才套用最小格子）。固定版型 `2` 在小螢幕直向時上下排列的規則不變。
  - **編輯版型**：
    - 按鉛筆 → 先離開單格全螢幕；小視窗是上下排（R162）時先關掉小視窗（不然格子區域只剩上面 16:9 的一小塊，切不開）；再進入編輯模式：
      - 目前顯示的是自訂版型時，編輯它。
      - 目前顯示的是固定版型時（包含小螢幕上暫時用 `2` 顯示的情況），先把**畫面上看到的樣子**複製成新的自訂版型「自訂 N」（N 用最小的沒用過的號碼），保留目前的比例（小螢幕直向的 `2` 上下排列時，複製成上下排列），選取它並提示「已建立「自訂 N」」。已經有 5 個時（包含小螢幕上沒有列出的）提示「自訂版型最多 5 個，請先刪除一個」，不進入編輯模式。
    - 編輯模式中，每一格中間顯示格子編號和三個按鈕：「左右切」「上下切」「刪除這格」。影片照常播放；格子原本的操作（點一下叫出操作列、浮在影片上的按鈕、長按換位、空白格的加入來源、在影片上往上滑打開小視窗）暫時不出現、不作用。每一格蓋上一層半透明的黑色（45%），表示正在編輯、格子的操作暫停。子母畫面時不顯示編輯的按鈕。
    - **左右切／上下切**：把這一格平分成兩格，新的空白格在右邊（或下面）。（新的空白格從看不到的格位挪一個空位過來，看得到的格子全部往後移；看不到的格位都有來源時沒有空位可以用，最後一個暫時隱藏的來源會放進新的格子，不會弄丟。）如果這一格原本就在同方向的一組裡（例如上中下的中間那格按「上下切」），就在同一層多加一格，這一格和新格平分它原本的大小。
      - 切開後的兩格不能小於最小格子，否則按鈕顯示成停用的樣子，按下去提示「這一格太小，不能再切」。
      - 已經達到格數上限（大螢幕 9 格、小螢幕 4 格）時，兩個按鈕都顯示成停用，按下去提示「最多 9 格」或「小畫面最多 4 格」（平板開著側邊小視窗、分割畫面時也可能是小螢幕，所以不說「手機」）。
    - **刪除這格**：拿掉這一格，空間交給同一層相鄰的格子（優先給前一格，沒有前一格時給後一格）；同一層只剩一格時，那一格往上併入上一層（和上一層同方向時攤平）。只剩 1 格時按鈕停用，按下去提示「至少要有 1 格」。
      - 這一格有影片時，影片不刪除：移到第一個看不到的格位，變成暫時隱藏的來源，並提示「有 N 個來源暫時隱藏」。
    - **影片跟著格子走**：切開、刪除之後格子編號會變，但每一格的影片都留在原本那一格，不重新載入。被 YouTube 小視窗連結的格子、最後點過的格子也跟著它的影片走。
    - 分隔線照常可以拖曳（編輯模式內外都可以），點兩下回到平分。拖曳時兩側不能小於它們裡面的格子需要的最小長度；轉向後空間不夠、兩側都放不下時，拖曳或點兩下會停在兩側一樣不夠的位置（不會一動也不動）。
    - 工具列在編輯模式中一直顯示（不自動隱藏），鉛筆換成「完成」（勾勾），旁邊多一個「刪除這個版型」（垃圾桶）。
    - **離開編輯模式**：按「完成」、按 Android 的返回鍵、在工具列選了其他版型、或打開 YouTube 小視窗。編輯中工具列沒有「隱藏工具列」按鈕。大螢幕變成小螢幕時，如果編輯中的版型超過 4 格，也會自動離開編輯模式（這時畫面暫時用 `2` 顯示）。
    - **刪除這個版型**：先跳出確認視窗「要刪除「自訂 N」嗎？」（取消／刪除）；刪除後離開編輯模式、換回預設版型 `2×2`（小螢幕上顯示成 `2`），提示「已刪除「自訂 N」」，有來源看不到時加上「，有 N 個來源暫時隱藏」。
  - **切換版型**：和固定版型相同，影片依格子編號放，多出來的暫時隱藏、暫停。單格全螢幕、拖曳換位、YouTube 小視窗連結的格子、新來源放到第一個空格，都用上面的格子編號。
  - **只有一格的自訂版型**等於版型 `1`：可以上下排小視窗、在影片上往上滑打開小視窗（R162–R164）、不顯示小喇叭（R162）、不能換位。
  - **儲存**：`settings.json` 多一個 `customLayouts`：`[{ "id": "c1", "tree": <切割樹> }]`；`layout` 是自訂版型時存成 `"custom:c1"`。分隔線的比例存在切割樹裡。讀檔時：
    - 不合法的樹（不是物件、`kind`／`dir` 不對、子節點少於 2、`sizes` 數量不對／不是正數／總和不是 1、格數 0 或超過 9、層數太深）整個自訂版型略過；`id` 不是 `c` 加 1–6 位數字、或 `id` 重複時略過；最多讀 5 個。
    - `layout` 指向不存在的自訂版型時，用預設版型 `2×2`。
  - **相容**：格式和桌面版 R170 完全相同。匯入桌面版的 `settings.json` 時，自訂版型和選取的版型一起帶過來；Android 存的檔案，桌面版也讀得懂。舊版的 Android（0.0.24 以前）讀到 `custom:…` 時會改用預設版型，而且存檔時會丟掉 `customLayouts`（降版本才會遇到，不處理）。
- 驗收條件：
  - AC1：手機直向、版型 `1` → 按鉛筆 → 工具列多一個「自訂 1」並選取它，提示「已建立「自訂 1」」；畫面仍然只有 1 格，格子中間出現編號 1 和三個按鈕，鉛筆變成「完成」和「刪除這個版型」。
  - AC2：AC1 接著按「上下切」，再在第 2 格按「上下切」→ 上中下 3 格平分；拖曳兩條分隔線調整大小；按「完成」→ 從最近使用的 App 畫面滑掉 App 再開啟，「自訂 1」還在，選取後是同樣的 3 格和比例。
  - AC3：手機上切到 4 格之後，每一格的「左右切」「上下切」都是停用的樣子，按下去提示「小畫面最多 4 格」；在平板上可以繼續切到 9 格，之後提示「最多 9 格」。
  - AC4：一直切同一格，切到太小時按鈕停用，按下去提示「這一格太小，不能再切」；只剩 1 格時「刪除這格」停用。
  - AC5：第 2 格有影片時，在第 1 格按「左右切」→ 影片沒有重新載入，留在原本那一格（現在是第 3 格）；如果 YouTube 小視窗連結的是那一格，連結也跟著到第 3 格。
  - AC6：刪除有影片的格子 → 格子消失，空間交給相鄰的格子，影片變成暫時隱藏並提示；切回格子比較多的版型時影片出現。
  - AC7：已經有 5 個自訂版型時，在固定版型按鉛筆 → 提示「自訂版型最多 5 個，請先刪除一個」，不會建立新的。
  - AC8：按「刪除這個版型」→ 先跳出確認視窗；按刪除後換回 `2×2`（手機上顯示成 `2`），工具列少了那個版型。
  - AC9：匯入桌面版 `settings.json`，裡面有 6 格的自訂版型並選取它 → 平板上照樣顯示 6 格；手機上工具列不列出它，畫面暫時用 `2` 顯示；手機轉成平板大小（摺疊機展開、分割畫面放大）時恢復成 6 格。
  - AC10：手機直向切好上中下 3 格，轉成橫向 → 還是上中下 3 格，比例不變，影片不重新載入。
  - AC11：只有一格的自訂版型在手機直向時，打開 YouTube 小視窗會上下排；有聲音的格子沒有小喇叭。
  - AC12：編輯模式中按 Android 的返回鍵 → 離開編輯模式（等於按「完成」），App 不會退出。
  - AC14：手機直向、版型 `1`、小視窗上下排時按鉛筆 → 小視窗關掉，影片回到占滿畫面，進入編輯模式。（上下排時點影片只出現格子的操作列、不出現工具列（R163），所以只有唯一那一格是空白格或網頁、用上方的小把手叫出工具列時才按得到鉛筆；那一格有影片時要先往下拉關掉小視窗再編輯。）
  - AC13：單元測試（`android/core`）：切割樹的格子位置與編號、分隔線、切開（新增一層或同一層多一格）、刪除（交給相鄰格、只剩一格時併入上一層、同方向時攤平）、最小格子與格數上限（9 格、4 格）、影片跟著格子走、拖曳分隔線、固定版型轉成樹（包含上下排列的 `2`）、小螢幕的顯示規則（超過 4 格用 `2`、工具列不列出）、設定檔讀寫（和桌面版相同的 JSON）與不合法的樹。

## 5. 設計

### 5.1 `android/core`（純 Kotlin，有單元測試）

- 新檔 `LayoutTree.kt`（照桌面版 `src/lib/layoutTree.ts` 改寫）：
  - `enum class SplitDir(raw) { ROW("row"), COL("col") }`
  - `sealed interface LayoutNode { data object Cell; data class Split(dir, sizes: List<Double>, children: List<LayoutNode>) }`
  - `data class CustomLayout(id: String, tree: LayoutNode)`，`label` =「自訂 N」。
  - `data class TreeDivider(path: List<Int>, index, axis: TrackAxis, pos, from, to, start, span)`
  - `object LayoutTree`：`MAX_CELLS = 9`、`MAX_CUSTOM_LAYOUTS = 5`、`CUSTOM_PREFIX = "custom:"`；`cellCount`、`rects`、`dividers`、`moveDivider(tree, divider, pos, containerLengthDp)`、`resetDivider`、`splitBlocked(tree, index, dir, widthDp, heightDp, maxCells): SplitBlock?`（`MAX`／`SMALL`）、`splitCell`、`removeCell`、`slotsAfterSplit`、`slotsAfterRemove`、`presetToTree(layout, ratios, stacked)`、`normalizeTree(JsonElement)`、`encodeTree`、`normalizeCustomLayouts`、`nextCustomId`。
- `Layout.kt`：
  - `sealed interface LayoutChoice { data class Preset(LayoutId); data class Custom(id) }`，`raw`（`"2x2"`／`"custom:c1"`）、`fromRaw`。
  - `sealed interface DisplayedLayout { Preset(layout: LayoutId); Custom(layout: CustomLayout) }`，`cellCount`。
  - `ScreenRules`：`SMALL_MAX_CUSTOM_CELLS = 4`、`maxCustomCells(isLarge)`、`availableCustomLayouts(customs, isLarge)`、`displayedLayout(choice, customs, isLarge): DisplayedLayout`。原本的 `displayedLayout(LayoutId, Boolean)` 保留。
- `Slots.kt`、`Progress.kt`：`isVisible`、`hiddenCount`、`firstEmptyVisible`、`initialMuted`、`controllableIndices`、`toggleAllAction` 多一個用格數（`cellCount: Int`）的版本；原本收 `LayoutId` 的版本改成呼叫它（現有的測試不用改）。
- `Settings.kt`：`Settings.layout` 改成 `LayoutChoice`，多 `customLayouts: List<CustomLayout>`；讀寫依第 4 節。

### 5.2 `android/app`

- `AppModel.kt`：
  - 狀態：`layout: LayoutChoice`、`customLayouts`、`editingLayout`、`confirmDeleteLayout`。
  - `displayedLayout: DisplayedLayout`、`visibleCount`、`isSingleCell`（取代 `== LayoutId.ONE` 的判斷：`RootScreen` 的上下排、`CellView` 的小喇叭、`canSwap`）。
  - `canSwap`：顯示的版型和設定的版型相同（沒有被暫時換成 `2`）、不是單格、不在編輯模式。
  - `selectLayout(LayoutChoice)`（會離開編輯模式）、`startEditLayout()`、`finishEditLayout()`、`splitCell(index, dir)`、`removeCell(index)`、`requestDeleteLayout()`／`deleteLayout()`、`moveTreeDivider`、`resetTreeDivider`。
  - 切開、刪除之後，`activeCell`、`companionCell` 用來源的 id 找回新的格位；看不到的來源照常暫停（`pauseHiddenSources`）。
  - `setGrid`：變成小螢幕、而且編輯中的版型超過 4 格時，離開編輯模式。
  - 儲存：`customLayouts` 與 `layout` 一起存。匯入設定時一起換掉，離開編輯模式。
  - 返回鍵：編輯中時先離開編輯模式（接在 `MainActivity` 現有的返回處理）。
- `GridView.kt`：格子位置、分隔線依 `DisplayedLayout` 算；自訂版型的分隔線用 `TreeDivider`，拖曳時傳畫面的位置和長度（dp）。編輯模式時每格疊上 `LayoutEditOverlay`。
- 新檔 `LayoutEditOverlay.kt`：編號、三個按鈕；停用時半透明，按下去顯示原因（手機沒有滑鼠移上去的提示）。
- `CellView.kt`、`EmptyCell.kt`：編輯模式中不處理點擊、長按、滑動，也不顯示浮動按鈕。
- `Toolbar.kt`、`LayoutIcon.kt`：自訂版型的按鈕與縮圖、鉛筆／完成／垃圾桶；編輯模式中工具列不自動隱藏。
- `Icons.kt`：鉛筆、勾勾、垃圾桶。
- `RootScreen.kt`：刪除版型的確認視窗。
- `android/gradle.properties`：版本 0.0.25；`android/release-notes.txt` 更新。

### 5.3 流程

```mermaid
flowchart TD
  A[按鉛筆] --> B{顯示的是自訂版型?}
  B -- 是 --> E[進入編輯模式]
  B -- 否 --> C{已有 5 個?}
  C -- 是 --> T[提示最多 5 個]
  C -- 否 --> D[畫面上的樣子複製成自訂 N 並選取] --> E
  E --> F[左右切／上下切／刪除這格／拖曳分隔線]
  F --> G[切割樹與格位一起更新、存檔]
  E --> H[完成／返回鍵／選其他版型] --> I[離開編輯模式]
  E --> J[刪除這個版型] --> K{確認} -- 刪除 --> L[換回 2×2、離開編輯模式]
```

## 6. 影響範圍

| 模組 | 檔案 |
|---|---|
| core | `LayoutTree.kt`（新）、`Layout.kt`、`Slots.kt`、`Progress.kt`、`Settings.kt` |
| core 測試 | `LayoutTreeTest.kt`（新）、`SettingsTest.kt`、`FileStoreTest.kt`（`layout` 的型別改變） |
| app | `AppModel.kt`（返回鍵接在既有的 `handleBack`，`MainActivity.kt` 不用改）、`ui/GridView.kt`（編輯中的空白格用黑色方塊取代 `EmptyCell`）、`ui/LayoutEditOverlay.kt`（新）、`ui/CellView.kt`（編輯中只留影片與亮度）、`ui/Toolbar.kt`、`ui/LayoutIcon.kt`、`ui/Icons.kt`、`ui/RootScreen.kt` |
| 文件 | 本規格、`doc/specs/android-app.md`（目前進度、需求清單）、`tests/manual/android-app.md`（新的一組手動驗收）、`android/release-notes.txt`、`android/gradle.properties` |

## 7. 測試計畫

| AC | 測試 |
|---|---|
| AC1、AC7 | 單元：`presetToTree`、`nextCustomId`、5 個的上限；手動 P 組 |
| AC2 | 單元：`splitCell`（同一層多一格）、`moveDivider`、設定檔來回轉換；手動 |
| AC3、AC4 | 單元：`splitBlocked`（`MAX`：9 格、4 格；`SMALL`：最小格子）；手動 |
| AC5 | 單元：`slotsAfterSplit`；手動（影片不重新載入、小視窗的連結） |
| AC6 | 單元：`removeCell`、`slotsAfterRemove`、`hiddenCount`；手動 |
| AC8 | 手動 |
| AC9 | 單元：`ScreenRules.displayedLayout`、`availableCustomLayouts`、讀取桌面版格式的設定檔；手動 |
| AC10、AC11、AC12、AC14 | 手動 |
| AC13 | `./gradlew :core:test` 全部通過 |

- 這個開發環境沒有 Android SDK：`core` 的單元測試在這裡跑；App 的編譯由推送後的 GitHub Actions（`android.yml`）確認；畫面操作由使用者照 `tests/manual/android-app.md` 的 P 組在實機驗收。

## 8. 風險與替代方案

- **`LayoutId` 換成 `LayoutChoice` 的範圍**：用到版型的地方不少。做法是把核心的規則改成收「格數」，固定版型的舊版本留著呼叫新版本，App 只改用到 `displayedLayout` 的地方，降低改壞的機會。
- **手機上的按鈕太擠**：每格最小 160×90dp，三個 36dp 的按鈕加上編號放得下；格子比較矮時，編號放在按鈕的左邊，排成一列。
- **沒辦法在這裡跑 App**：畫面的部分只能靠 CI 編譯和使用者實測，所以規則盡量放在 `core` 用單元測試確認。
- **替代方案**：(a) 只開放手機選 `2×2` 等固定版型，比較簡單，但做不出上中下 3 格；(b) 轉向時自動對調，使用者選了照原樣顯示。

## 9. 變更紀錄

| 日期 | 變更 | 原因 |
|---|---|---|
| 2026-12-02 | iOS 版 Review 的修正一起套用到 Android（0.0.26）：全螢幕中按鉛筆時用進入全螢幕前的上下排列複製 `2`、提示改成「小畫面最多 4 格」、讀檔時一組超過 9 個子節點直接略過；AC14 註明只有空白格或網頁時按得到鉛筆；補上編輯中的半透明遮罩 | iOS 版 R175 的獨立審查 |
| 2026-12-02 | 記錄實測：0.0.25 的 P 組切開、刪除都正常 | 使用者實測 |
| 2026-12-01 | 複審修正：編輯中打開小視窗會先離開編輯、空間不夠時分隔線停在兩側一樣不夠的位置、已有 5 個時按鉛筆不關小視窗、編輯中不放「隱藏工具列」、刪除格子檢查編號 | 第二輪獨立 subagent 審查 |
| 2026-12-01 | Review 修正：切開時只挪用看不到的格位的空位（看得到的空白格不會被吃掉）、編輯按鈕避開一直顯示的工具列（太矮時排成一列）、Activity 被回收時離開編輯模式、小視窗連結的是空白格時切開／刪除後清掉連結；影響範圍改成實際的檔案 | 獨立 subagent 審查 |
| 2026-12-01 | 複檢：補上上下排小視窗時進入編輯先關小視窗、子母畫面不顯示編輯按鈕、轉向後太小照樣顯示、5 個的上限包含沒列出的、沒有空格可用時的規則、縮圖用目前的比例 | 規格複檢 |
| 2026-12-01 | 草稿 | 使用者要求手機也能用自訂版型；決定：手機最多 4 格、轉向時照原樣、編輯方式和桌面版相同、手機的固定版型維持 `1`、`2`、超過 4 格的在手機上不列出並暫時用 `2` 顯示 |
