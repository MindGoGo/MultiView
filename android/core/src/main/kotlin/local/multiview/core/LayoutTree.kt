package local.multiview.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.abs

/**
 * 自訂版型（R175，對應桌面版 R170）：切割樹。每個節點是一格，或「左右排列」（ROW）／「上下排列」（COL）的一組子節點。
 * 只有純函式：格子位置、分隔線、切開、刪除、影片跟著格子走、驗證、固定版型轉成切割樹。
 * 照桌面版的 `src/lib/layoutTree.ts` 改寫，設定檔的格式相同。
 */
enum class SplitDir(val raw: String) {
    /** 子節點左右排（調整的是寬度）。 */
    ROW("row"),

    /** 子節點上下排（調整的是高度）。 */
    COL("col");

    val axis: TrackAxis get() = if (this == ROW) TrackAxis.COLS else TrackAxis.ROWS

    companion object {
        fun fromRaw(raw: String?): SplitDir? = entries.firstOrNull { it.raw == raw }
    }
}

sealed interface LayoutNode {
    data object Cell : LayoutNode

    /** 一組子節點（2 個以上），sizes 是各子節點的比例，總和為 1。 */
    data class Split(val dir: SplitDir, val sizes: List<Double>, val children: List<LayoutNode>) : LayoutNode
}

data class CustomLayout(val id: String, val tree: LayoutNode) {
    /** 顯示的名稱：「自訂 1」。 */
    val label: String get() = LayoutTree.label(id)

    val cellCount: Int get() = LayoutTree.cellCount(tree)
}

/** 自訂版型的一條分隔線：path 是那一組在樹裡的位置，index 是第 index 與 index+1 個子節點之間。 */
data class TreeDivider(
    val path: List<Int>,
    val index: Int,
    /** COLS：直的分隔線（左右拖曳）；ROWS：橫的分隔線（上下拖曳）。 */
    val axis: TrackAxis,
    /** 在整個格子區域中的位置（0–1）。 */
    val pos: Double,
    /** 另一個方向的起點與終點（0–1）。 */
    val from: Double,
    val to: Double,
    /** 這一組在分隔線移動方向上的起點與長度（0–1），拖曳時換算成組內的比例。 */
    val start: Double,
    val span: Double,
)

object LayoutTree {
    /** 最多幾格（和格位的數量相同）。小螢幕另有上限（[ScreenRules.SMALL_MAX_CUSTOM_CELLS]）。 */
    const val MAX_CELLS = SlotRules.COUNT

    /** 最多幾個自訂版型。 */
    const val MAX_CUSTOM_LAYOUTS = 5

    /** 設定檔裡 layout 指向自訂版型時的前綴。 */
    const val CUSTOM_PREFIX = "custom:"

    private val WHOLE = FracRect(0.0, 0.0, 1.0, 1.0)
    private val ID_PATTERN = Regex("^c\\d{1,6}$")

    fun cellCount(node: LayoutNode): Int = when (node) {
        LayoutNode.Cell -> 1
        is LayoutNode.Split -> node.children.sumOf(::cellCount)
    }

    /** 每一格的位置，依格子編號（深度優先：先左後右、先上後下）。 */
    fun rects(node: LayoutNode, rect: FracRect = WHOLE): List<FracRect> = when (node) {
        LayoutNode.Cell -> listOf(rect)
        is LayoutNode.Split -> childRects(node, rect).flatMapIndexed { index, child -> rects(node.children[index], child) }
    }

    fun dividers(node: LayoutNode, rect: FracRect = WHOLE, path: List<Int> = emptyList()): List<TreeDivider> {
        if (node !is LayoutNode.Split) return emptyList()
        val row = node.dir == SplitDir.ROW
        val start = if (row) rect.x else rect.y
        val span = if (row) rect.w else rect.h
        val out = mutableListOf<TreeDivider>()
        var offset = 0.0
        childRects(node, rect).forEachIndexed { index, child ->
            offset += node.sizes[index]
            if (index < node.children.size - 1) {
                out += TreeDivider(
                    path = path,
                    index = index,
                    axis = node.dir.axis,
                    pos = start + offset * span,
                    from = if (row) rect.y else rect.x,
                    to = if (row) rect.y + rect.h else rect.x + rect.w,
                    start = start,
                    span = span,
                )
            }
            out += dividers(node.children[index], child, path + index)
        }
        return out
    }

