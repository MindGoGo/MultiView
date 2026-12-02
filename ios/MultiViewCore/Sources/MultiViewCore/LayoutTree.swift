import Foundation

/// 自訂版型（R175，對應桌面版 R170）：切割樹。每個節點是一格，或「左右排列」（row）／「上下排列」（col）的一組子節點。
/// 只有純函式：格子位置、分隔線、切開、刪除、影片跟著格子走、驗證、固定版型轉成切割樹。
/// 照 Android 版的 `LayoutTree.kt`（兩輪 review 之後的版本）改寫，設定檔的格式和桌面版相同。
public enum SplitDir: String, Sendable {
    /// 子節點左右排（調整的是寬度）。
    case row
    /// 子節點上下排（調整的是高度）。
    case col

    public var axis: TrackAxis { self == .row ? .cols : .rows }
}

public indirect enum LayoutNode: Equatable, Sendable {
    case cell
    /// 一組子節點（2 個以上），sizes 是各子節點的比例，總和為 1。
    case split(dir: SplitDir, sizes: [Double], children: [LayoutNode])
}

public struct CustomLayout: Equatable, Sendable {
    public var id: String
    public var tree: LayoutNode

    public init(id: String, tree: LayoutNode) {
        self.id = id
        self.tree = tree
    }

    /// 顯示的名稱：「自訂 1」。
    public var label: String { LayoutTree.label(id) }

    public var cellCount: Int { LayoutTree.cellCount(tree) }
}

/// 自訂版型的一條分隔線：path 是那一組在樹裡的位置，index 是第 index 與 index+1 個子節點之間。
public struct TreeDivider: Equatable, Hashable, Sendable {
    public var path: [Int]
    public var index: Int
    /// cols：直的分隔線（左右拖曳）；rows：橫的分隔線（上下拖曳）。
    public var axis: TrackAxis
    /// 在整個格子區域中的位置（0–1）。
    public var pos: Double
    /// 另一個方向的起點與終點（0–1）。
    public var from: Double
    public var to: Double
    /// 這一組在分隔線移動方向上的起點與長度（0–1），拖曳時換算成組內的比例。
    public var start: Double
    public var span: Double

    public init(path: [Int], index: Int, axis: TrackAxis, pos: Double, from: Double, to: Double, start: Double, span: Double) {
        self.path = path
        self.index = index
        self.axis = axis
        self.pos = pos
        self.from = from
        self.to = to
        self.start = start
        self.span = span
    }
}

public enum LayoutTree {
    /// 最多幾格（和格位的數量相同）。小螢幕另有上限（`ScreenRules.smallMaxCustomCells`）。
    public static let maxCells = SlotRules.count
    /// 最多幾個自訂版型。
    public static let maxCustomLayouts = 5
    /// 設定檔裡 layout 指向自訂版型時的前綴。
    public static let customPrefix = "custom:"

    private static let whole = FracRect(x: 0, y: 0, w: 1, h: 1)

    public static func cellCount(_ node: LayoutNode) -> Int {
        switch node {
        case .cell: return 1
        case let .split(_, _, children): return children.reduce(0) { $0 + cellCount($1) }
        }
    }

    /// 每一格的位置，依格子編號（深度優先：先左後右、先上後下）。
    public static func rects(_ node: LayoutNode) -> [FracRect] {
        rects(node, in: whole)
    }

    private static func rects(_ node: LayoutNode, in rect: FracRect) -> [FracRect] {
        switch node {
        case .cell:
            return [rect]
        case let .split(dir, sizes, children):
            let parts = childRects(dir, sizes, rect)
            var out: [FracRect] = []
            for (index, child) in children.enumerated() {
                out += rects(child, in: parts[index])
            }
            return out
        }
    }

    public static func dividers(_ node: LayoutNode) -> [TreeDivider] {
        dividers(node, in: whole, path: [])
    }

    private static func dividers(_ node: LayoutNode, in rect: FracRect, path: [Int]) -> [TreeDivider] {
        guard case let .split(dir, sizes, children) = node else { return [] }
        let row = dir == .row
        let start = row ? rect.x : rect.y
        let span = row ? rect.w : rect.h
        let parts = childRects(dir, sizes, rect)
        var out: [TreeDivider] = []
        var offset = 0.0
        for (index, child) in children.enumerated() {
            offset += sizes[index]
            if index < children.count - 1 {
                out.append(TreeDivider(
                    path: path,
                    index: index,
                    axis: dir.axis,
                    pos: start + offset * span,
                    from: row ? rect.y : rect.x,
                    to: row ? rect.y + rect.h : rect.x + rect.w,
                    start: start,
                    span: span
                ))
            }
            out += dividers(child, in: parts[index], path: path + [index])
        }
        return out
    }

