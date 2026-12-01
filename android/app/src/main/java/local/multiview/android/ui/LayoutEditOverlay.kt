package local.multiview.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import local.multiview.android.AppModel
import local.multiview.core.SplitDir

/**
 * 編輯自訂版型時蓋在每一格上面（R175）：格子編號與「左右切」「上下切」「刪除這格」。
 * 影片照常播放，格子原本的操作都被這一層擋住。不能用的按鈕畫成半透明，按下去提示原因（手機沒有滑鼠移上去的提示）。
 * 編輯中工具列一直顯示：貼著上緣的格子，按鈕要放在工具列下面（Review M2）。
 * 放得下時編號在上、按鈕在下；格子比較矮時編號放在按鈕左邊，排成一列（36dp 高）。
 */
@Composable
fun LayoutEditOverlay(model: AppModel, index: Int, insets: PaddingValues, touchesTop: Boolean) {
    val canRemove = (model.editingCustom?.cellCount ?: 1) > 1
    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.45f))
            .border(1.dp, Accent.copy(alpha = 0.7f))
            // 擋住底下格子的點擊、長按、滑動（有 pointerInput 才會接到手指；不處理任何事件）
            .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent() } }
            .padding(insets)
            .padding(top = if (touchesTop && model.toolbarVisible) ToolbarHeight else 0.dp),
        contentAlignment = Alignment.Center,
    ) {
        val number: @Composable () -> Unit = {
            Text("${index + 1}", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        }
        val buttons: @Composable () -> Unit = {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                EditButton(AppIcons.SplitColumns, "左右切", model.splitBlock(index, SplitDir.ROW) == null) {
                    model.splitCell(index, SplitDir.ROW)
                }
                EditButton(AppIcons.SplitRows, "上下切", model.splitBlock(index, SplitDir.COL) == null) {
                    model.splitCell(index, SplitDir.COL)
                }
                EditButton(AppIcons.Delete, "刪除這格", canRemove) { model.removeCell(index) }
            }
        }
        if (maxHeight >= STACKED_MIN_HEIGHT) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                number()
                buttons()
            }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                number()
                buttons()
            }
        }
    }
}

/** 編號放在按鈕上面需要的高度（編號約 27dp、間隔 4dp、按鈕 36dp，再留一點邊）。 */
private val STACKED_MIN_HEIGHT = 76.dp

@Composable
private fun EditButton(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(36.dp)
            .alpha(if (enabled) 1f else 0.35f)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.6f))
            // 停用時也可以按：由 AppModel 提示為什麼不行
            .clickable(role = Role.Button, onClickLabel = label, onClick = onClick)
            .padding(7.dp),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = label, tint = Color.White, modifier = Modifier.size(22.dp))
    }
}
