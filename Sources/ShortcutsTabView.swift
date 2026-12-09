// SPDX-License-Identifier: GPL-3.0-only
// HyperMac — Copyright (C) 2026 Nguyễn Khắc Đại

import SwiftUI

// MARK: - TAB 2: Shortcuts & Utility Controls (Each Card Observes Only Its Own Manager)

struct ShortcutsTabView: View {
    @ObservedObject var displayManager: DisplayManager

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 9) {
                ShortcutSettingsCard()

                if !displayManager.hasAccessibility {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Tone.warn)
                            .font(.system(size: FS.subhead))
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Cần cấp quyền Trợ năng (Accessibility)", "Accessibility Permission Required"))
                                .font(.system(size: FS.label, weight: .semibold))
                            Text(tr("Bật CTDO trong Cài đặt hệ thống để phím tắt hoạt động.", "Enable CTDO in System Settings to enable shortcuts."))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 4)

                        Button(tr("Cấp quyền", "Grant")) {
                            displayManager.requestAccessibility()
                        }
                        .controlSize(.small)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.warn.opacity(0.12)))
                }

                LaunchAtLoginCardView()
                CaffeinateCardView()
                MenuBarHiderCardView()
                FinderCutPasteCardView()
                AltTabSettingsCardView()
                WindowSnapSettingsCardView()
                ClipboardSettingsCardView()
                ScreenshotSettingsCardView()
                MouseChordCardView(displayManager: displayManager)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Shared Helpers for Shortcuts Cards