    private static func childRects(_ dir: SplitDir, _ sizes: [Double], _ rect: FracRect) -> [FracRect] {
        var offset = 0.0
        return sizes.map { size in
            let child = dir == .row
                ? FracRect(x: rect.x + offset * rect.w, y: rect.y, w: size * rect.w, h: rect.h)
                : FracRect(x: rect.x, y: rect.y + offset * rect.h, w: rect.w, h: size * rect.h)
            offset += size
            return child
        }
    }

    /// 一個節點在 axis 方向上至少要幾格寬（排在這個方向的格子數，取最多的那一條）。
    private static func minUnits(_ node: LayoutNode, _ axis: TrackAxis) -> Int {
        switch node {
        case .cell:
            return 1
        case let .split(dir, _, children):
            let units = children.map { minUnits($0, axis) }
            return dir.axis == axis ? units.reduce(0, +) : (units.max() ?? 1)
        }
    }

    private static func node(_ tree: LayoutNode, at path: [Int]) -> LayoutNode? {
        var current = tree
        for index in path {
            guard case let .split(_, _, children) = current, children.indices.contains(index) else { return nil }
            current = children[index]
        }
        return current
    }

    private static func replace(_ tree: LayoutNode, at path: [Int], with next: LayoutNode) -> LayoutNode {
        guard let first = path.first else { return next }
        guard case let .split(dir, sizes, children) = tree, children.indices.contains(first) else { return tree }
        var newChildren = children
        newChildren[first] = replace(children[first], at: Array(path.dropFirst()), with: next)
        return .split(dir: dir, sizes: sizes, children: newChildren)
    }

    /// 一組的每個子節點的邊界：[0, s0, s0+s1, …]。
    private static func edges(_ sizes: [Double]) -> [Double] {
        var out = [0.0]
        for size in sizes {
            out.append(out[out.count - 1] + size)
        }
        return out
    }

    /// 拖曳分隔線：pos 是手指在整個格子區域中的位置（0–1），containerLength 是這個方向的格子區域長度（pt）。
    /// 兩側的子節點都不能小於它們裡面的格子需要的最小長度（R125 的最小格子）。
    public static func moveDivider(_ tree: LayoutNode, _ divider: TreeDivider, to pos: Double, containerLength: Double) -> LayoutNode {
        guard let group = node(tree, at: divider.path), case let .split(dir, sizes, children) = group,
              divider.span > 0, divider.index >= 0, divider.index + 1 < children.count
        else { return tree }
        let axis = dir.axis
        let unit = LayoutMath.minFraction(axis, containerLength: containerLength) / divider.span
        let bounds = edges(sizes)
        let low = bounds[divider.index] + Double(minUnits(children[divider.index], axis)) * unit
        let high = bounds[divider.index + 2] - Double(minUnits(children[divider.index + 1], axis)) * unit
        // 轉向、改變畫面大小後空間不夠（兩側的最小長度加起來超過這一段）：
        // 停在兩側一樣不夠的位置，拖曳、雙擊才有反應，不會像壞掉一樣不動
        let local = low > high
            ? (low + high) / 2
            : min(max((pos - divider.start) / divider.span, low), high)
        var newSizes = sizes
        newSizes[divider.index] = local - bounds[divider.index]
        newSizes[divider.index + 1] = bounds[divider.index + 2] - local
        return replace(tree, at: divider.path, with: .split(dir: dir, sizes: newSizes, children: children))
    }

    /// 雙擊分隔線：這條邊界移回這一組平分的位置。
    public static func resetDivider(_ tree: LayoutNode, _ divider: TreeDivider, containerLength: Double) -> LayoutNode {
        guard let group = node(tree, at: divider.path), case let .split(_, _, children) = group else { return tree }
        let pos = divider.start + Double(divider.index + 1) / Double(children.count) * divider.span
        return moveDivider(tree, divider, to: pos, containerLength: containerLength)
    }

    /// 第 index 格在樹裡的位置。
    private static func cellPath(_ tree: LayoutNode, _ index: Int) -> [Int]? {
        var count = 0
        func walk(_ node: LayoutNode, _ path: [Int]) -> [Int]? {
            switch node {
            case .cell:
                defer { count += 1 }
                return count == index ? path : nil
            case let .split(_, _, children):
                for (position, child) in children.enumerated() {
                    if let found = walk(child, path + [position]) { return found }
                }
                return nil
            }
        }
        return walk(tree, [])
    }

    public enum SplitBlock: Equatable, Sendable {
        /// 已經達到格數上限。
        case max
        /// 切開後的兩格會小於最小格子。
        case small
    }

