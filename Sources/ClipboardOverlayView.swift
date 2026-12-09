import SwiftUI
import AppKit

// MARK: - Clipboard HUD Overlay View (Raycast / Maccy-Grade 2-Pane + Compact + Built-in Settings)

public struct ClipboardOverlayView: View {
    @ObservedObject var manager: ClipboardManager
    @ObservedObject private var languageManager = LanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isSearchFocused: Bool
    @State private var hoveredPreviewID: UUID? = nil

    public init(manager: ClipboardManager) {
        self.manager = manager
    }

    private var activePreviewItem: ClipItem? {
        if let hoverID = hoveredPreviewID,
           let hovered = manager.filteredItems.first(where: { $0.id == hoverID }) {
            return hovered
        }
        return manager.selectedItem
    }

    public var body: some View {
        let items = manager.filteredItems
        let _ = manager.thumbnailRevision
        let hudWidth = manager.activeHUDWidth

        return ZStack {
            // Crisp native frosted surface (high contrast in both Dark & Light mode)
            VisualEffectBackground(material: .popover, blendingMode: .behindWindow)
                .overlay(Color(nsColor: .windowBackgroundColor).opacity(0.88))
                .clipShape(RoundedRectangle(cornerRadius: Rad.lg, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                        .stroke(Color.primary.opacity(0.16), lineWidth: 1)
                )

            if manager.isShowingHUDSettings {
                ClipboardHUDSettingsView(manager: manager)
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    topSearchBar
                    Divider().opacity(0.5)
                    filterTabBar

                    // Quick-access Pinned strip (1-click paste without stealing #1 from latest copies!)
                    if !manager.pinnedItems.isEmpty && manager.selectedFilter == .all && manager.searchText.isEmpty {
                        Divider().opacity(0.35)
                        pinnedQuickStrip
                    }

                    Divider().opacity(0.5)

                    if items.isEmpty {
                        emptyStateView(isSearching: !manager.searchText.isEmpty || manager.selectedFilter != .all)
                    } else if manager.showPreviewPane {
                        HStack(spacing: 0) {
                            clipsListPane(items: items)
                                .frame(width: 344)

                            Divider().opacity(0.5)

                            if let preview = activePreviewItem {
                                ClipboardPreviewPane(item: preview, manager: manager)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                Spacer()
                            }
                        }
                        .frame(maxHeight: .infinity)
                    } else {
                        clipsListPane(items: items)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    Divider().opacity(0.5)
                    footerBar(count: items.count)
                }
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Rad.lg, style: .continuous))
        .frame(width: hudWidth, height: ClipboardManager.hudHeight)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: manager.isShowingHUDSettings)
        .id(languageManager.currentLanguage)
        .onAppear {
            if !manager.isShowingHUDSettings {
                isSearchFocused = true
            }
        }
        .onChange(of: manager.hudOpenToken) {
            hoveredPreviewID = nil
            isSearchFocused = true
        }
        .onChange(of: manager.selectedIndex) {
            hoveredPreviewID = nil
        }
        .onChange(of: manager.isShowingHUDSettings) {
            if !manager.isShowingHUDSettings {
                isSearchFocused = true
            }
        }
    }

    // MARK: - 1. Spotlight-Style Search Header + Dedicated Settings Gear

    private var topSearchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: FS.subhead, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(
                manager.showPreviewPane
                    ? tr("Tìm kiếm lịch sử clipboard… (Tab lọc, 1–9 dán nhanh)", "Search clipboard history… (Tab filter, 1–9 quick paste)")
                    : tr("Tìm kiếm clipboard… (1–9 dán)", "Search clipboard… (1–9 paste)"),
                text: $manager.searchText
            )
            .textFieldStyle(.plain)
            .font(.system(size: FS.title, weight: .regular))
            .focused($isSearchFocused)
            .onSubmit {
                manager.pasteSelectedItem()
            }

            if let toast = manager.hudToast {
                Text(toast)
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .transition(.opacity)
                    .lineLimit(1)
            }