    private fun childRects(node: LayoutNode.Split, rect: FracRect): List<FracRect> {
        var offset = 0.0
        return node.sizes.map { size ->
            val child = if (node.dir == SplitDir.ROW) {
                FracRect(rect.x + offset * rect.w, rect.y, size * rect.w, rect.h)
            } else {
                FracRect(rect.x, rect.y + offset * rect.h, rect.w, size * rect.h)
            }
            offset += size
            child
        }
    }

    /** 一個節點在 axis 方向上至少要幾格寬（排在這個方向的格子數，取最多的那一條）。 */
    private fun minUnits(node: LayoutNode, axis: TrackAxis): Int = when (node) {
        LayoutNode.Cell -> 1
        is LayoutNode.Split -> {
            val units = node.children.map { minUnits(it, axis) }
            if (node.dir.axis == axis) units.sum() else units.max()
        }
    }

    private fun nodeAt(node: LayoutNode, path: List<Int>): LayoutNode? {
        var current = node
        for (index in path) {
            current = (current as? LayoutNode.Split)?.children?.getOrNull(index) ?: return null
        }
        return current
    }

    private fun replaceAt(node: LayoutNode, path: List<Int>, next: LayoutNode): LayoutNode {
        if (path.isEmpty()) return next
        if (node !is LayoutNode.Split) return node
        val index = path.first()
        val children = node.children.toMutableList()
        children[index] = replaceAt(children[index], path.drop(1), next)
        return node.copy(children = children)
    }

    /**
     * 拖曳分隔線：pos 是手指在整個格子區域中的位置（0–1），containerLength 是這個方向的格子區域長度（dp）。
     * 兩側的子節點都不能小於它們裡面的格子需要的最小長度（R149 的最小格子）。
     */
    fun moveDivider(tree: LayoutNode, divider: TreeDivider, pos: Double, containerLength: Double): LayoutNode {
        val group = nodeAt(tree, divider.path) as? LayoutNode.Split ?: return tree
        if (divider.span <= 0 || divider.index < 0 || divider.index + 1 >= group.children.size) return tree
        val axis = group.dir.axis
        val unit = LayoutMath.minFraction(axis, containerLength) / divider.span
        val edges = group.sizes.runningFold(0.0) { sum, size -> sum + size }
        val low = edges[divider.index] + minUnits(group.children[divider.index], axis) * unit
        val high = edges[divider.index + 2] - minUnits(group.children[divider.index + 1], axis) * unit
        // 轉向、改變畫面大小後空間不夠（兩側的最小長度加起來超過這一段）：
        // 停在兩側一樣不夠的位置，拖曳、雙擊才有反應，不會像壞掉一樣不動（Review）
        val local = if (low > high) (low + high) / 2 else ((pos - divider.start) / divider.span).coerceIn(low, high)
        val sizes = group.sizes.toMutableList()
        sizes[divider.index] = local - edges[divider.index]
        sizes[divider.index + 1] = edges[divider.index + 2] - local
        return replaceAt(tree, divider.path, group.copy(sizes = sizes))
    }

    /** 雙擊分隔線：這條邊界移回這一組平分的位置。 */
    fun resetDivider(tree: LayoutNode, divider: TreeDivider, containerLength: Double): LayoutNode {
        val group = nodeAt(tree, divider.path) as? LayoutNode.Split ?: return tree
        val pos = divider.start + (divider.index + 1).toDouble() / group.children.size * divider.span
        return moveDivider(tree, divider, pos, containerLength)
    }

    /** 第 index 格在樹裡的位置。 */
    private fun cellPath(node: LayoutNode, index: Int): List<Int>? {
        var count = 0
        fun walk(current: LayoutNode, path: List<Int>): List<Int>? = when (current) {
            LayoutNode.Cell -> if (count++ == index) path else null
            is LayoutNode.Split -> current.children.indices.firstNotNullOfOrNull { walk(current.children[it], path + it) }
        }
        return walk(node, emptyList())
    }

    enum class SplitBlock {
        /** 已經達到格數上限。 */
        MAX,

        /** 切開後的兩格會小於最小格子。 */
        SMALL,
    }

    /**
     * 能不能把第 index 格切開；可以時回傳 null。
     * width、height 是格子區域的大小（dp）；maxCells 是格數上限（大螢幕 9、小螢幕 4）。
     */
    fun splitBlocked(tree: LayoutNode, index: Int, dir: SplitDir, width: Double, height: Double, maxCells: Int = MAX_CELLS): SplitBlock? {
        if (cellCount(tree) >= maxCells) return SplitBlock.MAX
        val rect = rects(tree).getOrNull(index) ?: return SplitBlock.SMALL
        val axis = dir.axis
        val length = if (axis == TrackAxis.COLS) rect.w else rect.h
        val container = if (axis == TrackAxis.COLS) width else height
        return if (length / 2 < LayoutMath.minFraction(axis, container) - 1e-9) SplitBlock.SMALL else null
    }