    /// 能不能把第 index 格切開；可以時回傳 nil。
    /// width、height 是格子區域的大小（pt）；maxCells 是格數上限（大螢幕 9、小螢幕 4）。
    public static func splitBlocked(
        _ tree: LayoutNode, _ index: Int, _ dir: SplitDir, width: Double, height: Double, maxCells: Int = LayoutTree.maxCells
    ) -> SplitBlock? {
        if cellCount(tree) >= maxCells { return .max }
        let all = rects(tree)
        guard all.indices.contains(index) else { return .small }
        let rect = all[index]
        let axis = dir.axis
        let length = axis == .cols ? rect.w : rect.h
        let container = axis == .cols ? width : height
        return length / 2 < LayoutMath.minFraction(axis, containerLength: container) - 1e-9 ? .small : nil
    }

    /// 把第 index 格平分成兩格，新的格子在右邊（row）或下面（col），編號是 index + 1。
    /// 這一格原本就在同方向的一組裡時，在同一層多加一格（這一格和新格平分它原本的大小）。
    public static func splitCell(_ tree: LayoutNode, _ index: Int, _ dir: SplitDir) -> LayoutNode {
        guard let path = cellPath(tree, index) else { return tree }
        let parentPath = Array(path.dropLast())
        if let last = path.last, let parent = node(tree, at: parentPath),
           case let .split(parentDir, sizes, children) = parent, parentDir == dir {
            let half = sizes[last] / 2
            var newSizes = sizes
            newSizes[last] = half
            newSizes.insert(half, at: last + 1)
            var newChildren = children
            newChildren.insert(.cell, at: last + 1)
            return replace(tree, at: parentPath, with: .split(dir: dir, sizes: newSizes, children: newChildren))
        }
        return replace(tree, at: path, with: .split(dir: dir, sizes: [0.5, 0.5], children: [.cell, .cell]))
    }

    /// 拿掉第 index 格：空間交給同一層的前一格（沒有時給後一格）；
    /// 同一層只剩一個時，它往上併入上一層（和上一層同方向時把它的子節點攤平進去）。只剩 1 格時不變。
    public static func removeCell(_ tree: LayoutNode, _ index: Int) -> LayoutNode {
        guard let path = cellPath(tree, index), let position = path.last else { return tree }
        let parentPath = Array(path.dropLast())
        guard let parent = node(tree, at: parentPath), case let .split(dir, sizes, children) = parent else { return tree }
        var newSizes = sizes
        var newChildren = children
        let receiver = position > 0 ? position - 1 : position + 1
        newSizes[receiver] += newSizes[position]
        newSizes.remove(at: position)
        newChildren.remove(at: position)
        if newChildren.count > 1 {
            return replace(tree, at: parentPath, with: .split(dir: dir, sizes: newSizes, children: newChildren))
        }
        // 這一組只剩一個：用它取代這一組
        let only = newChildren[0]
        guard let at = parentPath.last else { return only }
        let grandPath = Array(parentPath.dropLast())
        if let grand = node(tree, at: grandPath), case let .split(grandDir, grandSizes, grandChildren) = grand,
           case let .split(onlyDir, onlySizes, onlyChildren) = only, onlyDir == grandDir {
            // 和上一層同方向：攤平
            let share = grandSizes[at]
            var sizes2 = grandSizes
            sizes2.replaceSubrange(at...at, with: onlySizes.map { $0 * share })
            var children2 = grandChildren
            children2.replaceSubrange(at...at, with: onlyChildren)
            return replace(tree, at: grandPath, with: .split(dir: grandDir, sizes: sizes2, children: children2))
        }
        return replace(tree, at: parentPath, with: only)
    }

    /// 切開第 index 格後，格子裡的影片跟著格子走：新的空白格在 index + 1，後面的往後移一格。
    /// count 是切開前的格數：只從看不到的格位（count 以後）找一個空位拿掉，看得到的格子才會全部往後移；
    /// 看不到的格位都有來源時，最後一個（暫時隱藏的）來源放進新的格子，不會弄丟。
    public static func slotsAfterSplit<T>(_ slots: [T?], _ index: Int, count: Int) -> [T?] {
        guard slots.indices.contains(index) else { return slots }
        var next = slots
        let lowest = Swift.max(count, index + 1)
        let empty = lowest < next.count
            ? (lowest..<next.count).reversed().first { next[$0] == nil }
            : nil
        if let empty {
            next.remove(at: empty)
            next.insert(nil, at: index + 1)
        } else {
            let last = next.removeLast()
            next.insert(last, at: Swift.min(index + 1, next.count))
        }
        return next
    }

