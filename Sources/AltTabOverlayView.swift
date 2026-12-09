import SwiftUI
import AppKit

// MARK: - Crisp Multi-Row AltTab Overlay View (Zero-Clip, Row-Locked Scroll)

public struct AltTabOverlayView: View {
    @ObservedObject var windowManager: WindowManager
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @ObservedObject private var languageManager = LanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleRowStart: Int = 0

    public init(windowManager: WindowManager) {
        self.windowManager = windowManager
    }

    private var selectedItem: WindowItem? {
        guard !windowManager.windows.isEmpty,
              windowManager.selectedIndex >= 0,
              windowManager.selectedIndex < windowManager.windows.count else {
            return nil
        }
        return windowManager.windows[windowManager.selectedIndex]
    }

    private var layout: AltTabLayout {
        windowManager.currentLayout
    }

    public var body: some View {
        ZStack {
            // Layered Frosted HUD Glass (crisp contrast on both Dark & Light wallpapers)
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                .overlay(Color(nsColor: .windowBackgroundColor).opacity(0.68))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                )

            VStack(spacing: 0) {
                headerBar
                    .frame(height: AltTabLayout.headerHeight)

                Spacer(minLength: 0)
                    .frame(height: AltTabLayout.sectionGap)

                cardsGrid
                    .frame(height: layout.gridViewportHeight)

                Spacer(minLength: 0)
                    .frame(height: AltTabLayout.sectionGap)

                footerHintsBar
                    .frame(height: layout.footerHeight)
            }
            .padding(.vertical, AltTabLayout.outerVerticalPadding)
        }
        .frame(width: layout.panelWidth, height: layout.panelHeight)
        .id(languageManager.currentLanguage)
    }

    // MARK: - Header Bar (Fixed Single-Line Height — Never Pushes Grid)

    private var headerBar: some View {
        HStack(spacing: 8) {
            if let item = selectedItem {
                Image(nsImage: item.icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)

                Text(item.appName)
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)

                let cleanTitle = item.title.replacingOccurrences(of: "\n", with: " ")
                if cleanTitle != item.appName && !cleanTitle.isEmpty {
                    Text("—")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary.opacity(0.6))
                        .fixedSize()
                    Text(cleanTitle)
                        .font(.system(size: FS.label, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(0)
                }

                if item.isMinimized {
                    statusPill(tr("Thu nhỏ", "Minimized"), color: Tone.warn)
                } else if item.isHidden {
                    statusPill(tr("Đang ẩn", "Hidden"), color: Color.secondary)
                }
            } else {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("CTDO AltTab")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(.primary)
            }

            Spacer(minLength: 6)

            if windowManager.showOnlyCurrentScreenWindows {
                HStack(spacing: 3.5) {
                    Image(systemName: "display")
                        .font(.system(size: FS.caption))
                        .accessibilityHidden(true)
                    Text(tr("Màn hình này", "This Display"))
                        .font(.system(size: FS.caption, weight: .semibold))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.secondary.opacity(0.14)))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            }

            if layout.needsScrolling {
                let firstRow = visibleRowStart + 1
                let lastRow = min(layout.totalRows, visibleRowStart + layout.visibleRows)
                let hasAbove = visibleRowStart > 0
                let hasBelow = (visibleRowStart + layout.visibleRows) < layout.totalRows
                HStack(spacing: 4) {
                    if hasAbove {
                        Image(systemName: "chevron.up")
                            .font(.system(size: FS.caption, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                    Text(tr("Hàng \(firstRow)–\(lastRow)/\(layout.totalRows)", "Rows \(firstRow)–\(lastRow)/\(layout.totalRows)"))
                        .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    if hasBelow {
                        Image(systemName: "chevron.down")
                            .font(.system(size: FS.caption, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            }

            if !windowManager.windows.isEmpty {
                Text("\(windowManager.selectedIndex + 1) / \(windowManager.windows.count)")
                    .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .foregroundStyle(Color.accentColor)
                    .layoutPriority(2)
            }
        }
        .padding(.horizontal, AltTabLayout.horizontalPadding)
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: FS.caption, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
            .fixedSize()
    }

    // MARK: - Cards Grid (Zero-Scroll Direct Grid when All Rows Fit; Row-Locked Scroll when 25+ Windows)

    @ViewBuilder
    private var cardsGrid: some View {
        let colCount = max(1, layout.columns)
        let allItems = Array(windowManager.windows.enumerated())
        let rows = stride(from: 0, to: allItems.count, by: colCount).map {
            Array(allItems[$0..<min($0 + colCount, allItems.count)])
        }

        if !layout.needsScrolling {
            // All rows fit 100% inside gridViewportHeight — NO ScrollView means ZERO jumping & ZERO top-row hiding!
            VStack(spacing: layout.rowSpacing) {
                ForEach(0..<rows.count, id: \.self) { rowIndex in
                    gridRowView(rows[rowIndex], colCount: colCount)
                }
            }
            .padding(.horizontal, AltTabLayout.horizontalPadding)
            .padding(.vertical, AltTabLayout.gridVerticalInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            // Genuine overflow (e.g. 25+ windows): row-locked ScrollView that ONLY scrolls when selection leaves viewport
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: layout.rowSpacing) {
                        ForEach(0..<rows.count, id: \.self) { rowIndex in
                            gridRowView(rows[rowIndex], colCount: colCount)
                                .id("row_\(rowIndex)")
                        }
                    }
                    .padding(.horizontal, AltTabLayout.horizontalPadding)
                    .padding(.vertical, AltTabLayout.gridVerticalInset)
                }
                .onAppear {
                    syncVisibleRow(proxy: proxy, animated: false)
                }
                .onChange(of: windowManager.selectedIndex) {
                    syncVisibleRow(proxy: proxy, animated: !reduceMotion)
                }
                .onChange(of: windowManager.windows.count) {
                    syncVisibleRow(proxy: proxy, animated: false)
                }
            }
        }
    }

    private func gridRowView(_ rowItems: [(offset: Int, element: WindowItem)], colCount: Int) -> some View {
        HStack(spacing: layout.colSpacing) {
            ForEach(rowItems, id: \.element.id) { index, item in
                AltTabWindowTile(
                    item: item,
                    index: index,
                    cardWidth: layout.cardWidth,
                    cardHeight: layout.cardHeight,
                    isSelected: windowManager.selectedIndex == index,
                    showNumberBadge: windowManager.showWindowNumbers && index < 9,
                    onSelect: {
                        windowManager.selectedIndex = index
                        windowManager.commitSelection()
                    },
                    onClose: {
                        windowManager.selectedIndex = index
                        windowManager.closeSelectedWindow()
                    }
                )
            }

            if rowItems.count < colCount {
                ForEach(0..<(colCount - rowItems.count), id: \.self) { _ in
                    Color.clear
                        .frame(width: layout.cardWidth, height: layout.cardHeight)
                }
            }
        }
    }

    private func syncVisibleRow(proxy: ScrollViewProxy, animated: Bool) {
        let cols = max(1, layout.columns)
        let selectedRow = max(0, windowManager.selectedIndex) / cols
        let nextStart = AltTabLayout.nextVisibleRowStart(
            selectedRow: selectedRow,
            currentStart: visibleRowStart,
            visibleRows: layout.visibleRows,
            totalRows: layout.totalRows
        )
        guard nextStart != visibleRowStart else { return }
        visibleRowStart = nextStart
        if animated {
            withAnimation(.easeOut(duration: 0.14)) {
                proxy.scrollTo("row_\(nextStart)", anchor: .top)
            }
        } else {
            proxy.scrollTo("row_\(nextStart)", anchor: .top)
        }
    }

    // MARK: - Footer Hints Bar (Exact Reserved Height — Never Collides with Grid)

    private var footerHintsBar: some View {
        let switchKey = shortcuts.primaryTitle(.switchWindows)
        return FlowLayout(spacing: 10, lineSpacing: 4) {
            AltTabKeyHint(key: switchKey, label: tr("Chuyển", "Switch"))
            AltTabKeyHint(key: "↑↓←→", label: tr("Lưới", "Grid"))
            if windowManager.showWindowNumbers {
                AltTabKeyHint(key: "1–9", label: tr("Nhanh", "Jump"))
            }
            AltTabKeyHint(key: "W", label: tr("Đóng", "Close"))
            AltTabKeyHint(key: "M", label: tr("Thu nhỏ", "Min"))
            AltTabKeyHint(key: "H", label: tr("Ẩn", "Hide"))
            AltTabKeyHint(key: "Q", label: tr("Thoát", "Quit"))
            AltTabKeyHint(key: "Esc", label: tr("Hủy", "Cancel"))
        }
        .padding(.horizontal, AltTabLayout.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

// MARK: - Individual Window Tile (Max Preview Area + Hover Close + Number Badge)

struct AltTabWindowTile: View {
    let item: WindowItem
    let index: Int
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let isSelected: Bool
    let showNumberBadge: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered: Bool = false
    @State private var isCloseHovered: Bool = false

    private var hasDistinctTitle: Bool {
        let clean = item.title.replacingOccurrences(of: "\n", with: " ")
        return clean != item.appName && !clean.isEmpty
    }

    private var displayTitle: String {
        let clean = item.title.replacingOccurrences(of: "\n", with: " ")
        return clean.isEmpty ? item.appName : clean
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onSelect) {
                VStack(spacing: 0) {
                    tileHeaderRow
                    tilePreviewArea
                    tileFooterTitle
                }
                .frame(width: cardWidth, height: cardHeight)
                .background(
                    RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                        .fill(tileBackgroundColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                        .stroke(tileBorderColor, lineWidth: isSelected ? 2.25 : 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: Rad.lg, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.appName): \(displayTitle)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            // Sibling Close Window button (visible on hover or selection; >= 28x28 hit area)
            if isHovered || isSelected {
                Button(action: onClose) {
                    ZStack {
                        Circle()
                            .fill(isCloseHovered ? Tone.bad : Color.primary.opacity(0.12))
                            .padding(5)
                        Image(systemName: "xmark")
                            .font(.system(size: FS.caption, weight: .bold))
                            .foregroundStyle(isCloseHovered ? Color.white : Color.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isCloseHovered = $0 }
                .help(tr("Đóng cửa sổ (W)", "Close window (W)"))
                .accessibilityLabel(tr("Đóng \(displayTitle)", "Close \(displayTitle)"))
            }
        }
        .frame(width: cardWidth, height: cardHeight)
        .onHover { isHovered = $0 }
    }

    private var tileBackgroundColor: Color {
        if isSelected {
            return Color.accentColor.opacity(0.17)
        } else if isHovered {
            return Color(nsColor: .controlBackgroundColor).opacity(0.86)
        } else {
            return Color(nsColor: .controlBackgroundColor).opacity(0.66)
        }
    }

    private var tileBorderColor: Color {
        if isSelected {
            return Color.accentColor
        } else if isHovered {
            return Color.primary.opacity(0.24)
        } else {
            return Color.primary.opacity(0.11)
        }
    }

    private var tileHeaderRow: some View {
        HStack(spacing: 5) {
            Image(nsImage: item.icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 15, height: 15)
                .accessibilityHidden(true)

            Text(item.appName)
                .font(.system(size: FS.caption, weight: .semibold))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            if item.isMinimized {
                Circle()
                    .fill(Tone.warn)
                    .frame(width: 6, height: 6)
            } else if item.isHidden {
                Circle()
                    .fill(Color.secondary.opacity(0.6))
                    .frame(width: 6, height: 6)
            }

            Spacer(minLength: 4)

            if showNumberBadge && !(isHovered || isSelected) {
                Text("\(index + 1)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 17, height: 17)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.08)))
            } else if isHovered || isSelected {
                // Reserve space for sibling close button so app name never collides with ×
                Color.clear.frame(width: 22, height: 1)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
    }

    private var tilePreviewArea: some View {
        ZStack {
            if let thumb = item.thumbnail {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: max(60, cardWidth - 16), maxHeight: max(40, cardHeight - 58))
                    .clipShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                            .stroke(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )
                    .accessibilityHidden(true)
            } else {
                let iconSize = max(36.0, min(58.0, cardHeight * 0.34))
                VStack(spacing: 4) {
                    Image(nsImage: item.icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconSize, height: iconSize)
                        .opacity(item.isMinimized || item.isHidden ? 0.65 : 0.95)
                        .accessibilityHidden(true)

                    if item.isMinimized {
                        Text(tr("Thu nhỏ", "Minimized"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Tone.warn)
                    } else if item.isHidden {
                        Text(tr("Đang ẩn", "Hidden"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Show number pill cleanly at bottom-left corner when selected/hovered (while × is top-right)
            if showNumberBadge && (isHovered || isSelected) {
                VStack {
                    Spacer()
                    HStack {
                        Text("\(index + 1)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .frame(width: 18, height: 18)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Color(nsColor: .windowBackgroundColor).opacity(0.88))
                            )
                            .padding(4)
                        Spacer()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 6)
    }

    private var tileFooterTitle: some View {
        Text(displayTitle)
            .font(.system(size: max(FS.caption, min(FS.label, cardWidth * 0.048)), weight: isSelected ? .semibold : .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 8)
            .frame(height: 24)
    }
}

// MARK: - Compact Keycap Hint Component

struct AltTabKeyHint: View {
    let key: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.10)))
                .foregroundStyle(.primary.opacity(0.85))
            Text(label)
                .font(.system(size: FS.caption, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - Visual Effect NSViewRepresentable

struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
