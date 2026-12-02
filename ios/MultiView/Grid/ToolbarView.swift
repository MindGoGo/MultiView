import AVKit
import MultiViewCore
import SwiftUI

/// 畫面上方的工具列（R127）：版型、自訂版型與編輯版型（R175）、全部播放／暫停、全部靜音、總亮度。
struct ToolbarView: View {
    @Environment(AppModel.self) private var model
    @State private var showsBrightness = false

    private var version: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var body: some View {
        // 畫面太窄放不下時（iPhone 直向）可以左右捲動
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) {
                row
            }
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottomTrailing) {
            Text(AppInfo.versionLabel(version: version))
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .padding(.trailing, 8)
                .allowsHitTesting(false)
        }
        .onChange(of: showsBrightness || model.listPanelOpen || holdsForCompanion || model.settingsOpen) { _, open in
            // 滑桿、清單、設定開著時，工具列不自動隱藏（R41 AC4、R21）。
            // 小視窗上下排（沒有蓋住影片）、或在小視窗裡看影片時照常自動隱藏（R162）
            model.holdControls(open)
        }
        .onDisappear {
            model.holdControls(false)
        }
    }

    /// 小視窗開著、蓋住影片，而且不是在小視窗裡看影片：工具列不自動隱藏。
    private var holdsForCompanion: Bool {
        model.companionOpen && !model.companionBrowsing && !model.companionStacked
    }

    private var row: some View {
        HStack(spacing: 4) {
            // 版型：小螢幕只有 1、2（R124）
            ForEach(model.availableLayouts, id: \.self) { layout in
                layoutButton(selected: model.displayedLayout == .preset(layout), label: "版型 \(layout.label)") {
                    model.setLayout(layout)
                } icon: {
                    LayoutIcon(layout: layout, stacked: model.gridStacked)
                }
            }
            // 自訂版型（R175）：小螢幕不列出超過 4 格的
            ForEach(model.availableCustomLayouts, id: \.id) { custom in
                layoutButton(selected: model.displayedLayout.choice == .custom(custom.id), label: custom.label) {
                    model.setLayout(.custom(custom.id))
                } icon: {
                    CustomLayoutIcon(tree: custom.tree, tall: model.gridStacked)
                }
            }
            // 編輯版型；編輯中換成「完成」與「刪除這個版型」
            if model.editingLayout {
                BarButton(icon: "checkmark", label: "完成", highlighted: true) {
                    model.finishEditLayout()
                }
                BarButton(icon: "trash", label: "刪除這個版型") {
                    model.requestDeleteLayout()
                }
            } else {
                BarButton(icon: "pencil", label: "編輯版型") {
                    model.startEditLayout()
                }
            }

            Spacer(minLength: 8)

            let pauseAll = model.toggleAllAction == .pause
            BarButton(icon: pauseAll ? "pause.fill" : "play.fill", label: pauseAll ? "全部暫停" : "全部播放") {
                model.toggleAll()
            }
            BarButton(icon: "speaker.slash.fill", label: "全部靜音") {
                model.muteAll()
            }
            BarButton(
                icon: "sun.max.fill", label: "總亮度",
                highlighted: model.masterBrightness != Brightness.default
            ) {
                showsBrightness = true
            }
            .popover(isPresented: $showsBrightness) {
                SliderPopup(
                    title: "總亮度",
                    value: Double(model.masterBrightness),
                    range: Double(Brightness.min)...Double(Brightness.max),
                    step: Double(Brightness.step),
                    resetValue: Double(Brightness.default)
                ) { value in
                    model.setMasterBrightness(value)
                }
            }

            // 旋轉：關了自動旋轉也能切換橫向、直向（R123）
            BarButton(icon: "rotate.right", label: "旋轉畫面", highlighted: model.orientationLocked) {
                model.rotate()
            }
            .contextMenu {
                if model.orientationLocked {
                    Button("跟著裝置旋轉", systemImage: "lock.open.rotation") {
                        model.unlockOrientation()
                    }
                }
            }

            BarButton(icon: "play.rectangle.on.rectangle.fill", label: "YouTube 小視窗", highlighted: model.companionOpen) {
                model.toggleCompanion()
            }
            // AirPlay：把聲音送到 AirPlay 喇叭或 Apple TV（R132）。放在 YouTube 小視窗後面（R163）
            AirPlayButton()
                .frame(width: 44, height: 44)
                .accessibilityLabel("AirPlay")
            BarButton(icon: "list.bullet", label: "清單", highlighted: model.listPanelOpen) {
                model.listPanelOpen.toggle()
                model.keepControlsVisible()
            }
            BarButton(icon: "gearshape.fill", label: "設定") {
                model.settingsOpen = true
            }

            // 編輯版型中工具列一直顯示，不放「隱藏工具列」（R175）
            if !model.editingLayout {
                Button {
                    model.hideControls()
                } label: {
                    Image(systemName: "chevron.up")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("隱藏工具列")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }
}

extension ToolbarView {
    /// 工具列的一個版型按鈕：選取時有底色。
    private func layoutButton(
        selected: Bool, label: String, action: @escaping () -> Void, @ViewBuilder icon: () -> some View
    ) -> some View {
        Button {
            action()
            model.keepControlsVisible()
        } label: {
            icon()
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .frame(minWidth: 44, minHeight: 36)
                .background(selected ? Color.accentColor.opacity(0.35) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 系統的 AirPlay 選擇按鈕。
private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .tintColor
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
