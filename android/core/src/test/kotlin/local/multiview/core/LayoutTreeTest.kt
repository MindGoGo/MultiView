package local.multiview.core

import local.multiview.core.LayoutNode.Cell
import local.multiview.core.LayoutTree.SplitBlock
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** 自訂版型（R175 AC13）：切割樹。照搬桌面版的 `tests/unit/custom-layouts.test.ts`，加上手機的規則。 */
class LayoutTreeTest {
    private fun row(sizes: List<Double>, children: List<LayoutNode>) = LayoutNode.Split(SplitDir.ROW, sizes, children)

    private fun col(sizes: List<Double>, children: List<LayoutNode>) = LayoutNode.Split(SplitDir.COL, sizes, children)

    private fun rectsOf(tree: LayoutNode) = LayoutTree.rects(tree).map { listOf(it.x, it.y, it.w, it.h) }

    private fun assertClose(expected: List<Double>, actual: List<Double>) {
        assertEquals(expected.size, actual.size, "$actual")
        expected.indices.forEach { assertEquals(expected[it], actual[it], 1e-9, "$actual") }
    }

    private val third = 1.0 / 3

    // 格子位置與編號

    @Test
    fun cellOrderLeftThenTopRightThenBottomRight() {
        val tree = row(listOf(0.6, 0.4), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell))))
        assertEquals(3, LayoutTree.cellCount(tree))
        assertEquals(
            listOf(listOf(0.0, 0.0, 0.6, 1.0), listOf(0.6, 0.0, 0.4, 0.5), listOf(0.6, 0.5, 0.4, 0.5)),
            rectsOf(tree),
        )
    }

    @Test
    fun presetToTreeKeepsPositions() {
        for (layout in LayoutId.entries) {
            val ratios = Ratios.defaults(layout)
            val a = LayoutTree.rects(LayoutTree.presetToTree(layout, ratios))
            val b = LayoutMath.cellRects(layout, ratios)
            assertEquals(b.size, a.size, layout.raw)
            a.indices.forEach { assertClose(listOf(b[it].x, b[it].y, b[it].w, b[it].h), listOf(a[it].x, a[it].y, a[it].w, a[it].h)) }
        }
        // 保留目前的比例
        val tree = LayoutTree.presetToTree(LayoutId.ONE_PLUS_THREE, Ratios(listOf(0.7, 0.3), listOf(0.2, 0.3, 0.5)))
        val rects = LayoutTree.rects(tree)
        assertClose(listOf(0.7, 0.5), listOf(rects[0].w, rects[3].h))
    }

    @Test
    fun stackedTwoBecomesTopAndBottom() {
        // 小螢幕直向的 `2` 上下排列：複製成上下排列（R175）
        val ratios = Ratios(listOf(0.6, 0.4), listOf(1.0))
        val tree = LayoutTree.presetToTree(LayoutId.TWO, ratios, stacked = true)
        assertEquals(col(listOf(0.6, 0.4), listOf(Cell, Cell)), tree)
        val expected = LayoutMath.cellRects(LayoutId.TWO, ratios, stacked = true)
        assertEquals(expected.map { listOf(it.x, it.y, it.w, it.h) }, rectsOf(tree))
        // 不是 `2` 的版型不受影響
        assertEquals(Cell, LayoutTree.presetToTree(LayoutId.ONE, Ratios.defaults(LayoutId.ONE), stacked = true))
    }

    @Test
    fun visibilityUsesCellCount() {
        val tree = col(listOf(third, third, third), listOf(Cell, Cell, Cell))
        val count = LayoutTree.cellCount(tree)
        assertTrue(SlotRules.isVisible(2, count))
        assertFalse(SlotRules.isVisible(3, count))
        val a = CellSource(url = "https://youtu.be/jfKfPfyJRdk", parsed = SourceParser.parse("https://youtu.be/jfKfPfyJRdk")!!)
        val slots = listOf(a, null, null, a.copy(id = SourceId.next()), null, null, null, null, null)
        assertEquals(1, SlotRules.hiddenCount(slots, count))
        assertEquals(1, SlotRules.firstEmptyVisible(slots, count))
    }

    // 切開

    @Test
    fun splitTwiceMakesThreeInOneGroup() {
        val t1 = LayoutTree.splitCell(Cell, 0, SplitDir.COL)
        assertEquals(col(listOf(0.5, 0.5), listOf(Cell, Cell)), t1)
        // 切下面那格：它和新格平分它原本的大小
        assertEquals(col(listOf(0.5, 0.25, 0.25), listOf(Cell, Cell, Cell)), LayoutTree.splitCell(t1, 1, SplitDir.COL))
        // 切上面那格
        assertEquals(col(listOf(0.25, 0.25, 0.5), listOf(Cell, Cell, Cell)), LayoutTree.splitCell(t1, 0, SplitDir.COL))
    }

    @Test
    fun splitOtherDirectionMakesNewGroup() {
        val tree = LayoutTree.splitCell(row(listOf(0.5, 0.5), listOf(Cell, Cell)), 1, SplitDir.COL)
        assertEquals(row(listOf(0.5, 0.5), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell)))), tree)
        assertEquals(listOf(0.5, 0.5, 0.5, 0.5), rectsOf(tree)[2])
    }

    @Test
    fun splitBlockedWhenTooSmall() {
        assertNull(LayoutTree.splitBlocked(Cell, 0, SplitDir.ROW, 1280.0, 720.0))
        // 寬 0.15 的格子：切成 0.075 < 10%
        val narrow = row(listOf(0.85, 0.15), listOf(Cell, Cell))
        assertEquals(SplitBlock.SMALL, LayoutTree.splitBlocked(narrow, 1, SplitDir.ROW, 1280.0, 720.0))
        assertNull(LayoutTree.splitBlocked(narrow, 1, SplitDir.COL, 1280.0, 720.0))
        // 高 180dp：切成 90dp 剛好可以；170dp 不行
        assertNull(LayoutTree.splitBlocked(Cell, 0, SplitDir.COL, 1280.0, 180.0))
        assertEquals(SplitBlock.SMALL, LayoutTree.splitBlocked(Cell, 0, SplitDir.COL, 1280.0, 170.0))
        // 手機直向 400dp 寬：左右切成 200dp 可以，再切成 100dp 不行
        val phone = LayoutTree.splitCell(Cell, 0, SplitDir.ROW)
        assertNull(LayoutTree.splitBlocked(Cell, 0, SplitDir.ROW, 400.0, 800.0))
        assertEquals(SplitBlock.SMALL, LayoutTree.splitBlocked(phone, 0, SplitDir.ROW, 400.0, 800.0))
        // 不存在的格子
        assertEquals(SplitBlock.SMALL, LayoutTree.splitBlocked(Cell, 3, SplitDir.ROW, 1280.0, 720.0))
    }

    @Test
    fun splitBlockedAtCellLimit() {
        val nine = LayoutTree.presetToTree(LayoutId.GRID3, Ratios.defaults(LayoutId.GRID3))
        assertEquals(LayoutTree.MAX_CELLS, LayoutTree.cellCount(nine))
        assertEquals(SplitBlock.MAX, LayoutTree.splitBlocked(nine, 0, SplitDir.ROW, 4000.0, 4000.0))
        // 手機最多 4 格（R175）
        val four = col(List(4) { 0.25 }, List(4) { Cell })
        val small = ScreenRules.maxCustomCells(isLarge = false)
        assertEquals(4, small)
        assertEquals(SplitBlock.MAX, LayoutTree.splitBlocked(four, 0, SplitDir.ROW, 400.0, 800.0, small))
        val three = col(List(3) { third }, List(3) { Cell })
        assertNull(LayoutTree.splitBlocked(three, 0, SplitDir.ROW, 400.0, 800.0, small))
        // 平板可以超過 4 格
        assertNull(LayoutTree.splitBlocked(four, 0, SplitDir.ROW, 1000.0, 1000.0, ScreenRules.maxCustomCells(isLarge = true)))
    }

    // 刪除

    @Test
    fun removeGivesSpaceToPreviousOrNext() {
        val tree = col(listOf(0.2, 0.3, 0.5), listOf(Cell, Cell, Cell))
        assertEquals(col(listOf(0.5, 0.5), listOf(Cell, Cell)), LayoutTree.removeCell(tree, 1))
        assertEquals(col(listOf(0.5, 0.5), listOf(Cell, Cell)), LayoutTree.removeCell(tree, 0))
    }

    @Test
    fun removeMergesUpAndFlattens() {
        // 左 | (右上 / 右下) → 刪右下 → 左 | 右
        assertEquals(
            row(listOf(0.6, 0.4), listOf(Cell, Cell)),
            LayoutTree.removeCell(row(listOf(0.6, 0.4), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell)))), 2),
        )
        // 上 / (左 | 右) → 刪上 → 只剩 (左 | 右)
        assertEquals(
            row(listOf(0.5, 0.5), listOf(Cell, Cell)),
            LayoutTree.removeCell(col(listOf(0.5, 0.5), listOf(Cell, row(listOf(0.5, 0.5), listOf(Cell, Cell)))), 0),
        )
        // 左 | (上 / (中左 | 中右)) → 刪上 → 和外層同方向，攤平成三格
        val tree = row(listOf(0.5, 0.5), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, row(listOf(0.5, 0.5), listOf(Cell, Cell))))))
        val after = LayoutTree.removeCell(tree, 1) as LayoutNode.Split
        assertEquals(SplitDir.ROW, after.dir)
        assertClose(listOf(0.5, 0.25, 0.25), after.sizes)
        assertEquals(3, LayoutTree.cellCount(after))
        // 兩格只剩一格 → 變回一格
        assertEquals(Cell, LayoutTree.removeCell(col(listOf(0.5, 0.5), listOf(Cell, Cell)), 1))
    }

    @Test
    fun removeLastCellDoesNothing() {
        assertSame(Cell, LayoutTree.removeCell(Cell, 0))
    }

    // 影片跟著格子走

    @Test
    fun slotsFollowCellsWhenSplitting() {
        // 3 格（a、b、c），後面兩個看不到的格位
        assertEquals(listOf("a", null, "b", "c", null), LayoutTree.slotsAfterSplit(listOf("a", "b", "c", null, null), 0, 3))
        // 2 格（a、b），看不到的 h 留在看不到的地方
        assertEquals(listOf("a", "b", null, "h"), LayoutTree.slotsAfterSplit(listOf("a", "b", "h", null), 1, 2))
        // 沒有空位：最後一個隱藏的來源放進新的格子，不會弄丟
        assertEquals(listOf("a", "y", "b", "x"), LayoutTree.slotsAfterSplit(listOf("a", "b", "x", "y"), 0, 2))
        // 9 個格位，長度不變
        assertEquals(9, LayoutTree.slotsAfterSplit(List<String?>(9) { "s$it" }, 7, 8).size)
    }

    @Test
    fun slotsSplitKeepsVisibleEmptyCellInPlace() {
        // Review M1：3 格 [A, 空, C]，看不到的格位全部有來源。在第 1 格切開：
        // 原本的空白格和 C 都往後移一格（不能拿看得到的空白格來補），最後一個隱藏的來源放進新格子
        val slots = listOf("A", null, "C", "H1", "H2", "H3", "H4", "H5", "H6")
        val after = LayoutTree.slotsAfterSplit(slots, 0, 3)
        assertEquals(listOf("A", "H6", null, "C", "H1", "H2", "H3", "H4", "H5"), after)
        // 看不到的格位有空位時，新格子是空白的
        val withRoom = listOf("A", null, "C", "H1", null, null, null, null, null)
        assertEquals(listOf("A", null, null, "C", "H1", null, null, null, null), LayoutTree.slotsAfterSplit(withRoom, 0, 3))
    }

    @Test
    fun slotsFollowCellsWhenRemoving() {
        // 3 格刪掉第 2 格 → 剩 2 格，b 放到第 3 個位置（隱藏）
        assertEquals(listOf("a", "c", "b", "h", null), LayoutTree.slotsAfterRemove(listOf("a", "b", "c", "h", null), 1, 2))
        assertEquals(listOf("a", "c", null, null), LayoutTree.slotsAfterRemove(listOf("a", null, "c", null), 1, 2))
    }

    // 分隔線

    @Test
    fun dividersOfEachGroup() {
        val tree = row(listOf(0.6, 0.4), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell))))
        assertEquals(
            listOf(
                TreeDivider(emptyList(), 0, TrackAxis.COLS, 0.6, 0.0, 1.0, 0.0, 1.0),
                TreeDivider(listOf(1), 0, TrackAxis.ROWS, 0.5, 0.6, 1.0, 0.0, 1.0),
            ),
            LayoutTree.dividers(tree),
        )
    }

    @Test
    fun dragDividerWithMinimumSize() {
        val tree = row(listOf(0.6, 0.4), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell))))
        val inner = LayoutTree.dividers(tree)[1]
        val moved = LayoutTree.moveDivider(tree, inner, 0.25, 720.0)
        assertEquals(0.25, rectsOf(moved)[1][3], 1e-9)
        // 拖到最上面：停在最小格子 max(90/720, 10%) = 12.5%
        assertEquals(0.125, rectsOf(LayoutTree.moveDivider(tree, inner, 0.0, 720.0))[1][3], 1e-9)
        // 雙擊回到平分
        assertEquals(0.5, rectsOf(LayoutTree.resetDivider(moved, inner, 720.0))[1][3], 1e-9)
    }

    @Test
    fun dragDividerWhenSpaceIsTooSmall() {
        // 直向切成上下 4 格後轉成橫向，高 340dp：一格至少 90/340，4 格加起來超過畫面。
        // 拖曳時停在兩側一樣不夠的位置（第 1 條線的兩側：上面 1 格、下面 1 格，各一半）
        val tree = col(List(4) { 0.25 }, List(4) { Cell })
        val first = LayoutTree.dividers(tree)[0]
        val moved = LayoutTree.moveDivider(tree, first, 0.0, 340.0) as LayoutNode.Split
        assertClose(listOf(0.25, 0.25, 0.25, 0.25), moved.sizes)
        // 比例不平均時，拖曳會把這條線拉回中間，不會一動也不動
        val uneven = col(listOf(0.1, 0.4, 0.25, 0.25), List(4) { Cell })
        val fixed = LayoutTree.moveDivider(uneven, LayoutTree.dividers(uneven)[0], 0.0, 340.0) as LayoutNode.Split
        assertClose(listOf(0.25, 0.25, 0.25, 0.25), fixed.sizes)
        assertClose(listOf(0.25, 0.25, 0.25, 0.25), (LayoutTree.resetDivider(uneven, LayoutTree.dividers(uneven)[0], 340.0) as LayoutNode.Split).sizes)
    }

    @Test
    fun sideWithSeveralCellsNeedsMoreRoom() {
        val tree = row(listOf(0.5, 0.5), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, row(listOf(0.5, 0.5), listOf(Cell, Cell))))))
        val outer = LayoutTree.dividers(tree)[0]
        // 1280 寬：一格至少 max(160/1280, 10%) = 12.5%，右側至少 25%
        val moved = LayoutTree.moveDivider(tree, outer, 1.0, 1280.0) as LayoutNode.Split
        assertEquals(0.25, moved.sizes[1], 1e-9)
    }

    // 小螢幕的顯示規則（R175）

    @Test
    fun smallScreenRules() {
        val three = CustomLayout("c1", col(List(3) { third }, List(3) { Cell }))
        val six = CustomLayout("c2", LayoutTree.presetToTree(LayoutId.GRID3, Ratios.defaults(LayoutId.GRID3)).let { tree ->
            // 刪掉 3 格變成 6 格
            (0 until 3).fold(tree) { t, _ -> LayoutTree.removeCell(t, 0) }
        })
        assertEquals(6, six.cellCount)
        val customs = listOf(three, six)
        // 工具列：小螢幕不列出超過 4 格的
        assertEquals(listOf(three), ScreenRules.availableCustomLayouts(customs, isLarge = false))
        assertEquals(customs, ScreenRules.availableCustomLayouts(customs, isLarge = true))
        // 實際顯示的版型
        assertEquals(DisplayedLayout.Custom(three), ScreenRules.displayedLayout(LayoutChoice.Custom("c1"), customs, isLarge = false))
        assertEquals(DisplayedLayout.Custom(six), ScreenRules.displayedLayout(LayoutChoice.Custom("c2"), customs, isLarge = true))
        assertEquals(DisplayedLayout.Preset(LayoutId.TWO), ScreenRules.displayedLayout(LayoutChoice.Custom("c2"), customs, isLarge = false))
        // 找不到的自訂版型用預設版型（小螢幕再換成 2）
        assertEquals(DisplayedLayout.Preset(LayoutId.GRID2), ScreenRules.displayedLayout(LayoutChoice.Custom("c9"), customs, isLarge = true))
        assertEquals(DisplayedLayout.Preset(LayoutId.TWO), ScreenRules.displayedLayout(LayoutChoice.Custom("c9"), customs, isLarge = false))
        // 固定版型照原本的規則
        assertEquals(DisplayedLayout.Preset(LayoutId.TWO), ScreenRules.displayedLayout(LayoutChoice.Preset(LayoutId.GRID3), customs, isLarge = false))
        assertEquals(DisplayedLayout.Preset(LayoutId.GRID3), ScreenRules.displayedLayout(LayoutChoice.Preset(LayoutId.GRID3), customs, isLarge = true))
        assertEquals(3, DisplayedLayout.Custom(three).cellCount)
        assertEquals(LayoutChoice.Custom("c1"), DisplayedLayout.Custom(three).choice)
    }

    // 設定檔

    private val cell = mapOf("kind" to "cell")

    @Test
    fun normalizeTreeAcceptsValidTreesOnly() {
        val good = row(listOf(0.5, 0.5), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell))))
        assertEquals(good, LayoutTree.normalizeTree(LayoutTree.encodeTree(good)))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to listOf(1), "children" to listOf(cell)))))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to listOf(0.5, 0.6), "children" to listOf(cell, cell)))))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "x", "sizes" to listOf(0.5, 0.5), "children" to listOf(cell, cell)))))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to listOf(0.5, 0.5), "children" to listOf(cell, mapOf("kind" to "bad"))))))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to listOf(1.5, -0.5), "children" to listOf(cell, cell)))))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to listOf("0.5", 0.5), "children" to listOf(cell, cell)))))
        assertNull(LayoutTree.normalizeTree(j("cell")))
        // 超過 9 格
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to List(10) { 0.1 }, "children" to List(10) { cell }))))
        assertNull(LayoutTree.normalizeTree(j(mapOf("kind" to "split", "dir" to "row", "sizes" to List(50_000) { 1.0 / 50_000 }, "children" to List(50_000) { cell }))))
        // 很深的樹：每層 2 個子節點，所以 8 層剛好 9 格可以讀；更深的一定超過 9 格，不會讀進來（不會遞迴太深）
        fun deep(levels: Int): Map<String, Any> =
            if (levels == 0) cell else mapOf("kind" to "split", "dir" to "row", "sizes" to listOf(0.5, 0.5), "children" to listOf(cell, deep(levels - 1)))
        assertEquals(9, LayoutTree.cellCount(LayoutTree.normalizeTree(j(deep(8)))!!))
        assertNull(LayoutTree.normalizeTree(j(deep(9))))
        assertNull(LayoutTree.normalizeTree(j(deep(30))))
    }

    @Test
    fun normalizeCustomLayoutsSkipsBadEntries() {
        val good = row(listOf(0.5, 0.5), listOf(Cell, col(listOf(0.5, 0.5), listOf(Cell, Cell))))
        val raw = j(
            listOf(
                mapOf("id" to "c1", "tree" to LayoutTree.encodeTree(good)),
                mapOf("id" to "c2", "tree" to mapOf("kind" to "nope")),
                mapOf("id" to "bad id", "tree" to cell),
                mapOf("id" to "c1", "tree" to cell),
                mapOf("id" to "c3", "tree" to cell),
            ),
        )
        assertEquals(listOf(CustomLayout("c1", good), CustomLayout("c3", Cell)), LayoutTree.normalizeCustomLayouts(raw))
        // 最多 5 個
        val many = j((1..7).map { mapOf("id" to "c$it", "tree" to cell) })
        assertEquals(5, LayoutTree.normalizeCustomLayouts(many).size)
        assertEquals(emptyList(), LayoutTree.normalizeCustomLayouts(j("x")))
    }

    @Test
    fun settingsKeepCustomLayoutOnlyWhenItExists() {
        val tree = mapOf("kind" to "split", "dir" to "col", "sizes" to listOf(0.5, 0.5), "children" to listOf(cell, cell))
        val customs = listOf(mapOf("id" to "c2", "tree" to tree))
        val ok = SettingsCodec.normalizeView(j(mapOf("layout" to "custom:c2", "customLayouts" to customs)))
        assertEquals(LayoutChoice.Custom("c2"), ok.layout)
        assertEquals(listOf(CustomLayout("c2", col(listOf(0.5, 0.5), listOf(Cell, Cell)))), ok.customLayouts)
        assertEquals(
            LayoutChoice.Preset(LayoutId.GRID2),
            SettingsCodec.normalizeView(j(mapOf("layout" to "custom:c9", "customLayouts" to customs))).layout,
        )
        assertEquals(emptyList(), SettingsCodec.normalizeView(j(mapOf("layout" to "1+3"))).customLayouts)
    }

    @Test
    fun settingsRoundTripInDesktopFormat() {
        val tree = row(listOf(0.6, 0.4), listOf(Cell, col(listOf(0.3, 0.7), listOf(Cell, Cell))))
        val settings = Settings(layout = LayoutChoice.Custom("c3"), customLayouts = listOf(CustomLayout("c3", tree)))
        val text = SettingsCodec.encode(settings)
        val decoded = SettingsCodec.parse(text)
        assertFalse(decoded.corrupt)
        assertEquals(settings.layout, decoded.settings.layout)
        assertEquals(settings.customLayouts, decoded.settings.customLayouts)
        // 和桌面版相同的欄位名稱
        assertTrue(text.contains("\"custom:c3\""), text)
        assertTrue(text.contains("\"customLayouts\""), text)
        // 讀桌面版寫的檔案（JSON.stringify 的格式）
        val desktop = """
        {"version":1,"layout":"custom:c1","ratios":{},"slots":[],
         "customLayouts":[{"id":"c1","tree":{"kind":"split","dir":"col","sizes":[0.25,0.5,0.25],
           "children":[{"kind":"cell"},{"kind":"cell"},{"kind":"cell"}]}}]}
        """
        val imported = SettingsCodec.parse(desktop).settings
        assertEquals(LayoutChoice.Custom("c1"), imported.layout)
        assertEquals(col(listOf(0.25, 0.5, 0.25), listOf(Cell, Cell, Cell)), imported.customLayouts.single().tree)
    }

    @Test
    fun idsAndLabels() {
        assertEquals("c1", LayoutTree.nextCustomId(emptyList()))
        assertEquals("c2", LayoutTree.nextCustomId(listOf(CustomLayout("c1", Cell), CustomLayout("c3", Cell))))
        assertEquals("自訂 2", LayoutTree.label("c2"))
        assertEquals("custom:c2", LayoutChoice.Custom("c2").raw)
        assertEquals(LayoutChoice.Preset(LayoutId.ONE_PLUS_THREE), LayoutChoice.fromRaw("1+3", emptyList()))
        assertNull(LayoutChoice.fromRaw("custom:c1", emptyList()))
    }
}