            if !manager.searchText.isEmpty {
                Button {
                    manager.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: FS.body))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .help(tr("Xóa từ khóa", "Clear search"))
                .accessibilityLabel(tr("Xóa từ khóa tìm kiếm", "Clear search"))
            }

            // Toggle Preview Pane quick button (2-pane <-> compact 1-pane)
            Button {
                manager.showPreviewPane.toggle()
            } label: {
                Image(systemName: manager.showPreviewPane ? "sidebar.right" : "rectangle.split.2x1")
                    .font(.system(size: FS.label, weight: .medium))
                    .foregroundStyle(manager.showPreviewPane ? Color.accentColor : Color.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
                    .contentShape(Circle())
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(manager.showPreviewPane ? tr("Thu gọn thành 1 cột", "Switch to compact 1-pane") : tr("Mở khung xem trước bên phải", "Show right preview pane"))
            .accessibilityLabel(tr("Bật tắt khung xem trước", "Toggle preview pane"))

            // Dedicated Clipboard Settings Button (⌘,)
            Button {
                manager.isShowingHUDSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: FS.label, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
                    .contentShape(Circle())
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(tr("Cài đặt riêng Clipboard (⌘,)", "Clipboard settings (⌘,)"))
            .accessibilityLabel(tr("Cài đặt Clipboard", "Clipboard settings"))

            // Close HUD Button
            Button {
                manager.hideHUD()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: FS.label, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
                    .contentShape(Circle())
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(tr("Đóng (Esc)", "Close (Esc)"))
            .accessibilityLabel(tr("Đóng Clipboard HUD", "Close Clipboard HUD"))
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
    }

    // MARK: - 2. Filter Strip (Scrollable gracefully in Compact Mode, Fits in 1 Row in Expanded Mode)

    private var filterTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(ClipType.filterTabs, id: \.self) { type in
                    let active = manager.selectedFilter == type
                    let badgeCount: Int? = (type == .pinned && !manager.pinnedItems.isEmpty) ? manager.pinnedItems.count : nil

                    Button {
                        manager.selectedFilter = type
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: type.icon)
                                .font(.system(size: FS.caption, weight: .semibold))
                                .foregroundStyle(active ? Color.white : (type == .pinned ? Tone.warn : Color.secondary))
                                .accessibilityHidden(true)
                            Text(type.title)
                                .font(.system(size: FS.caption, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                            if let count = badgeCount {
                                Text("\(count)")
                                    .font(.system(size: FS.caption, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 0.5)
                                    .background(Capsule().fill(active ? Color.white.opacity(0.24) : Tone.warn.opacity(0.18)))
                                    .foregroundStyle(active ? Color.white : Tone.warn)
                            }
                        }
                        .padding(.horizontal, manager.showPreviewPane ? 9 : 7.5)
                        .frame(minHeight: 28)
                        .background(
                            RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                                .fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(active ? Color.white : Color.primary)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    // MARK: - 3. Quick-Access Pinned Strip

    private var pinnedQuickStrip: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                Image(systemName: "pin.fill")
                    .font(.system(size: FS.caption))
                    .foregroundStyle(Tone.warn)
                    .accessibilityHidden(true)
                Text(tr("Ghim:", "Pinned:"))
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .fixedSize()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(manager.pinnedItems) { pinned in
                        Button {
                            manager.handlePrimaryItemAction(pinned)
                        } label: {
                            HStack(spacing: 5) {
                                if let appIcon = manager.sourceAppIcon(for: pinned) {
                                    Image(nsImage: appIcon)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(maxHeight: 14)
                                        .accessibilityHidden(true)
                                }
                                Text(pinned.title)
                                    .font(.system(size: FS.caption, weight: .medium))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            .frame(maxWidth: 220, minHeight: 28, alignment: .leading)
                            .padding(.horizontal, 9)
                            .background(Capsule().fill(Tone.warn.opacity(0.12)))
                            .overlay(Capsule().strokeBorder(Tone.warn.opacity(0.32), lineWidth: 1))
                            .foregroundStyle(.primary)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .fixedSize(horizontal: true, vertical: false)
                        .help(tr("Bấm để dán ngay: \(pinned.title)", "Click to paste: \(pinned.title)"))
                        .contextMenu {
                            Button(tr("Dán ngay", "Paste")) { manager.pasteItem(pinned) }
                            Button(tr("Chỉ sao chép", "Copy Only")) { manager.copyItemOnly(pinned) }
                            Divider()
                            Button(tr("Bỏ ghim", "Unpin")) { manager.togglePin(pinned) }
                        }
                    }
                }
                .padding(.horizontal, 1)
                .padding(.vertical, 1)
                .padding(.trailing, 4)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.02))
    }

    // MARK: - 4. Smooth Virtualized List

    private func clipsListPane(items: [ClipItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 3) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        ClipRowView(
                            item: item,
                            index: index,
                            isSelected: manager.selectedIndex == index,
                            manager: manager,
                            onHoverChange: { hovering in
                                if hovering {
                                    hoveredPreviewID = item.id
                                } else if hoveredPreviewID == item.id {
                                    hoveredPreviewID = nil
                                }
                            }
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .onChange(of: manager.keyboardScrollToken) {
                guard manager.selectedIndex >= 0 && manager.selectedIndex < items.count else { return }
                let targetID = items[manager.selectedIndex].id
                if reduceMotion {
                    proxy.scrollTo(targetID, anchor: .center)
                } else {
                    withAnimation(.easeOut(duration: 0.10)) {
                        proxy.scrollTo(targetID, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - 5. Empty State

    private func emptyStateView(isSearching: Bool) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: isSearching ? "magnifyingglass" : "doc.on.clipboard")
                .font(.system(size: FS.huge))
                .foregroundStyle(.secondary.opacity(0.55))
                .accessibilityHidden(true)

            Text(isSearching
                 ? tr("Không tìm thấy mục nào khớp", "No matching items found")
                 : tr("Lịch sử Clipboard đang trống", "Clipboard History is Empty"))
                .font(.system(size: FS.title, weight: .semibold))
                .foregroundStyle(.primary)

            Text(isSearching
                 ? tr("Thử đổi bộ lọc (Tab) hoặc xóa từ khóa tìm kiếm.", "Try switching filters (Tab) or clearing the search.")
                 : tr("Sao chép (⌘C) văn bản, ảnh, liên kết, mã màu hoặc tệp tin — mục mới nhất sẽ luôn nằm ở #1.", "Copy (⌘C) text, images, links, colors, or files — your latest copy always appears at #1."))
                .font(.system(size: FS.label))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 6. Bottom Footer Bar

    private func footerBar(count: Int) -> some View {
        HStack(spacing: 6) {
            if manager.showPreviewPane {
                HStack(spacing: 7) {
                    legendItem(key: "↵", label: manager.pasteOnClick ? tr("Dán", "Paste") : tr("Chép", "Copy"))
                    legendItem(key: "⇧↵", label: tr("Thuần", "Plain"))
                    legendItem(key: "⌘Y", label: tr("Xem", "Look"))
                    legendItem(key: "1–9", label: tr("Nhanh", "Quick"))
                    legendItem(key: "Tab", label: tr("Lọc", "Filter"))
                    legendItem(key: "⌘,", label: tr("Cài đặt", "Prefs"))
                }
            } else {
                HStack(spacing: 6) {
                    legendItem(key: "↵", label: tr("Dán", "Paste"))
                    legendItem(key: "1–9", label: tr("Nhanh", "Quick"))
                    legendItem(key: "⌘,", label: tr("Cài đặt", "Prefs"))
                    legendItem(key: "⎋", label: tr("Đóng", "Esc"))
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 7) {
                Text(tr("\(count) mục", "\(count) items"))
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()

                Button {
                    manager.requestClearAllUnpinned()
                } label: {
                    Text(manager.pendingClearAllConfirm ? tr("Xác nhận?", "Confirm?") : tr("Xóa lịch sử", "Clear"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .padding(.horizontal, 8)
                        .frame(minHeight: 28)
                        .background(
                            RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                                .fill(manager.pendingClearAllConfirm ? Tone.bad : Tone.bad.opacity(0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                                .stroke(Tone.bad.opacity(manager.pendingClearAllConfirm ? 0 : 0.35), lineWidth: 1)
                        )
                        .foregroundStyle(manager.pendingClearAllConfirm ? Color.white : Tone.bad)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(manager.items.isEmpty)
                .help(tr("Xóa tất cả mục chưa ghim (bấm 2 lần để xác nhận)", "Clear all unpinned items (click twice to confirm)"))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(Color.primary.opacity(0.025))
    }

    private func legendItem(key: String, label: String) -> some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.09)))
                .foregroundStyle(.primary)
            Text(label)
                .font(.system(size: FS.caption))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - Dedicated In-HUD Clipboard Settings View (⌘, or ⚙️ Button)

private struct ClipboardHUDSettingsView: View {
    @ObservedObject var manager: ClipboardManager

    var body: some View {
        VStack(spacing: 0) {
            // Top Header
            HStack(spacing: 8) {
                Button {
                    manager.isShowingHUDSettings = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: FS.label, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(tr("Quay lại", "Back"))
                            .font(.system(size: FS.label, weight: .semibold))
                    }
                    .padding(.horizontal, 9)
                    .frame(minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                    .foregroundStyle(.primary)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)

                HStack(spacing: 5) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: FS.body, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text(tr("Cài đặt Clipboard", "Clipboard Settings"))
                        .font(.system(size: FS.title, weight: .semibold))
                }

                Spacer()

                Text("⌘,")
                    .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.08)))
                    .foregroundStyle(.secondary)

                Button {
                    manager.hideHUD()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                        .contentShape(Circle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .help(tr("Đóng (Esc)", "Close"))
                .accessibilityLabel(tr("Đóng bảng cài đặt", "Close settings"))
            }
            .padding(.horizontal, 12)
            .frame(height: 46)

            Divider().opacity(0.5)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 9) {
                    // 1. Popup Position Mode (At Mouse Cursor / Center / Remember Dragged)
                    VStack(alignment: .leading, spacing: 6) {
                        Label(tr("Vị trí hiển thị bảng Clipboard", "Popup Position"), systemImage: "cursorarrow.click.2")
                            .font(.system(size: FS.label, weight: .semibold))
                            .foregroundStyle(.primary)

                        let cols = manager.showPreviewPane
                            ? [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)]
                            : [GridItem(.flexible())]

                        LazyVGrid(columns: cols, spacing: 7) {
                            ForEach(ClipboardHUDPositionMode.allCases) { mode in
                                positionModeCard(mode)
                            }
                        }
                    }
                    .padding(9)
                    .cardBackground()

                    // 2. Display & Paste Behavior
                    VStack(alignment: .leading, spacing: 6) {
                        Label(tr("Hiển thị & Hành vi dán", "Display & Paste Behavior"), systemImage: "slider.horizontal.3")
                            .font(.system(size: FS.label, weight: .semibold))
                            .foregroundStyle(.primary)

                        settingToggleRow(
                            icon: "sidebar.right",
                            title: tr("Hiện khung xem trước bên phải (2 cột)", "Show right preview pane (2-column)"),
                            subtitle: tr("Tắt để thu gọn thành 1 cột nhỏ gọn khi bật theo chuột", "Turn off for an ultra-compact 1-column popup at cursor"),
                            isOn: $manager.showPreviewPane
                        )
                        Divider().opacity(0.35)
                        settingToggleRow(
                            icon: "cursorarrow.click",
                            title: tr("Bấm 1 lần để dán trực tiếp", "Single-click pastes directly"),
                            subtitle: tr("Tắt nếu bạn chỉ muốn bấm để sao chép rồi tự bấm ⌘V", "Turn off to copy on click without auto-pasting"),
                            isOn: $manager.pasteOnClick
                        )
                        Divider().opacity(0.35)
                        settingToggleRow(
                            icon: "arrow.up.to.line",
                            title: tr("Tự đẩy mục vừa dán lên #1 (MRU)", "Move pasted item to #1 (MRU)"),
                            subtitle: tr("Giữ các nội dung hay dùng luôn ở đầu danh sách", "Keep frequently pasted items at the very top"),
                            isOn: $manager.promoteOnPaste
                        )
                        Divider().opacity(0.35)
                        settingToggleRow(
                            icon: "textformat.alt",
                            title: tr("Mặc định dán dạng chữ thuần", "Paste as plain text by default"),
                            subtitle: tr("Tự bỏ font/màu khi bấm hoặc nhấn ↵ (giữ ⇧↵ để dán gốc)", "Strips formatting on click or ↵ (hold ⇧↵ for original)"),
                            isOn: $manager.defaultPastePlainText
                        )
                        Divider().opacity(0.35)
                        settingToggleRow(
                            icon: "speaker.wave.2",
                            title: tr("Âm thanh nhẹ khi dán / sao chép", "Subtle sound on paste / copy"),
                            subtitle: tr("Phát hiệu ứng âm thanh ngắn khi thao tác xong", "Plays a soft macOS sound when pasting or copying"),
                            isOn: $manager.playSoundFeedback
                        )
                    }
                    .padding(9)
                    .cardBackground()

                    // 3. Storage & Privacy
                    VStack(alignment: .leading, spacing: 7) {
                        Label(tr("Lưu trữ & Bảo mật", "Storage & Privacy"), systemImage: "lock.shield")
                            .font(.system(size: FS.label, weight: .semibold))
                            .foregroundStyle(.primary)

                        HStack(spacing: 6) {
                            Text(tr("Giới hạn lưu:", "Max items:"))
                                .font(.system(size: FS.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            ForEach([50, 100, 200, 500], id: \.self) { count in
                                settingsChip("\(count)", selected: manager.maxItemsCount == count) {
                                    manager.maxItemsCount = count
                                }
                            }
                            settingsChip("∞", selected: manager.hasUnlimitedHistory) {
                                manager.maxItemsCount = 0
                            }
                        }

                        HStack(spacing: 6) {
                            Text(tr("Tự xóa mục cũ:", "Auto cleanup:"))
                                .font(.system(size: FS.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            ForEach([0, 7, 30, 90], id: \.self) { days in
                                settingsChip(days == 0 ? tr("Không", "Never") : "\(days)" + tr("ng", "d"),
                                             selected: manager.autoCleanupDays == days) {
                                    manager.autoCleanupDays = days
                                }
                            }
                        }

                        Divider().opacity(0.35)

                        settingToggleRow(
                            icon: "key.fill",
                            title: tr("Bỏ qua mật khẩu (1Password, Bitwarden, Keychain)", "Ignore passwords (1Password, Bitwarden, Keychain)"),
                            subtitle: tr("Không lưu dữ liệu nhạy cảm có cờ Concealed / Transient", "Skips sensitive items marked Concealed / Transient"),
                            isOn: $manager.ignoreConcealedTypes
                        )
                    }
                    .padding(10)
                    .cardBackground()
                }
                .padding(10)
            }

            Divider().opacity(0.5)

            HStack {
                Text(tr("Mọi thay đổi được lưu tự động · Áp dụng ngay lập tức", "Changes save automatically · Take effect immediately"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    manager.isShowingHUDSettings = false
                } label: {
                    Text(tr("Xong", "Done"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 28)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor))
                        .foregroundStyle(Color.white)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Color.primary.opacity(0.025))
        }
    }

    private func positionModeCard(_ mode: ClipboardHUDPositionMode) -> some View {
        let selected = manager.hudPositionMode == mode
        return Button {
            manager.hudPositionMode = mode
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: mode.icon)
                        .font(.system(size: FS.body, weight: .semibold))
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                    Text(mode.title)
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: FS.body))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                }
                Text(mode.subtitle)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .stroke(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func settingToggleRow(icon: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: FS.label, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: FS.label, weight: .medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Color.accentColor)
                .labelsHidden()
        }
    }

    private func settingsChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                .padding(.horizontal, 8)
                .frame(minHeight: 28)
                .background(Capsule().fill(selected ? Color.accentColor : Color.primary.opacity(0.07)))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Lightweight Single Row View (Local Hover State -> 120Hz Silky Scrolling!)

private struct ClipRowView: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    @ObservedObject var manager: ClipboardManager
    let onHoverChange: (Bool) -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let shortcutDigit = index < 9 ? "\(index + 1)" : nil

        Button {
            manager.handlePrimaryItemAction(item)
        } label: {
            HStack(spacing: 8) {
                leadingVisual

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: FS.body, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    HStack(spacing: 4) {
                        if let appName = item.sourceAppName, !appName.isEmpty {
                            Text(appName)
                                .font(.system(size: FS.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("·")
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.tertiary)
                        }

                        Text(item.relativeTimeText)
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if item.type == .file || item.type == .url || item.type == .image {
                            Text("·")
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.tertiary)
                            Text(item.detail)
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(Tone.warn)
                            .accessibilityHidden(true)
                    }

                    if let digit = shortcutDigit {
                        Text(digit)
                            .font(.system(size: FS.caption, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Color.white : Color.secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.08))
                            )
                    }
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .frame(minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(isSelected
                          ? Color.accentColor.opacity(0.16)
                          : (isHovered ? Color.primary.opacity(0.06) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .stroke(isSelected ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            onHoverChange(hovering)
        }
        .contextMenu {
            Button(tr("Dán (↵)", "Paste (↵)")) { manager.pasteItem(item) }
            if item.plainText != nil {
                Button(tr("Dán chữ thuần (⇧↵)", "Paste Plain Text (⇧↵)")) { manager.pasteItem(item, plainTextOnly: true) }
            }
            Button(tr("Chỉ sao chép (⌘C)", "Copy Only (⌘C)")) { manager.copyItemOnly(item) }
            if item.type == .url || item.type == .file {
                Button(item.type == .url ? tr("Mở liên kết", "Open Link") : tr("Mở trong Finder", "Reveal in Finder")) {
                    manager.openItemExternally(item)
                }
            }
            Divider()
            Button(item.isPinned ? tr("Bỏ ghim (⌥P)", "Unpin (⌥P)") : tr("Ghim (⌥P)", "Pin (⌥P)")) {
                manager.togglePin(item)
            }
            Button(tr("Xóa (⌥⌫)", "Delete (⌥⌫)"), role: .destructive) {
                manager.deleteItem(item)
            }
        }
        .accessibilityLabel("\(item.title), \(item.sourceAppName ?? "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var leadingVisual: some View {
        switch item.type {
        case .color:
            if let hex = item.colorHex {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(hex: hex))
                    .frame(width: 24, height: 24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.primary.opacity(0.22), lineWidth: 0.75)
                    )
            }
        case .image:
            if let thumb = manager.cachedThumbnail(for: item) {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 28, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                    .accessibilityHidden(true)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                    Image(systemName: "photo")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(width: 28, height: 24)
            }
        case .file:
            if let thumb = manager.fileRowThumbnail(for: item), thumb.isRichThumbnail {
                Image(nsImage: thumb.image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 28, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                    .accessibilityHidden(true)
            } else if let path = item.fileURLs?.first, !path.isEmpty {
                Image(nsImage: manager.fileIcon(for: path))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                    Image(systemName: "doc.fill")
                        .font(.system(size: FS.body))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
                .frame(width: 24, height: 24)
            }
        case .url:
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
                Image(systemName: "link")
                    .font(.system(size: FS.label, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
            .frame(width: 24, height: 24)
        case .text, .rtf, .all, .pinned:
            if let appIcon = manager.sourceAppIcon(for: item) {
                Image(nsImage: appIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                    Image(systemName: item.type.icon)
                        .font(.system(size: FS.label))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(width: 24, height: 24)
            }
        }
    }
}

// MARK: - Right Pane: Rich Preview Inspector & Power Actions

private struct ClipboardPreviewPane: View {
    let item: ClipItem
    @ObservedObject var manager: ClipboardManager
    @State private var selectedFilePath: String? = nil

    private var activeFilePath: String? {
        guard item.type == .file else { return nil }
        let paths = item.fileURLs ?? [item.detail]
        if let sel = selectedFilePath, paths.contains(sel) {
            return sel
        }
        return paths.first
    }

    var body: some View {
        let _ = manager.thumbnailRevision
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                if let appIcon = manager.sourceAppIcon(for: item) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: item.type.icon)
                        .font(.system(size: FS.body, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.sourceAppName ?? item.type.title)
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.fullTimestampText)
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                if manager.quickLookURL(for: item, specificPath: activeFilePath) != nil {
                    Button {
                        manager.openQuickLook(for: item, specificPath: activeFilePath)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "eye.fill")
                                .font(.system(size: FS.caption))
                                .accessibilityHidden(true)
                            Text(tr("Quick Look", "Quick Look"))
                                .font(.system(size: FS.caption, weight: .semibold))
                        }
                        .padding(.horizontal, 8)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                        .foregroundStyle(Color.accentColor)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(tr("Xem nhanh gốc macOS (Space hoặc ⌘Y)", "Native macOS Quick Look (Space or ⌘Y)"))
                    .accessibilityLabel(tr("Mở Quick Look gốc macOS", "Open native macOS Quick Look"))
                } else {
                    Text(item.type.title)
                        .font(.system(size: FS.caption, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                        .foregroundStyle(.secondary)
                }
            }

            previewSurface
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(
                            RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: Rad.md, style: .continuous))

            statsBar
            actionDock
        }
        .padding(12)
        .onChange(of: item.id) {
            selectedFilePath = nil
        }
    }

    @ViewBuilder
    private var previewSurface: some View {
        switch item.type {
        case .image:
            VStack(spacing: 0) {
                if let img = manager.cachedThumbnail(for: item) {
                    Button {
                        manager.openQuickLook(for: item)
                    } label: {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                            .padding(8)
                            .contentShape(Rectangle())
                            .accessibilityHidden(true)
                    }
                    .buttonStyle(.plain)
                    .help(tr("Bấm hoặc nhấn Space / ⌘Y để mở Quick Look phóng to", "Click or press Space / ⌘Y for native Quick Look"))
                    .accessibilityLabel(tr("Xem ảnh phóng to trong Quick Look", "View image in Quick Look"))
                } else if manager.isThumbnailMissing(for: item) {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: FS.display))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Không tìm thấy tệp ảnh gốc", "Original image file missing"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView().controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .color:
            let hex = item.colorHex ?? item.title
            let comps = ColorComponents(hex: hex)
            VStack(spacing: 10) {
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(Color(hex: hex))
                    .frame(height: 92)
                    .overlay(
                        RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                            .stroke(Color.primary.opacity(0.18), lineWidth: 1)
                    )

                VStack(spacing: 5) {
                    colorCopyRow(label: "HEX", value: comps.hexString)
                    colorCopyRow(label: "RGB", value: comps.rgbString)
                    colorCopyRow(label: "HSL", value: comps.hslString)
                }
                Spacer(minLength: 0)
            }
            .padding(10)

        case .url:
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(item.plainText ?? item.title)
                        .font(.system(size: FS.body, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.accentColor)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    manager.openItemExternally(item)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "safari")
                            .font(.system(size: FS.label))
                            .accessibilityHidden(true)
                        Text(tr("Mở liên kết trong trình duyệt ↗", "Open link in browser ↗"))
                            .font(.system(size: FS.caption, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor.opacity(0.14)))
                    .foregroundStyle(Color.accentColor)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(10)

        case .file:
            filePreviewContent

        case .text, .rtf, .all, .pinned:
            ScrollView(.vertical, showsIndicators: true) {
                Text(item.plainText ?? item.title)
                    .font(.system(size: FS.body))
                    .foregroundStyle(.primary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
        }
    }

    @ViewBuilder
    private var filePreviewContent: some View {
        let paths = item.fileURLs ?? [item.detail]
        let currentPath = activeFilePath ?? item.detail
        let meta = manager.fileMetadata(for: currentPath)
        let previewThumb = manager.filePreviewThumbnail(for: currentPath)
        let isLoading = manager.isFilePreviewLoading(for: currentPath)
        let fileExists = meta?.exists ?? FileManager.default.fileExists(atPath: currentPath)

        VStack(spacing: 0) {
            // 1. Main Native Visual Preview (Image, PDF, Video, Audio, Office, iWork, Code, 3D, Folder, Archive)
            Group {
                if !fileExists {
                    VStack(spacing: 6) {
                        Image(systemName: "doc.questionmark")
                            .font(.system(size: FS.display))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Tệp không còn tồn tại ở đường dẫn gốc", "File no longer exists at original path"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(currentPath)
                            .font(.system(size: FS.caption, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .textSelection(.enabled)
                            .padding(.horizontal, 10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let snippet = meta?.textSnippet {
                    // Readable, selectable text/code/JSON/Markdown preview right inline!
                    ScrollView(.vertical, showsIndicators: true) {
                        Text(snippet)
                            .font(.system(size: FS.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                            .lineSpacing(2.5)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(9)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let thumb = previewThumb, thumb.isRichThumbnail {
                    // Rich Quick Look rendered preview (JPEG/PNG/HEIC/WEBP/GIF/SVG/PDF/Video/Office/Pages/Keynote/3D!)
                    Button {
                        manager.openQuickLook(for: item, specificPath: currentPath)
                    } label: {
                        ZStack {
                            Image(nsImage: thumb.image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                                .shadow(color: Color.black.opacity(0.18), radius: 6, x: 0, y: 2)
                                .padding(8)
                                .accessibilityHidden(true)

                            if meta?.isVideoOrAudio == true {
                                Circle()
                                    .fill(Color.black.opacity(0.55))
                                    .frame(width: 42, height: 42)
                                    .overlay(
                                        Image(systemName: "play.fill")
                                            .font(.system(size: FS.value, weight: .bold))
                                            .foregroundStyle(Color.white)
                                            .offset(x: 1.5)
                                            .accessibilityHidden(true)
                                    )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(tr("Bấm hoặc nhấn Space / ⌘Y để mở Quick Look gốc macOS", "Click or press Space / ⌘Y for native macOS Quick Look"))
                    .accessibilityLabel(tr("Xem tệp bằng Quick Look", "Preview file with Quick Look"))
                } else if isLoading {
                    VStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(tr("Đang tạo xem trước...", "Generating preview..."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // Native macOS icon + kind summary (Folders, ZIP, DMG, Apps, Audio without cover art, etc.)
                    Button {
                        manager.openQuickLook(for: item, specificPath: currentPath)
                    } label: {
                        VStack(spacing: 6) {
                            Image(nsImage: previewThumb?.image ?? manager.fileIcon(for: currentPath))
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 58, height: 58)
                                .accessibilityHidden(true)
                            Text((currentPath as NSString).lastPathComponent)
                                .font(.system(size: FS.body, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 10)
                            if let m = meta {
                                let parts = [m.kindDescription, m.extraDetail, m.sizeText].compactMap { $0 }
                                if !parts.isEmpty {
                                    Text(parts.joined(separator: " · "))
                                        .font(.system(size: FS.caption))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(tr("Bấm hoặc nhấn Space / ⌘Y để xem nhanh", "Click or press Space / ⌘Y for Quick Look"))
                    .accessibilityLabel(tr("Xem nhanh tệp", "Quick Look file"))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 2. Multi-file Picker Strip (when >1 file copied together in Finder)
            if paths.count > 1 {
                Divider().opacity(0.4)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(paths, id: \.self) { p in
                            let isActive = (p == currentPath)
                            Button {
                                selectedFilePath = p
                            } label: {
                                HStack(spacing: 4) {
                                    Image(nsImage: manager.fileIcon(for: p))
                                        .resizable()
                                        .interpolation(.high)
                                        .aspectRatio(contentMode: .fit)
                                        .frame(maxHeight: 14)
                                        .accessibilityHidden(true)
                                    Text((p as NSString).lastPathComponent)
                                        .font(.system(size: FS.caption, weight: isActive ? .semibold : .medium))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: 145, minHeight: 28)
                                .padding(.horizontal, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                                        .fill(isActive ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
            }

            Divider().opacity(0.4)

            // 3. Compact File Name + Quick Actions Strip (Open / Finder)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text((currentPath as NSString).lastPathComponent)
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text((currentPath as NSString).deletingLastPathComponent)
                        .font(.system(size: FS.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if fileExists {
                    Button {
                        manager.openFileDirectly(currentPath)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: FS.label, weight: .medium))
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.primary)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    .buttonStyle(.plain)
                    .help(tr("Mở tệp bằng ứng dụng mặc định", "Open with default app"))
                    .accessibilityLabel(tr("Mở tệp", "Open file"))

                    Button {
                        manager.revealFileInFinder(currentPath)
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: FS.label, weight: .medium))
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.primary)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    .buttonStyle(.plain)
                    .help(tr("Hiển thị trong Finder", "Reveal in Finder"))
                    .accessibilityLabel(tr("Hiển thị trong Finder", "Reveal in Finder"))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.025))
        }
    }

    private func colorCopyRow(label: String, value: String) -> some View {
        Button {
            manager.copyRawString(value, label: label)
        } label: {
            HStack {
                Text(label)
                    .font(.system(size: FS.caption, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .leading)
                Text(value)
                    .font(.system(size: FS.caption, weight: .medium, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "doc.on.doc")
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 28)
            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tr("Sao chép \(label)", "Copy \(label)"))
    }

    private var statsBar: some View {
        HStack(spacing: 8) {
            switch item.type {
            case .text, .rtf:
                let chars = item.plainText?.count ?? 0
                Text(tr("\(chars) ký tự · \(item.wordCount) từ · \(item.lineCount) dòng",
                        "\(chars) chars · \(item.wordCount) words · \(item.lineCount) lines"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            case .image:
                Text("\(item.title) · \(item.detail)")
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
            case .file:
                let count = item.fileURLs?.count ?? 1
                if let path = activeFilePath, let m = manager.fileMetadata(for: path) {
                    let info = [m.kindDescription, m.extraDetail, m.sizeText].compactMap { $0 }.joined(separator: " · ")
                    Text(count > 1 ? tr("\(count) tệp · \(info)", "\(count) files · \(info)") : info)
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .monospacedDigit()
                } else {
                    Text(tr("\(count) tệp tin đã sao chép", "\(count) copied file(s)"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }
            default:
                Text(item.detail)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
    }

    private var actionDock: some View {
        HStack(spacing: 6) {
            Button {
                manager.pasteItem(item, plainTextOnly: manager.defaultPastePlainText)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.turn.down.left")
                        .font(.system(size: FS.caption, weight: .bold))
                        .accessibilityHidden(true)
                    Text(tr("Dán", "Paste"))
                        .font(.system(size: FS.label, weight: .semibold))
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor))
                .foregroundStyle(Color.white)
                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(tr("Dán trực tiếp (↵)", "Paste directly (↵)"))

            if item.type == .rtf || item.type == .text || item.type == .url {
                Button {
                    manager.pasteItem(item, plainTextOnly: true)
                } label: {
                    Text(tr("Thuần", "Plain"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .padding(.horizontal, 9)
                        .frame(minHeight: 30)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                        .foregroundStyle(.primary)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(tr("Dán dạng chữ thuần không định dạng (⇧↵)", "Paste as plain text (⇧↵)"))
            }

            Button {
                manager.copyItemOnly(item)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: FS.label, weight: .medium))
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                    .foregroundStyle(.primary)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(tr("Chỉ sao chép vào Clipboard (⌘C)", "Copy to Clipboard only (⌘C)"))
            .accessibilityLabel(tr("Chỉ sao chép", "Copy only"))

            Spacer()

            Button {
                manager.togglePin(item)
            } label: {
                Image(systemName: item.isPinned ? "pin.slash.fill" : "pin")
                    .font(.system(size: FS.label, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(item.isPinned ? Tone.warn.opacity(0.18) : Color.primary.opacity(0.08)))
                    .foregroundStyle(item.isPinned ? Tone.warn : Color.secondary)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(item.isPinned ? tr("Bỏ ghim (⌥P)", "Unpin (⌥P)") : tr("Ghim mục này (⌥P)", "Pin item (⌥P)"))
            .accessibilityLabel(item.isPinned ? tr("Bỏ ghim", "Unpin") : tr("Ghim", "Pin"))

            Button {
                manager.deleteItem(item)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: FS.label, weight: .medium))
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.bad.opacity(0.12)))
                    .foregroundStyle(Tone.bad)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(tr("Xóa mục này (⌥⌫)", "Delete item (⌥⌫)"))
            .accessibilityLabel(tr("Xóa mục", "Delete item"))
        }
    }
}

// MARK: - Color Hex Parser & Converter (HEX / RGB / HSL)

private struct ColorComponents {
    let r: Int
    let g: Int
    let b: Int
    let a: Int

    init(hex: String) {
        let cleanHex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleanHex).scanHexInt64(&int)
        switch cleanHex.count {
        case 3:
            self.r = Int((int >> 8) * 17)
            self.g = Int((int >> 4 & 0xF) * 17)
            self.b = Int((int & 0xF) * 17)
            self.a = 255
        case 6:
            self.r = Int(int >> 16)
            self.g = Int(int >> 8 & 0xFF)
            self.b = Int(int & 0xFF)
            self.a = 255
        case 8:
            self.r = Int(int >> 24)
            self.g = Int(int >> 16 & 0xFF)
            self.b = Int(int >> 8 & 0xFF)
            self.a = Int(int & 0xFF)
        default:
            self.r = 0; self.g = 0; self.b = 0; self.a = 255
        }
    }

    var hexString: String {
        a < 255
            ? String(format: "#%02X%02X%02X%02X", r, g, b, a)
            : String(format: "#%02X%02X%02X", r, g, b)
    }

    var rgbString: String {
        a < 255
            ? String(format: "rgba(%d, %d, %d, %.2f)", r, g, b, Double(a) / 255.0)
            : "rgb(\(r), \(g), \(b))"
    }

    var hslString: String {
        let rf = Double(r) / 255.0
        let gf = Double(g) / 255.0
        let bf = Double(b) / 255.0
        let maxC = max(rf, gf, bf)
        let minC = min(rf, gf, bf)
        let l = (maxC + minC) / 2.0
        var h = 0.0
        var s = 0.0
        if maxC != minC {
            let d = maxC - minC
            s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC)
            if maxC == rf { h = (gf - bf) / d + (gf < bf ? 6.0 : 0.0) }
            else if maxC == gf { h = (bf - rf) / d + 2.0 }
            else { h = (rf - gf) / d + 4.0 }
            h *= 60.0
        }
        return "hsl(\(Int(h.rounded())), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
    }
}

private extension Color {
    init(hex: String) {
        let c = ColorComponents(hex: hex)
        self.init(
            .sRGB,
            red: Double(c.r) / 255.0,
            green: Double(c.g) / 255.0,
            blue: Double(c.b) / 255.0,
            opacity: Double(c.a) / 255.0
        )
    }
}