    /// 拿掉第 index 格後：後面的格子往前移一格，這一格的影片放到第一個看不到的格位（count 是拿掉之後的格數），
    /// 變成暫時隱藏的來源。
    public static func slotsAfterRemove<T>(_ slots: [T?], _ index: Int, count: Int) -> [T?] {
        guard slots.indices.contains(index) else { return slots }
        var next = slots
        let removed = next.remove(at: index)
        next.insert(removed, at: Swift.min(Swift.max(count, 0), next.count))
        return next
    }

    /// 固定版型轉成切割樹（複製成自訂版型時用），保留目前的比例。
    /// stacked：`2` 版型在小螢幕直向時上下排列，複製成上下排列（畫面上看到的樣子）。
    public static func presetToTree(_ layout: LayoutID, _ ratios: Ratios, stacked: Bool = false) -> LayoutNode {
        let valid = ratios.isValid(for: layout) ? ratios : Ratios.defaults(for: layout)
        func cells(_ count: Int) -> [LayoutNode] { Array(repeating: .cell, count: count) }
        switch layout {
        case .one:
            return .cell
        case .two:
            return .split(dir: stacked ? .col : .row, sizes: valid.cols, children: cells(2))
        case .onePlusThree:
            return .split(dir: .row, sizes: valid.cols, children: [.cell, .split(dir: .col, sizes: valid.rows, children: cells(3))])
        case .grid2, .grid3:
            let row = LayoutNode.split(dir: .row, sizes: valid.cols, children: cells(valid.cols.count))
            return .split(dir: .col, sizes: valid.rows, children: Array(repeating: row, count: valid.rows.count))
        }
    }

    /// 讀設定檔的切割樹；不合法時回傳 nil。
    public static func normalizeTree(_ raw: Any?, depth: Int = 0) -> LayoutNode? {
        guard let object = JSON.object(raw), depth <= maxCells else { return nil }
        let kind = JSON.string(object["kind"])
        if kind == "cell" { return .cell }
        guard kind == "split",
              let dir = JSON.string(object["dir"]).flatMap(SplitDir.init(rawValue:)),
              let sizesRaw = JSON.array(object["sizes"]),
              let childrenRaw = JSON.array(object["children"]),
              // 一組最多 9 個子節點：太多時直接略過，不逐一讀完
              (2...maxCells).contains(childrenRaw.count), sizesRaw.count == childrenRaw.count
        else { return nil }
        var sizes: [Double] = []
        for value in sizesRaw {
            guard let size = JSON.number(value), size > 0 else { return nil }
            sizes.append(size)
        }
        guard abs(sizes.reduce(0, +) - 1) <= 1e-6 else { return nil }
        var children: [LayoutNode] = []
        for child in childrenRaw {
            guard let normalized = normalizeTree(child, depth: depth + 1) else { return nil }
            children.append(normalized)
        }
        let node = LayoutNode.split(dir: dir, sizes: sizes, children: children)
        return cellCount(node) <= maxCells ? node : nil
    }

    public static func encodeTree(_ node: LayoutNode) -> [String: Any] {
        switch node {
        case .cell:
            return ["kind": "cell"]
        case let .split(dir, sizes, children):
            return ["kind": "split", "dir": dir.rawValue, "sizes": sizes, "children": children.map(encodeTree)]
        }
    }

    /// 讀設定檔的自訂版型：不合法的略過，id 重複的只留第一個，最多 5 個。
    public static func normalizeCustomLayouts(_ raw: Any?) -> [CustomLayout] {
        guard let list = JSON.array(raw) else { return [] }
        var out: [CustomLayout] = []
        for item in list {
            guard let entry = JSON.object(item),
                  let id = JSON.string(entry["id"]), isValidID(id),
                  !out.contains(where: { $0.id == id }),
                  let tree = normalizeTree(entry["tree"])
            else { continue }
            out.append(CustomLayout(id: id, tree: tree))
            if out.count >= maxCustomLayouts { break }
        }
        return out
    }

    public static func encodeCustomLayouts(_ layouts: [CustomLayout]) -> [[String: Any]] {
        layouts.map { ["id": $0.id, "tree": encodeTree($0.tree)] }
    }

    /// `c` 加 1–6 位數字（和桌面版的 `/^c\d{1,6}$/` 相同）。
    static func isValidID(_ id: String) -> Bool {
        guard id.hasPrefix("c") else { return false }
        let digits = id.dropFirst()
        return (1...6).contains(digits.count) && digits.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// 新的自訂版型的 id：c1、c2…，用沒用過的最小號碼。
    public static func nextCustomID(_ layouts: [CustomLayout]) -> String {
        var number = 1
        while layouts.contains(where: { $0.id == "c\(number)" }) {
            number += 1
        }
        return "c\(number)"
    }

    public static func label(_ id: String) -> String {
        "自訂 \(id.dropFirst())"
    }
}
