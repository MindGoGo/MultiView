import XCTest
@testable import MultiViewCore

/// 自訂版型（R175 AC13）：切割樹。照搬 Android 版的 `LayoutTreeTest.kt`。
final class LayoutTreeTests: XCTestCase {
    private func row(_ sizes: [Double], _ children: [LayoutNode]) -> LayoutNode {
        .split(dir: .row, sizes: sizes, children: children)
    }

    private func col(_ sizes: [Double], _ children: [LayoutNode]) -> LayoutNode {
        .split(dir: .col, sizes: sizes, children: children)
    }

    private func rectsOf(_ tree: LayoutNode) -> [[Double]] {
        LayoutTree.rects(tree).map { [$0.x, $0.y, $0.w, $0.h] }
    }

    private func assertClose(_ expected: [Double], _ actual: [Double], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(expected.count, actual.count, "\(actual)", file: file, line: line)
        for (a, b) in zip(expected, actual) {
            XCTAssertEqual(a, b, accuracy: 1e-9, "\(actual)", file: file, line: line)
        }
    }

    private func sizes(_ node: LayoutNode) -> [Double] {
        if case let .split(_, sizes, _) = node { return sizes }
        return []
    }

    private let third = 1.0 / 3

    // MARK: 格子位置與編號

    func testCellOrderLeftThenTopRightThenBottomRight() {
        let tree = row([0.6, 0.4], [.cell, col([0.5, 0.5], [.cell, .cell])])
        XCTAssertEqual(LayoutTree.cellCount(tree), 3)
        XCTAssertEqual(rectsOf(tree), [[0, 0, 0.6, 1], [0.6, 0, 0.4, 0.5], [0.6, 0.5, 0.4, 0.5]])
    }

    func testPresetToTreeKeepsPositions() {
        for layout in LayoutID.allCases {
            let ratios = Ratios.defaults(for: layout)
            let a = LayoutTree.rects(LayoutTree.presetToTree(layout, ratios))
            let b = LayoutMath.cellRects(layout, ratios)
            XCTAssertEqual(a.count, b.count, layout.rawValue)
            for (x, y) in zip(a, b) {
                assertClose([y.x, y.y, y.w, y.h], [x.x, x.y, x.w, x.h])
            }
        }
        // 保留目前的比例
        let rects = LayoutTree.rects(LayoutTree.presetToTree(.onePlusThree, Ratios(cols: [0.7, 0.3], rows: [0.2, 0.3, 0.5])))
        assertClose([0.7, 0.5], [rects[0].w, rects[3].h])
    }

    func testStackedTwoBecomesTopAndBottom() {
        // 小螢幕直向的 `2` 上下排列：複製成上下排列（R175）
        let ratios = Ratios(cols: [0.6, 0.4], rows: [1])
        let tree = LayoutTree.presetToTree(.two, ratios, stacked: true)
        XCTAssertEqual(tree, col([0.6, 0.4], [.cell, .cell]))
        let expected = LayoutMath.cellRects(.two, ratios, stacked: true).map { [$0.x, $0.y, $0.w, $0.h] }
        XCTAssertEqual(rectsOf(tree), expected)
        XCTAssertEqual(LayoutTree.presetToTree(.one, Ratios.defaults(for: .one), stacked: true), .cell)
    }

    func testVisibilityUsesCellCount() {
        let count = LayoutTree.cellCount(col([third, third, third], [.cell, .cell, .cell]))
        XCTAssertTrue(SlotRules.isVisible(2, cellCount: count))
        XCTAssertFalse(SlotRules.isVisible(3, cellCount: count))
        let url = "https://youtu.be/jfKfPfyJRdk"
        let source = CellSource(url: url, parsed: SourceParser.parse(url)!)
        let other = CellSource(url: url, parsed: SourceParser.parse(url)!)
        let slots: Slots = [source, nil, nil, other, nil, nil, nil, nil, nil]
        XCTAssertEqual(SlotRules.hiddenCount(slots, cellCount: count), 1)
        XCTAssertEqual(SlotRules.firstEmptyVisible(slots, cellCount: count), 1)
    }

    // MARK: 切開

    func testSplitTwiceMakesThreeInOneGroup() {
        let t1 = LayoutTree.splitCell(.cell, 0, .col)
        XCTAssertEqual(t1, col([0.5, 0.5], [.cell, .cell]))
        XCTAssertEqual(LayoutTree.splitCell(t1, 1, .col), col([0.5, 0.25, 0.25], [.cell, .cell, .cell]))
        XCTAssertEqual(LayoutTree.splitCell(t1, 0, .col), col([0.25, 0.25, 0.5], [.cell, .cell, .cell]))
    }