private func cardExpandButton(isExpanded: Bool, helpExpanded: String, helpCollapsed: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
            .font(.system(size: FS.caption, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .background(Circle().fill(Color.primary.opacity(isExpanded ? 0.08 : 0.05)))
            .contentShape(Circle())
            .accessibilityHidden(true)
    }
    .buttonStyle(.plain)
    .help(isExpanded ? helpExpanded : helpCollapsed)
    .accessibilityLabel(isExpanded ? helpExpanded : helpCollapsed)
}

private func shortcutPillRow(key: String, desc: String) -> some View {
    HStack(spacing: 6) {
        Text(desc)
            .font(.system(size: FS.caption))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        Spacer(minLength: 4)
        Text(key)
            .font(.system(size: FS.caption, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
    .frame(maxWidth: .infinity)
}

private func chipButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(minHeight: 28)
            .background(Capsule().fill(selected ? Color.accentColor : Color.primary.opacity(0.06)))
            .foregroundStyle(selected ? Color.white : Color.primary)
            .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
}

// MARK: - 1. Launch at Login Card

private struct LaunchAtLoginCardView: View {
    @ObservedObject private var launchAtLoginManager = LaunchAtLoginManager.shared

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "power.circle.fill")
                .font(.system(size: FS.title))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(tr("Khởi động cùng macOS", "Launch at Login"))
                    .font(.system(size: FS.label, weight: .semibold))
                Text(tr("Tự chạy CTDO ngay khi đăng nhập vào máy Mac", "Automatically start CTDO when you log in"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Toggle(tr("Khởi động cùng macOS", "Launch at Login"), isOn: Binding(
                get: { launchAtLoginManager.isEnabled },
                set: { launchAtLoginManager.setEnabled($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 2. Caffeinate (Anti-Sleep) Card View

struct CaffeinateCardView: View {
    @AppStorage("caffeinate_details_expanded") private var showDetails = false
    @ObservedObject var caffeinateManager: CaffeinateManager = CaffeinateManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 28, height: 28)

                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: FS.title, weight: .semibold))
                        .foregroundStyle(caffeinateManager.isActive ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(tr("Chống sleep màn", "Keep Screen Awake"))
                            .font(.system(size: FS.body, weight: .semibold))
                            .lineLimit(1)

                        if caffeinateManager.isActive {
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(Color.accentColor)
                                    .frame(width: 5, height: 5)
                                Text(caffeinateManager.remainingFormatted)
                                    .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                            .foregroundStyle(Color.accentColor)
                        }
                    }

                    Text(tr("Giữ màn hình sáng liên tục như lệnh 'caffeinate -d'", "Prevents display sleep, like 'caffeinate -d'"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                cardExpandButton(
                    isExpanded: showDetails,
                    helpExpanded: tr("Ẩn thời lượng", "Hide durations"),
                    helpCollapsed: tr("Chọn thời lượng", "Choose duration")
                ) {
                    if reduceMotion { showDetails.toggle() }
                    else { withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) { showDetails.toggle() } }
                }

                Toggle(tr("Chống sleep màn hình", "Keep screen awake"), isOn: Binding(
                    get: { caffeinateManager.isActive },
                    set: { _ in caffeinateManager.toggle() }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if showDetails {
                HStack(spacing: 6) {
                    ForEach(CaffeinateDuration.allCases) { duration in
                        let selected = caffeinateManager.selectedDuration == duration
                        Button {
                            caffeinateManager.setDuration(duration)
                        } label: {
                            Text(duration.title)
                                .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                                .frame(maxWidth: .infinity, minHeight: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 3. Menu Bar Drawer Card View

struct MenuBarHiderCardView: View {
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @ObservedObject var manager = MenuBarHiderManager.shared
    @AppStorage("menubar_drawer_details_expanded") private var showDetails = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "menubar.rectangle")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Ngăn kéo Menu Bar", "Menu Bar Drawer"))
                        .font(.system(size: FS.label, weight: .semibold))
                    Text(tr("Truy cập các biểu tượng Menu Bar trong một bảng riêng", "Access menu bar icons in a clean floating drawer"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)

                cardExpandButton(
                    isExpanded: showDetails,
                    helpExpanded: tr("Ẩn chi tiết", "Hide details"),
                    helpCollapsed: tr("Hiện chi tiết", "Show details")
                ) {
                    if reduceMotion { showDetails.toggle() }
                    else { withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) { showDetails.toggle() } }
                }

                Toggle(tr("Bật ngăn kéo Menu Bar", "Enable Menu Bar drawer"), isOn: $manager.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            if showDetails {
                Divider().opacity(0.35)
                HStack {
                    Button { manager.toggle() } label: {
                        Label(manager.isExpanded ? tr("Đóng ngăn kéo", "Close drawer") : tr("Mở ngăn kéo", "Open drawer"), systemImage: "tray")
                    }
                    .controlSize(.small)
                    .disabled(!manager.isEnabled)
                    Spacer()
                    Text(shortcuts.primaryTitle(.menuBar))
                        .font(.system(size: FS.caption, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.07)))
                        .foregroundStyle(.secondary)
                }
                Text(tr("Dùng phím tắt đã gán để mở danh sách ứng dụng trên Menu Bar. Bấm vào một ứng dụng để mở menu thật của nó.",
                        "Use your assigned shortcut to open the Menu Bar apps panel. Click an app to open its real menu."))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 4. Finder Cut & Paste Card

private struct FinderCutPasteCardView: View {
    @ObservedObject private var finderCutPasteManager = FinderCutPasteManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "scissors")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Cắt & Dán tệp Finder (⌘X ➔ ⌘V)", "Finder Cut & Paste (⌘X ➔ ⌘V)"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    Text(tr("Cắt và di chuyển tệp kiểu Windows (⌘X cắt, ⌘V di chuyển)", "Move files Windows-style (⌘X cut, ⌘V move)"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                if finderCutPasteManager.isEnabled {
                    cardExpandButton(
                        isExpanded: finderCutPasteManager.isDetailsExpanded,
                        helpExpanded: tr("Thu gọn chi tiết", "Collapse details"),
                        helpCollapsed: tr("Xem chi tiết phím tắt", "View shortcut details")
                    ) {
                        if reduceMotion { finderCutPasteManager.isDetailsExpanded.toggle() }
                        else { withAnimation(.easeInOut(duration: 0.18)) { finderCutPasteManager.isDetailsExpanded.toggle() } }
                    }
                }

                Toggle(tr("Cắt dán Finder", "Finder Cut & Paste"), isOn: $finderCutPasteManager.isEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }

            if finderCutPasteManager.isEnabled && finderCutPasteManager.isDetailsExpanded {
                Divider().opacity(0.35)

                VStack(spacing: 6) {
                    ShortcutGrid {
                        shortcutPillRow(key: "⌘ + X", desc: tr("Cắt tệp / thư mục", "Cut file / folder"))
                        shortcutPillRow(key: "⌘ + V", desc: tr("Di chuyển đến đây", "Move here"))
                        shortcutPillRow(key: "⎋", desc: tr("Huỷ cắt", "Cancel cut"))
                        shortcutPillRow(key: "⌘ + C", desc: tr("Chuyển sang Copy", "Switch to Copy"))
                    }

                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Tự nhận diện khi đổi tên hoặc tìm kiếm: vẫn cắt văn bản bình thường.", "Smart context: text editing remains unaffected while renaming or searching."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 5. AltTab Settings Card

private struct AltTabSettingsCardView: View {
    @ObservedObject private var windowManager = WindowManager.shared
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Chuyển cửa sổ (AltTab)", "Window Switcher (AltTab)"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    Text(tr("Xem trước từng cửa sổ độc lập theo thứ tự MRU", "Live window preview & MRU ordering"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                if windowManager.isAltTabEnabled {
                    cardExpandButton(
                        isExpanded: windowManager.isDetailsExpanded,
                        helpExpanded: tr("Thu gọn chi tiết", "Collapse details"),
                        helpCollapsed: tr("Xem chi tiết phím tắt", "View shortcut details")
                    ) {
                        if reduceMotion { windowManager.isDetailsExpanded.toggle() }
                        else { withAnimation(.easeInOut(duration: 0.18)) { windowManager.isDetailsExpanded.toggle() } }
                    }
                }

                Toggle(tr("Bật chuyển cửa sổ AltTab", "Enable AltTab switcher"), isOn: $windowManager.isAltTabEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }

            if windowManager.isAltTabEnabled && windowManager.isDetailsExpanded {
                Divider().opacity(0.35)

                HStack(spacing: 6) {
                    Image(systemName: "display.2")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(tr("Chỉ hiện cửa sổ trên màn hình hiện tại", "Only show windows on current display"))
                            .font(.system(size: FS.caption, weight: .semibold))
                        Text(tr("Lọc riêng cửa sổ thuộc màn hình con trỏ chuột đang đứng", "Filter windows belonging to cursor's display"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Toggle(tr("Lọc theo màn hình hiện tại", "Filter by current display"), isOn: $windowManager.showOnlyCurrentScreenWindows)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                .padding(.vertical, 2)

                HStack(spacing: 6) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(tr("Hiện cửa sổ đã thu nhỏ & ứng dụng đang ẩn", "Show minimized & hidden windows"))
                            .font(.system(size: FS.caption, weight: .semibold))
                        Text(tr("Tắt để chỉ hiện các cửa sổ đang mở trên màn hình", "Turn off to list only active visible windows"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Toggle(tr("Hiện cửa sổ thu nhỏ và ẩn", "Show minimized and hidden"), isOn: $windowManager.showMinimizedAndHiddenWindows)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                .padding(.vertical, 2)

                HStack(spacing: 6) {
                    Image(systemName: "number.square")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(tr("Hiện số thứ tự 1–9 để chọn nhanh", "Show 1–9 quick-jump badges"))
                            .font(.system(size: FS.caption, weight: .semibold))
                        Text(tr("Bấm phím 1–9 khi bảng AltTab đang mở để chuyển tức thì", "Press 1–9 while AltTab is open to switch instantly"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Toggle(tr("Hiện số 1–9", "Show 1–9 numbers"), isOn: $windowManager.showWindowNumbers)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                .padding(.vertical, 2)

                ShortcutGrid {
                    shortcutPillRow(key: shortcuts.primaryTitle(.switchWindows), desc: tr("Chuyển tiếp", "Forward"))
                    shortcutPillRow(key: "⇧ " + shortcuts.primaryTitle(.switchWindows), desc: tr("Lùi lại", "Backward"))
                    shortcutPillRow(key: "↑↓←→", desc: tr("Duyệt lưới", "Grid nav"))
                    shortcutPillRow(key: "1..9", desc: tr("Chọn nhanh", "Quick jump"))
                    shortcutPillRow(key: "W / M", desc: tr("Đóng / Thu nhỏ", "Close / Min"))
                    shortcutPillRow(key: "H / Q", desc: tr("Ẩn / Thoát App", "Hide / Quit"))
                }

                if !windowManager.hasScreenRecording {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Cần quyền Ghi màn hình để hiện ảnh chụp cửa sổ thực tế.", "Screen Recording permission needed for live snapshots."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(tr("Cấp quyền", "Grant")) {
                            windowManager.requestScreenRecordingPermission()
                        }
                        .controlSize(.small)
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor.opacity(0.08)))
                }
            }
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 6. Window Snapping Card

private struct WindowSnapSettingsCardView: View {
    @ObservedObject private var snapManager = WindowSnapManager.shared
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.split.2x1")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Chia cửa sổ (Snapping)", "Window Snapping"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    Text(tr("Bố trí cửa sổ tức thì, hỗ trợ nhiều màn hình", "Instant multi-display window tiling"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                if snapManager.isSnapEnabled {
                    cardExpandButton(
                        isExpanded: snapManager.isDetailsExpanded,
                        helpExpanded: tr("Thu gọn chi tiết", "Collapse details"),
                        helpCollapsed: tr("Xem chi tiết", "View details")
                    ) {
                        if reduceMotion { snapManager.isDetailsExpanded.toggle() }
                        else { withAnimation(.easeInOut(duration: 0.18)) { snapManager.isDetailsExpanded.toggle() } }
                    }
                }

                Toggle(tr("Bật chia cửa sổ", "Enable window snapping"), isOn: $snapManager.isSnapEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }

            if snapManager.isSnapEnabled && snapManager.isDetailsExpanded {
                Divider().opacity(0.35)
                WindowDisplayTransferModeView(settings: .shared)
                Divider().opacity(0.35)

                VStack(spacing: 6) {
                    ShortcutGrid {
                        shortcutPillRow(key: shortcuts.primaryTitle(.leftHalf), desc: tr("Nửa trái", "Left Half"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.rightHalf), desc: tr("Nửa phải", "Right Half"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.topHalf), desc: tr("Nửa trên", "Top Half"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.bottomHalf), desc: tr("Nửa dưới", "Bottom Half"))
                    }
                    ShortcutGrid {
                        shortcutPillRow(key: shortcuts.primaryTitle(.maximize), desc: tr("Phóng lớn", "Maximize"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.center), desc: tr("Căn giữa", "Center"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.restoreWindow), desc: tr("Khôi phục", "Restore size"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.topLeft), desc: tr("Góc trên trái", "Top left"))
                    }
                    ShortcutGrid {
                        shortcutPillRow(key: shortcuts.primaryTitle(.nextDisplay), desc: tr("Màn hình phải", "Next Display"))
                        shortcutPillRow(key: shortcuts.primaryTitle(.previousDisplay), desc: tr("Màn hình trái", "Prev Display"))
                    }
                }
            }
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 7. Clipboard Settings Card

private struct ClipboardSettingsCardView: View {
    @ObservedObject private var clipboardManager = ClipboardManager.shared
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Lịch sử Clipboard", "Clipboard History"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    Text(tr("Lưu văn bản, ảnh, màu, tệp — tìm kiếm & dán tức thì", "Save text, images, colors, files — search & paste"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                if clipboardManager.isMonitoringEnabled {
                    cardExpandButton(
                        isExpanded: clipboardManager.isDetailsExpanded,
                        helpExpanded: tr("Thu gọn chi tiết", "Collapse details"),
                        helpCollapsed: tr("Xem cài đặt Clipboard", "View Clipboard settings")
                    ) {
                        if reduceMotion { clipboardManager.isDetailsExpanded.toggle() }
                        else { withAnimation(.easeInOut(duration: 0.18)) { clipboardManager.isDetailsExpanded.toggle() } }
                    }
                }

                Toggle(tr("Theo dõi Clipboard", "Monitor Clipboard"), isOn: $clipboardManager.isMonitoringEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }

            if clipboardManager.isMonitoringEnabled && clipboardManager.isDetailsExpanded {
                Divider().opacity(0.35)

                ShortcutGrid {
                    shortcutPillRow(key: shortcuts.primaryTitle(.clipboard), desc: tr("Mở bảng HUD", "Open HUD"))
                    shortcutPillRow(key: "1..9 / ⌘1..9", desc: tr("Dán tức thì", "Instant Paste"))
                    shortcutPillRow(key: "⇧↵", desc: tr("Dán chữ thuần", "Plain Text"))
                    shortcutPillRow(key: "⌘C", desc: tr("Chỉ sao chép", "Copy Only"))
                    shortcutPillRow(key: "Tab", desc: tr("Đổi bộ lọc", "Switch Filter"))
                    shortcutPillRow(key: "⌥P / ⌥⌫", desc: tr("Ghim / Xóa", "Pin / Delete"))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Vị trí hiện bảng HUD:", "HUD popup position:"))
                        .font(.system(size: FS.caption, weight: .medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 5) {
                        ForEach(ClipboardHUDPositionMode.allCases) { mode in
                            positionModeButton(mode)
                        }
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "sidebar.right")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Hiện khung xem trước bên phải (2 cột)", "Show right preview pane (2-column)"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Toggle(tr("Hiện khung xem trước", "Show preview pane"), isOn: $clipboardManager.showPreviewPane)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                    }

                    HStack {
                        Text(tr("Giới hạn lưu trữ:", "Max items:"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(tr("Đang lưu \(clipboardManager.items.count) mục", "\(clipboardManager.items.count) items stored"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 5) {
                        ForEach([50, 100, 200, 500], id: \.self) { count in
                            chipButton("\(count)", selected: clipboardManager.maxItemsCount == count) {
                                clipboardManager.maxItemsCount = count
                            }
                        }
                        chipButton("∞", selected: clipboardManager.hasUnlimitedHistory) {
                            clipboardManager.maxItemsCount = 0
                        }
                        Spacer()
                    }

                    HStack(spacing: 5) {
                        Text(tr("Tự xoá:", "Cleanup:"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(.secondary)

                        ForEach([0, 7, 30, 90], id: \.self) { days in
                            chipButton(days == 0 ? tr("Không", "Never") : "\(days)" + tr("ng", "d"),
                                       selected: clipboardManager.autoCleanupDays == days) {
                                clipboardManager.autoCleanupDays = days
                            }
                        }
                        Spacer()
                    }

                    HStack(spacing: 8) {
                        Button {
                            clipboardManager.cleanupNow()
                        } label: {
                            Text(tr("Dọn mục cũ", "Clean old"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 28)
                                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                                .foregroundStyle(.primary)
                                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            clipboardManager.requestClearAllUnpinned()
                        } label: {
                            Text(clipboardManager.pendingClearAllConfirm ? tr("Bấm lần nữa để xóa", "Click again to confirm") : tr("Xoá tất cả", "Clear all"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 28)
                                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.bad.opacity(clipboardManager.pendingClearAllConfirm ? 0.18 : 0.08)))
                                .foregroundStyle(Tone.bad)
                                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    if let message = clipboardManager.cleanupMessage {
                        Text(message)
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(Tone.warn)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if clipboardManager.hasUnlimitedHistory {
                        Text(clipboardManager.autoCleanupDays == 0
                             ? tr("Không giới hạn: nên bật tự xoá định kỳ để tránh phình bộ nhớ.", "Unlimited: enable auto-cleanup to keep storage lean.")
                             : tr("Không giới hạn • tự xoá mục chưa ghim sau \(clipboardManager.autoCleanupDays) ngày.", "Unlimited • auto-cleans unpinned items after \(clipboardManager.autoCleanupDays) days."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(Tone.warn)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(tr("Bỏ qua mật khẩu (1Password, Bitwarden, Keychain)", "Ignore passwords (1Password, Bitwarden, Keychain)"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Toggle(tr("Bỏ qua mật khẩu", "Ignore concealed passwords"), isOn: $clipboardManager.ignoreConcealedTypes)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }

                HStack(spacing: 6) {
                    Button {
                        clipboardManager.toggleHUD()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "macwindow")
                                .font(.system(size: FS.caption))
                                .accessibilityHidden(true)
                            Text(tr("Mở HUD (\(shortcuts.primaryTitle(.clipboard)))", "Open HUD (\(shortcuts.primaryTitle(.clipboard)))"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                        .foregroundStyle(.primary)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        if !clipboardManager.isHUDVisible {
                            clipboardManager.showHUD()
                        }
                        clipboardManager.isShowingHUDSettings = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: FS.caption))
                                .accessibilityHidden(true)
                            Text(tr("Cài đặt riêng", "Settings"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 11)
                        .frame(minHeight: 28)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor.opacity(0.14)))
                        .foregroundStyle(Color.accentColor)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(tr("Mở bảng cài đặt chi tiết của Clipboard (⌘,)", "Open dedicated Clipboard settings (⌘,)"))
                }
            }
        }
        .padding(10)
        .cardBackground()
    }

    private func positionModeButton(_ mode: ClipboardHUDPositionMode) -> some View {
        let selected = clipboardManager.hudPositionMode == mode
        return Button {
            clipboardManager.hudPositionMode = mode
        } label: {
            HStack(spacing: 4) {
                Image(systemName: mode.icon)
                    .font(.system(size: FS.caption))
                    .accessibilityHidden(true)
                Text(mode.shortTitle)
                    .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
            )
            .foregroundStyle(selected ? .white : .primary)
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(mode.subtitle)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - 8. Screenshot Settings Card

private struct ScreenshotSettingsCardView: View {
    @ObservedObject private var screenshotManager = ScreenshotManager.shared
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Chụp ảnh màn hình", "Screenshot Snipping"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    Text(tr("Kéo chọn vùng, vẽ chú thích, che mờ pixel, ⌘C / ⌘S", "Crop area, draw annotations, pixelate, ⌘C / ⌘S"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                if screenshotManager.isScreenshotEnabled {
                    cardExpandButton(
                        isExpanded: screenshotManager.isDetailsExpanded,
                        helpExpanded: tr("Thu gọn chi tiết", "Collapse details"),
                        helpCollapsed: tr("Xem chi tiết chụp ảnh", "View screenshot details")
                    ) {
                        if reduceMotion { screenshotManager.isDetailsExpanded.toggle() }
                        else { withAnimation(.easeInOut(duration: 0.18)) { screenshotManager.isDetailsExpanded.toggle() } }
                    }
                }

                Toggle(tr("Bật chụp ảnh màn hình", "Enable screenshot snipping"), isOn: $screenshotManager.isScreenshotEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }

            if screenshotManager.isScreenshotEnabled && screenshotManager.isDetailsExpanded {
                Divider().opacity(0.35)

                ShortcutGrid {
                    shortcutPillRow(key: shortcuts.primaryTitle(.screenshot), desc: tr("Mở chụp ảnh", "Start Snipping"))
                    shortcutPillRow(key: "⌘C", desc: tr("Sao chép ảnh", "Copy Image"))
                    shortcutPillRow(key: "⌘S", desc: tr("Lưu ảnh PNG", "Save PNG"))
                    shortcutPillRow(key: "⎋", desc: tr("Huỷ bỏ", "Cancel"))
                }

                Button {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        screenshotManager.startCapture()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: FS.caption))
                            .accessibilityHidden(true)
                        Text(tr("Chụp màn hình ngay", "Capture Screenshot Now"))
                            .font(.system(size: FS.caption, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .foregroundStyle(.primary)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .cardBackground()
    }
}

// MARK: - 9. Mouse Chording Card

private struct MouseChordCardView: View {
    @ObservedObject var displayManager: DisplayManager

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "cursorarrow.click.2")
                .font(.system(size: FS.body, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(tr("Bấm Chuột Trái + Phải mở Mission Control", "Left + Right click opens Mission Control"))
                    .font(.system(size: FS.label, weight: .semibold))
                Text(tr("Mở Mission Control (F3) bằng chuột không cần chạm phím", "Trigger Mission Control (F3) directly from mouse"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Toggle(tr("Bấm đồng thời chuột mở Mission Control", "Mouse chord Mission Control"), isOn: Binding(
                get: { displayManager.isMouseChordEnabled },
                set: { displayManager.isMouseChordEnabled = $0 }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
        }
        .padding(10)
        .cardBackground()
    }
}
