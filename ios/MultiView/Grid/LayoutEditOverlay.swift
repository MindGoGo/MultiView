import MultiViewCore
import SwiftUI

/// 編輯自訂版型時蓋在每一格上面（R175）：格子編號與「左右切」「上下切」「刪除這格」。
/// 影片照常播放，格子原本的操作都被這一層擋住。不能用的按鈕畫成半透明，按下去提示原因。
/// 編輯中工具列一直顯示：貼著上緣的格子，按鈕放在工具列下面。
/// 放得下時編號在上、按鈕在下；格子比較矮時編號放在按鈕左邊，排成一列（36pt 高）。
struct LayoutEditOverlay: View {
    @Environment(AppModel.self) private var model
    let index: Int
    let insets: EdgeInsets
    let touchesTop: Bool

    var body: some View {
        let canRemove = (model.editingCustom?.cellCount ?? 1) > 1
        ZStack {
            // 擋住底下格子的點擊、長按、滑動
            Color.black.opacity(0.45)
                .contentShape(Rectangle())
                .onTapGesture {}
            ViewThatFits(in: .vertical) {
                VStack(spacing: 4) {
                    number
                    buttons(canRemove: canRemove)
                }
                HStack(spacing: 8) {
                    number
                    buttons(canRemove: canRemove)
                }
            }
            .padding(.top, insets.top + (touchesTop && model.toolbarVisible ? CellView.toolbarHeight : 0))
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
            .padding(.bottom, insets.bottom)
        }
        .overlay {
            Rectangle()
                .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var number: some View {
        Text("\(index + 1)")
            .font(.title3.bold())
            .foregroundStyle(.white)
    }

    private func buttons(canRemove: Bool) -> some View {
        HStack(spacing: 4) {
            LayoutEditButton(icon: "rectangle.split.2x1", label: "左右切", enabled: model.splitBlock(index, .row) == nil) {
                model.splitCell(index, .row)
            }
            LayoutEditButton(icon: "rectangle.split.1x2", label: "上下切", enabled: model.splitBlock(index, .col) == nil) {
                model.splitCell(index, .col)
            }
            LayoutEditButton(icon: "trash", label: "刪除這格", enabled: canRemove) {
                model.removeCell(index)
            }
        }
    }
}

/// 編輯按鈕：停用時也可以按，由 AppModel 提示為什麼不行（觸控沒有滑鼠移上去的提示）。
private struct LayoutEditButton: View {
    let icon: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.black.opacity(0.6), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}