    func testSplitOtherDirectionMakesNewGroup() {
        let tree = LayoutTree.splitCell(row([0.5, 0.5], [.cell, .cell]), 1, .col)
        XCTAssertEqual(tree, row([0.5, 0.5], [.cell, col([0.5, 0.5], [.cell, .cell])]))
        XCTAssertEqual(rectsOf(tree)[2], [0.5, 0.5, 0.5, 0.5])
    }

    func testSplitBlockedWhenTooSmall() {
        XCTAssertNil(LayoutTree.splitBlocked(.cell, 0, .row, width: 1280, height: 720))
        let narrow = row([0.85, 0.15], [.cell, .cell])
        XCTAssertEqual(LayoutTree.splitBlocked(narrow, 1, .row, width: 1280, height: 720), .small)
        XCTAssertNil(LayoutTree.splitBlocked(narrow, 1, .col, width: 1280, height: 720))
        XCTAssertNil(LayoutTree.splitBlocked(.cell, 0, .col, width: 1280, height: 180))
        XCTAssertEqual(LayoutTree.splitBlocked(.cell, 0, .col, width: 1280, height: 170), .small)
        // iPhone 直向 390pt 寬：左右切成 195pt 可以，再切成 97pt 不行
        let phone = LayoutTree.splitCell(.cell, 0, .row)
        XCTAssertNil(LayoutTree.splitBlocked(.cell, 0, .row, width: 390, height: 800))
        XCTAssertEqual(LayoutTree.splitBlocked(phone, 0, .row, width: 390, height: 800), .small)
        XCTAssertEqual(LayoutTree.splitBlocked(.cell, 3, .row, width: 1280, height: 720), .small)
    }

    func testSplitBlockedAtCellLimit() {
        let nine = LayoutTree.presetToTree(.grid3, Ratios.defaults(for: .grid3))
        XCTAssertEqual(LayoutTree.cellCount(nine), LayoutTree.maxCells)
        XCTAssertEqual(LayoutTree.splitBlocked(nine, 0, .row, width: 4000, height: 4000), .max)
        // iPhone 最多 4 格（R175）
        let small = ScreenRules.maxCustomCells(isLarge: false)
        XCTAssertEqual(small, 4)
        let four = col(Array(repeating: 0.25, count: 4), Array(repeating: .cell, count: 4))
        XCTAssertEqual(LayoutTree.splitBlocked(four, 0, .row, width: 390, height: 800, maxCells: small), .max)
        let three = col([third, third, third], [.cell, .cell, .cell])
        XCTAssertNil(LayoutTree.splitBlocked(three, 0, .row, width: 390, height: 800, maxCells: small))
        // iPad 可以超過 4 格
        XCTAssertNil(LayoutTree.splitBlocked(four, 0, .row, width: 1000, height: 1000, maxCells: ScreenRules.maxCustomCells(isLarge: true)))
    }

    // MARK: 刪除

    func testRemoveGivesSpaceToPreviousOrNext() {
        let tree = col([0.2, 0.3, 0.5], [.cell, .cell, .cell])
        XCTAssertEqual(LayoutTree.removeCell(tree, 1), col([0.5, 0.5], [.cell, .cell]))
        XCTAssertEqual(LayoutTree.removeCell(tree, 0), col([0.5, 0.5], [.cell, .cell]))
    }

    func testRemoveMergesUpAndFlattens() {
        XCTAssertEqual(
            LayoutTree.removeCell(row([0.6, 0.4], [.cell, col([0.5, 0.5], [.cell, .cell])]), 2),
            row([0.6, 0.4], [.cell, .cell])
        )
        XCTAssertEqual(
            LayoutTree.removeCell(col([0.5, 0.5], [.cell, row([0.5, 0.5], [.cell, .cell])]), 0),
            row([0.5, 0.5], [.cell, .cell])
        )
        let tree = row([0.5, 0.5], [.cell, col([0.5, 0.5], [.cell, row([0.5, 0.5], [.cell, .cell])])])
        let after = LayoutTree.removeCell(tree, 1)
        guard case let .split(dir, afterSizes, _) = after else { return XCTFail("\(after)") }
        XCTAssertEqual(dir, .row)
        assertClose([0.5, 0.25, 0.25], afterSizes)
        XCTAssertEqual(LayoutTree.cellCount(after), 3)
        XCTAssertEqual(LayoutTree.removeCell(col([0.5, 0.5], [.cell, .cell]), 1), .cell)
    }