    /**
     * 把第 index 格平分成兩格，新的格子在右邊（ROW）或下面（COL），編號是 index + 1。
     * 這一格原本就在同方向的一組裡時，在同一層多加一格（這一格和新格平分它原本的大小）。
     */
    fun splitCell(tree: LayoutNode, index: Int, dir: SplitDir): LayoutNode {
        val path = cellPath(tree, index) ?: return tree
        val parentPath = path.dropLast(1)
        val parent = if (path.isNotEmpty()) nodeAt(tree, parentPath) else null
        if (parent is LayoutNode.Split && parent.dir == dir) {
            val position = path.last()
            val half = parent.sizes[position] / 2
            val sizes = parent.sizes.toMutableList().apply {
                set(position, half)
                add(position + 1, half)
            }
            val children = parent.children.toMutableList().apply { add(position + 1, LayoutNode.Cell) }
            return replaceAt(tree, parentPath, parent.copy(sizes = sizes, children = children))
        }
        return replaceAt(tree, path, LayoutNode.Split(dir, listOf(0.5, 0.5), listOf(LayoutNode.Cell, LayoutNode.Cell)))
    }

    /**
     * 拿掉第 index 格：空間交給同一層的前一格（沒有時給後一格）；
     * 同一層只剩一個時，它往上併入上一層（和上一層同方向時把它的子節點攤平進去）。只剩 1 格時不變。
     */
    fun removeCell(tree: LayoutNode, index: Int): LayoutNode {
        val path = cellPath(tree, index) ?: return tree
        if (path.isEmpty()) return tree
        val parentPath = path.dropLast(1)
        val parent = nodeAt(tree, parentPath) as? LayoutNode.Split ?: return tree
        val position = path.last()
        val sizes = parent.sizes.toMutableList()
        val children = parent.children.toMutableList()
        val receiver = if (position > 0) position - 1 else position + 1
        sizes[receiver] += sizes[position]
        sizes.removeAt(position)
        children.removeAt(position)
        if (children.size > 1) return replaceAt(tree, parentPath, parent.copy(sizes = sizes, children = children))
        // 這一組只剩一個：用它取代這一組
        val only = children.single()
        if (parentPath.isEmpty()) return only
        val grandPath = parentPath.dropLast(1)
        val grand = nodeAt(tree, grandPath)
        if (grand is LayoutNode.Split && only is LayoutNode.Split && only.dir == grand.dir) {
            // 和上一層同方向：攤平
            val at = parentPath.last()
            val share = grand.sizes[at]
            val grandSizes = grand.sizes.toMutableList().apply {
                removeAt(at)
                addAll(at, only.sizes.map { it * share })
            }
            val grandChildren = grand.children.toMutableList().apply {
                removeAt(at)
                addAll(at, only.children)
            }
            return replaceAt(tree, grandPath, grand.copy(sizes = grandSizes, children = grandChildren))
        }
        return replaceAt(tree, parentPath, only)
    }

    /**
     * 切開第 index 格後，格子裡的影片跟著格子走：新的空白格在 index + 1，後面的往後移一格。
     * count 是切開前的格數：只從看不到的格位（count 以後）找一個空位拿掉，看得到的格子才會全部往後移；
     * 看不到的格位都有來源時，最後一個（暫時隱藏的）來源放進新的格子，不會弄丟。
     */
    fun <T> slotsAfterSplit(slots: List<T?>, index: Int, count: Int): List<T?> {
        if (index !in slots.indices) return slots
        val next = slots.toMutableList()
        val empty = (next.size - 1 downTo maxOf(count, index + 1)).firstOrNull { next[it] == null }
        if (empty != null) {
            next.removeAt(empty)
            next.add(index + 1, null)
        } else {
            val last = next.removeAt(next.size - 1)
            next.add((index + 1).coerceAtMost(next.size), last)
        }
        return next
    }

    /**
     * 拿掉第 index 格後：後面的格子往前移一格，這一格的影片放到第一個看不到的格位（count 是拿掉之後的格數），
     * 變成暫時隱藏的來源。
     */
    fun <T> slotsAfterRemove(slots: List<T?>, index: Int, count: Int): List<T?> {
        if (index !in slots.indices) return slots
        val next = slots.toMutableList()
        val removed = next.removeAt(index)
        next.add(count.coerceIn(0, next.size), removed)
        return next
    }