    func testRemoveLastCellDoesNothing() {
        XCTAssertEqual(LayoutTree.removeCell(.cell, 0), .cell)
    }

    // MARK: 影片跟著格子走

    func testSlotsFollowCellsWhenSplitting() {
        XCTAssertEqual(LayoutTree.slotsAfterSplit(["a", "b", "c", nil, nil], 0, count: 3), ["a", nil, "b", "c", nil])
        XCTAssertEqual(LayoutTree.slotsAfterSplit(["a", "b", "h", nil], 1, count: 2), ["a", "b", nil, "h"])
        XCTAssertEqual(LayoutTree.slotsAfterSplit(["a", "b", "x", "y"], 0, count: 2), ["a", "y", "b", "x"])
        XCTAssertEqual(LayoutTree.slotsAfterSplit((0..<9).map { Optional("s\($0)") }, 7, count: 8).count, 9)
    }

    func testSlotsSplitKeepsVisibleEmptyCellInPlace() {
        // 3 格 [A, 空, C]，看不到的格位全部有來源：原本的空白格和 C 都往後移，最後一個隱藏的來源放進新格子
        let slots: [String?] = ["A", nil, "C", "H1", "H2", "H3", "H4", "H5", "H6"]
        XCTAssertEqual(LayoutTree.slotsAfterSplit(slots, 0, count: 3), ["A", "H6", nil, "C", "H1", "H2", "H3", "H4", "H5"])
        let withRoom: [String?] = ["A", nil, "C", "H1", nil, nil, nil, nil, nil]
        XCTAssertEqual(LayoutTree.slotsAfterSplit(withRoom, 0, count: 3), ["A", nil, nil, "C", "H1", nil, nil, nil, nil])
    }

    func testSlotsFollowCellsWhenRemoving() {
        XCTAssertEqual(LayoutTree.slotsAfterRemove(["a", "b", "c", "h", nil], 1, count: 2), ["a", "c", "b", "h", nil])
        XCTAssertEqual(LayoutTree.slotsAfterRemove(["a", nil, "c", nil], 1, count: 2), ["a", "c", nil, nil])
    }

    // MARK: 分隔線

    func testDividersOfEachGroup() {
        let tree = row([0.6, 0.4], [.cell, col([0.5, 0.5], [.cell, .cell])])
        XCTAssertEqual(LayoutTree.dividers(tree), [
            TreeDivider(path: [], index: 0, axis: .cols, pos: 0.6, from: 0, to: 1, start: 0, span: 1),
            TreeDivider(path: [1], index: 0, axis: .rows, pos: 0.5, from: 0.6, to: 1, start: 0, span: 1),
        ])
    }

    func testDragDividerWithMinimumSize() {
        let tree = row([0.6, 0.4], [.cell, col([0.5, 0.5], [.cell, .cell])])
        let inner = LayoutTree.dividers(tree)[1]
        let moved = LayoutTree.moveDivider(tree, inner, to: 0.25, containerLength: 720)
        XCTAssertEqual(rectsOf(moved)[1][3], 0.25, accuracy: 1e-9)
        XCTAssertEqual(rectsOf(LayoutTree.moveDivider(tree, inner, to: 0, containerLength: 720))[1][3], 0.125, accuracy: 1e-9)
        XCTAssertEqual(rectsOf(LayoutTree.resetDivider(moved, inner, containerLength: 720))[1][3], 0.5, accuracy: 1e-9)
    }

    func testDragDividerWhenSpaceIsTooSmall() {
        // 上下 4 格轉成橫向、高 340pt：4 格的最小高度加起來超過畫面，拖曳時停在兩側一樣不夠的位置
        let tree = col(Array(repeating: 0.25, count: 4), Array(repeating: .cell, count: 4))
        let moved = LayoutTree.moveDivider(tree, LayoutTree.dividers(tree)[0], to: 0, containerLength: 340)
        assertClose([0.25, 0.25, 0.25, 0.25], sizes(moved))
        let uneven = col([0.1, 0.4, 0.25, 0.25], Array(repeating: .cell, count: 4))
        let first = LayoutTree.dividers(uneven)[0]
        assertClose([0.25, 0.25, 0.25, 0.25], sizes(LayoutTree.moveDivider(uneven, first, to: 0, containerLength: 340)))
        assertClose([0.25, 0.25, 0.25, 0.25], sizes(LayoutTree.resetDivider(uneven, first, containerLength: 340)))
    }

    func testSideWithSeveralCellsNeedsMoreRoom() {
        let tree = row([0.5, 0.5], [.cell, col([0.5, 0.5], [.cell, row([0.5, 0.5], [.cell, .cell])])])
        let outer = LayoutTree.dividers(tree)[0]
        let moved = LayoutTree.moveDivider(tree, outer, to: 1, containerLength: 1280)
        XCTAssertEqual(sizes(moved)[1], 0.25, accuracy: 1e-9)
    }

    // MARK: 小螢幕的顯示規則（R175）

    func testSmallScreenRules() {
        let three = CustomLayout(id: "c1", tree: col([third, third, third], [.cell, .cell, .cell]))
        var sixTree = LayoutTree.presetToTree(.grid3, Ratios.defaults(for: .grid3))
        for _ in 0..<3 {
            sixTree = LayoutTree.removeCell(sixTree, 0)
        }
        let six = CustomLayout(id: "c2", tree: sixTree)
        XCTAssertEqual(six.cellCount, 6)
        let customs = [three, six]
        XCTAssertEqual(ScreenRules.availableCustomLayouts(customs, isLarge: false), [three])
        XCTAssertEqual(ScreenRules.availableCustomLayouts(customs, isLarge: true), customs)
        XCTAssertEqual(ScreenRules.displayedLayout(.custom("c1"), customs: customs, isLarge: false), .custom(three))
        XCTAssertEqual(ScreenRules.displayedLayout(.custom("c2"), customs: customs, isLarge: true), .custom(six))
        XCTAssertEqual(ScreenRules.displayedLayout(.custom("c2"), customs: customs, isLarge: false), .preset(.two))
        XCTAssertEqual(ScreenRules.displayedLayout(.custom("c9"), customs: customs, isLarge: true), .preset(.grid2))
        XCTAssertEqual(ScreenRules.displayedLayout(.custom("c9"), customs: customs, isLarge: false), .preset(.two))
        XCTAssertEqual(ScreenRules.displayedLayout(.preset(.grid3), customs: customs, isLarge: false), .preset(.two))
        XCTAssertEqual(ScreenRules.displayedLayout(.preset(.grid3), customs: customs, isLarge: true), .preset(.grid3))
        XCTAssertEqual(DisplayedLayout.custom(three).cellCount, 3)
        XCTAssertEqual(DisplayedLayout.custom(three).choice, .custom("c1"))
    }

    // MARK: 設定檔

    private let cell: [String: Any] = ["kind": "cell"]

    private func split(_ dir: String, _ sizes: [Any], _ children: [Any]) -> [String: Any] {
        ["kind": "split", "dir": dir, "sizes": sizes, "children": children]
    }