    /**
     * 固定版型轉成切割樹（複製成自訂版型時用），保留目前的比例。
     * stacked：`2` 版型在小螢幕直向時上下排列，複製成上下排列（畫面上看到的樣子）。
     */
    fun presetToTree(layout: LayoutId, ratios: Ratios, stacked: Boolean = false): LayoutNode {
        val valid = if (ratios.isValid(layout)) ratios else Ratios.defaults(layout)
        fun cells(count: Int) = List(count) { LayoutNode.Cell }
        return when (layout) {
            LayoutId.ONE -> LayoutNode.Cell
            LayoutId.TWO -> LayoutNode.Split(if (stacked) SplitDir.COL else SplitDir.ROW, valid.cols, cells(2))
            LayoutId.ONE_PLUS_THREE -> LayoutNode.Split(
                SplitDir.ROW,
                valid.cols,
                listOf(LayoutNode.Cell, LayoutNode.Split(SplitDir.COL, valid.rows, cells(3))),
            )
            LayoutId.GRID2, LayoutId.GRID3 -> LayoutNode.Split(
                SplitDir.COL,
                valid.rows,
                valid.rows.map { LayoutNode.Split(SplitDir.ROW, valid.cols, cells(valid.cols.size)) },
            )
        }
    }

    /** 讀設定檔的切割樹；不合法時回傳 null。 */
    fun normalizeTree(raw: JsonElement?, depth: Int = 0): LayoutNode? {
        val root = JsonValues.obj(raw) ?: return null
        if (depth > MAX_CELLS) return null
        val kind = JsonValues.string(root["kind"])
        if (kind == "cell") return LayoutNode.Cell
        if (kind != "split") return null
        val dir = SplitDir.fromRaw(JsonValues.string(root["dir"])) ?: return null
        val sizesRaw = JsonValues.array(root["sizes"]) ?: return null
        val childrenRaw = JsonValues.array(root["children"]) ?: return null
        // 一組最多 9 個子節點：太多時直接略過，不逐一讀完
        if (childrenRaw.size !in 2..MAX_CELLS || sizesRaw.size != childrenRaw.size) return null
        val sizes = sizesRaw.map { value -> JsonValues.number(value)?.takeIf { it > 0 } ?: return null }
        if (abs(sizes.sum() - 1) > 1e-6) return null
        val children = childrenRaw.map { normalizeTree(it, depth + 1) ?: return null }
        val node = LayoutNode.Split(dir, sizes, children)
        return if (cellCount(node) <= MAX_CELLS) node else null
    }

    fun encodeTree(node: LayoutNode): JsonObject = when (node) {
        LayoutNode.Cell -> JsonObject(mapOf("kind" to JsonPrimitive("cell")))
        is LayoutNode.Split -> JsonObject(
            mapOf(
                "kind" to JsonPrimitive("split"),
                "dir" to JsonPrimitive(node.dir.raw),
                "sizes" to JsonArray(node.sizes.map(::JsonPrimitive)),
                "children" to JsonArray(node.children.map(::encodeTree)),
            ),
        )
    }

    /** 讀設定檔的自訂版型：不合法的略過，id 重複的只留第一個，最多 5 個。 */
    fun normalizeCustomLayouts(raw: JsonElement?): List<CustomLayout> {
        val list = JsonValues.array(raw) ?: return emptyList()
        val out = mutableListOf<CustomLayout>()
        for (item in list) {
            val entry = JsonValues.obj(item) ?: continue
            val id = JsonValues.string(entry["id"])?.takeIf { ID_PATTERN.matches(it) } ?: continue
            if (out.any { it.id == id }) continue
            val tree = normalizeTree(entry["tree"]) ?: continue
            out += CustomLayout(id, tree)
            if (out.size >= MAX_CUSTOM_LAYOUTS) break
        }
        return out
    }

    fun encodeCustomLayouts(layouts: List<CustomLayout>): JsonArray = JsonArray(
        layouts.map { JsonObject(mapOf("id" to JsonPrimitive(it.id), "tree" to encodeTree(it.tree))) },
    )

    /** 新的自訂版型的 id：c1、c2…，用沒用過的最小號碼。 */
    fun nextCustomId(layouts: List<CustomLayout>): String =
        generateSequence(1) { it + 1 }.map { "c$it" }.first { id -> layouts.none { it.id == id } }

    fun label(id: String): String = "自訂 ${id.removePrefix("c")}"
}