    func testNormalizeTreeAcceptsValidTreesOnly() {
        let good = row([0.5, 0.5], [.cell, col([0.5, 0.5], [.cell, .cell])])
        XCTAssertEqual(LayoutTree.normalizeTree(LayoutTree.encodeTree(good)), good)
        XCTAssertNil(LayoutTree.normalizeTree(split("row", [1], [cell])))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", [0.5, 0.6], [cell, cell])))
        XCTAssertNil(LayoutTree.normalizeTree(split("x", [0.5, 0.5], [cell, cell])))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", [0.5, 0.5], [cell, ["kind": "bad"]])))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", [1.5, -0.5], [cell, cell])))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", ["0.5", 0.5], [cell, cell])))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", [true, 0.5], [cell, cell])))
        XCTAssertNil(LayoutTree.normalizeTree("cell"))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", Array(repeating: 0.1, count: 10), Array(repeating: cell, count: 10))))
        XCTAssertNil(LayoutTree.normalizeTree(split("row", Array(repeating: 1.0 / 50_000, count: 50_000), Array(repeating: cell, count: 50_000))))
        // 很深的樹：每層 2 個子節點，8 層剛好 9 格可以讀；更深的一定超過 9 格
        func deep(_ levels: Int) -> [String: Any] {
            levels == 0 ? cell : split("row", [0.5, 0.5], [cell, deep(levels - 1)])
        }
        XCTAssertEqual(LayoutTree.normalizeTree(deep(8)).map(LayoutTree.cellCount), 9)
        XCTAssertNil(LayoutTree.normalizeTree(deep(9)))
        XCTAssertNil(LayoutTree.normalizeTree(deep(30)))
    }

    func testNormalizeCustomLayoutsSkipsBadEntries() {
        let good = row([0.5, 0.5], [.cell, col([0.5, 0.5], [.cell, .cell])])
        let raw: [Any] = [
            ["id": "c1", "tree": LayoutTree.encodeTree(good)],
            ["id": "c2", "tree": ["kind": "nope"]],
            ["id": "bad id", "tree": cell],
            ["id": "c1", "tree": cell],
            ["id": "c3", "tree": cell],
        ]
        XCTAssertEqual(LayoutTree.normalizeCustomLayouts(raw), [CustomLayout(id: "c1", tree: good), CustomLayout(id: "c3", tree: .cell)])
        let many: [Any] = (1...7).map { ["id": "c\($0)", "tree": cell] }
        XCTAssertEqual(LayoutTree.normalizeCustomLayouts(many).count, 5)
        XCTAssertEqual(LayoutTree.normalizeCustomLayouts("x"), [])
    }

    func testSettingsKeepCustomLayoutOnlyWhenItExists() {
        let customs: [Any] = [["id": "c2", "tree": split("col", [0.5, 0.5], [cell, cell])]]
        let ok = SettingsCodec.normalizeView(["layout": "custom:c2", "customLayouts": customs])
        XCTAssertEqual(ok.layout, .custom("c2"))
        XCTAssertEqual(ok.customLayouts, [CustomLayout(id: "c2", tree: col([0.5, 0.5], [.cell, .cell]))])
        XCTAssertEqual(SettingsCodec.normalizeView(["layout": "custom:c9", "customLayouts": customs]).layout, .preset(.grid2))
        XCTAssertEqual(SettingsCodec.normalizeView(["layout": "1+3"]).customLayouts, [])
    }

    func testSettingsRoundTripInDesktopFormat() {
        let tree = row([0.6, 0.4], [.cell, col([0.3, 0.7], [.cell, .cell])])
        let settings = Settings(layout: .custom("c3"), customLayouts: [CustomLayout(id: "c3", tree: tree)])
        let text = SettingsCodec.encode(settings)
        let decoded = SettingsCodec.parse(text)
        XCTAssertFalse(decoded.corrupt)
        XCTAssertEqual(decoded.settings.layout, settings.layout)
        XCTAssertEqual(decoded.settings.customLayouts, settings.customLayouts)
        XCTAssertTrue(text.contains("\"custom:c3\""), text)
        XCTAssertTrue(text.contains("\"customLayouts\""), text)
        // 讀桌面版、Android 版寫的檔案
        let desktop = """
        {"version":1,"layout":"custom:c1","ratios":{},"slots":[],
         "customLayouts":[{"id":"c1","tree":{"kind":"split","dir":"col","sizes":[0.25,0.5,0.25],
           "children":[{"kind":"cell"},{"kind":"cell"},{"kind":"cell"}]}}]}
        """
        let imported = SettingsCodec.parse(desktop).settings
        XCTAssertEqual(imported.layout, .custom("c1"))
        XCTAssertEqual(imported.customLayouts.first?.tree, col([0.25, 0.5, 0.25], [.cell, .cell, .cell]))
    }

    func testIDsAndLabels() {
        XCTAssertEqual(LayoutTree.nextCustomID([]), "c1")
        XCTAssertEqual(LayoutTree.nextCustomID([CustomLayout(id: "c1", tree: .cell), CustomLayout(id: "c3", tree: .cell)]), "c2")
        XCTAssertEqual(LayoutTree.label("c2"), "自訂 2")
        XCTAssertEqual(LayoutChoice.custom("c2").raw, "custom:c2")
        XCTAssertEqual(LayoutChoice.fromRaw("1+3", customs: []), .preset(.onePlusThree))
        XCTAssertNil(LayoutChoice.fromRaw("custom:c1", customs: []))
        XCTAssertTrue(LayoutTree.isValidID("c123456"))
        XCTAssertFalse(LayoutTree.isValidID("c1234567"))
        XCTAssertFalse(LayoutTree.isValidID("c"))
        XCTAssertFalse(LayoutTree.isValidID("cx"))
    }
}
