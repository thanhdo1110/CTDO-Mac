import SwiftUI
import AppKit

// MARK: - Tab 3: System Cleaner & App Uninstaller (CleanMyMac Replacement)

/* Hallmark · pre-emit critique: P5 H5 E5 S5 R5 V5 */
public struct CleanerTabView: View {
    @ObservedObject var cleanerManager: SystemCleanerManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmCleanJunk: Bool = false
    @State private var confirmUninstallAppID: String? = nil
    @State private var confirmTrashFileID: UUID? = nil

    public init(cleanerManager: SystemCleanerManager) {
        self.cleanerManager = cleanerManager
    }

    public var body: some View {
        VStack(spacing: 8) {
            subTabBar

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    switch cleanerManager.selectedSection {
                    case 1:
                        appUninstallerSection
                    case 2:
                        largeFilesSection
                    default:
                        systemJunkSection
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
        }
        .onAppear {
            triggerInitialScanForCurrentSection()
        }
    }

    private func triggerInitialScanForCurrentSection() {
        switch cleanerManager.selectedSection {
        case 1:
            if cleanerManager.installedApps.isEmpty && !cleanerManager.isScanningApps {
                cleanerManager.scanInstalledApps()
            }
        case 2:
            if cleanerManager.largeFiles.isEmpty && !cleanerManager.isScanningLargeFiles {
                cleanerManager.scanLargeFiles()
            }
        default:
            if cleanerManager.totalJunkBytes == 0 && !cleanerManager.isScanningJunk {
                cleanerManager.scanJunk()
            }
        }
    }

    // MARK: - Sub Tab Bar

    private var subTabBar: some View {
        HStack(spacing: 4) {
            subTabButton(index: 0, title: tr("Dọn rác", "Junk"), icon: "sparkles")
            subTabButton(index: 1, title: tr("Gỡ App", "Uninstaller"), icon: "trash")
            subTabButton(index: 2, title: tr("Tệp lớn", "Large Files"), icon: "doc.badge.gearshape")
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.05)))
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private func subTabButton(index: Int, title: String, icon: String) -> some View {
        let isSelected = cleanerManager.selectedSection == index
        return Button {
            confirmCleanJunk = false
            confirmUninstallAppID = nil
            confirmTrashFileID = nil
            if reduceMotion {
                cleanerManager.selectedSection = index
            } else {
                withAnimation(.easeInOut(duration: 0.16)) {
                    cleanerManager.selectedSection = index
                }
            }
            if index == 1 && cleanerManager.installedApps.isEmpty && !cleanerManager.isScanningApps {
                cleanerManager.scanInstalledApps()
            }
            if index == 2 && cleanerManager.largeFiles.isEmpty && !cleanerManager.isScanningLargeFiles {
                cleanerManager.scanLargeFiles()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: FS.caption, weight: .semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: FS.caption, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            )
            .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - SECTION 0: SYSTEM JUNK CLEANER

    private var systemJunkSection: some View {
        let selectedBytes = cleanerManager.selectedJunkBytes
        let canClean = selectedBytes > 0 && !cleanerManager.isCleaningJunk && !cleanerManager.isScanningJunk

        return VStack(spacing: 10) {
            // Hero Status Card
            VStack(spacing: 9) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill((cleanerManager.totalJunkBytes > 0 ? Color.accentColor : Tone.good).opacity(0.14))
                            .frame(width: 40, height: 40)

                        Image(systemName: cleanerManager.totalJunkBytes > 0 ? "trash.circle.fill" : "checkmark.seal.fill")
                            .font(.system(size: FS.display, weight: .bold))
                            .foregroundStyle(cleanerManager.totalJunkBytes > 0 ? Color.accentColor : Tone.good)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(cleanerManager.isScanningJunk
                             ? tr("Đang quét hệ thống...", "Scanning system...")
                             : (selectedBytes > 0
                                ? SystemCleanerManager.formatBytes(selectedBytes)
                                : (cleanerManager.totalJunkBytes > 0
                                   ? tr("Chưa chọn mục nào", "No items selected")
                                   : tr("Hệ thống sạch sẽ", "System is Clean"))))
                            .font(.system(size: FS.value, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)

                        Text(cleanerManager.isScanningJunk
                             ? tr("Đang kiểm tra Caches, Logs & Trash...", "Checking Caches, Logs & Trash...")
                             : (selectedBytes > 0
                                ? tr("Dung lượng đã chọn để dọn (an toàn)", "Selected junk ready to clean safely")
                                : tr("Chọn các mục bên dưới để giải phóng bộ nhớ", "Select categories below to free disk space")))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if cleanerManager.isScanningJunk || cleanerManager.isCleaningJunk {
                        ProgressView().controlSize(.small)
                    }
                }

                // Action Buttons (with inline confirmation for destructive clean)
                if confirmCleanJunk && canClean {
                    HStack(spacing: 8) {
                        Button {
                            confirmCleanJunk = false
                            cleanerManager.cleanSelectedJunk()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .accessibilityHidden(true)
                                Text(tr("Xác nhận dọn (\(SystemCleanerManager.formatBytes(selectedBytes)))", "Confirm Clean (\(SystemCleanerManager.formatBytes(selectedBytes)))"))
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.bad))
                            .foregroundStyle(Color.white)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            confirmCleanJunk = false
                        } label: {
                            Text(tr("Hủy", "Cancel"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 28)
                                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                                .foregroundStyle(.primary)
                                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    HStack(spacing: 8) {
                        Button {
                            confirmCleanJunk = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .accessibilityHidden(true)
                                Text(cleanerManager.isCleaningJunk ? tr("Đang dọn sạch...", "Cleaning...") : tr("Dọn mục đã chọn", "Clean Selected"))
                                    .font(.system(size: FS.caption, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(canClean ? Color.accentColor : Color.secondary.opacity(0.25)))
                            .foregroundStyle(canClean ? Color.white : Color.secondary)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!canClean)

                        Button {
                            confirmCleanJunk = false
                            cleanerManager.scanJunk()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .accessibilityHidden(true)
                                Text(tr("Quét lại", "Rescan"))
                                    .font(.system(size: FS.caption, weight: .semibold))
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.07)))
                            .foregroundStyle(.primary)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(cleanerManager.isScanningJunk || cleanerManager.isCleaningJunk)
                    }
                }
            }
            .padding(10)
            .cardBackground()

            // Success feedback message
            if let msg = cleanerManager.cleanedMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Tone.good)
                        .font(.system(size: FS.label))
                        .accessibilityHidden(true)
                    Text(msg)
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(Tone.good)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.good.opacity(0.12)))
                .transition(.opacity)
            }

            // Categories Checklist
            VStack(spacing: 6) {
                ForEach(cleanerManager.junkCategories) { cat in
                    junkCategoryCard(cat: cat)
                }
            }
        }
    }

    private func junkCategoryCard(cat: JunkCategoryItem) -> some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(cat.iconColor.opacity(0.15))
                    .frame(width: 28, height: 28)

                Image(systemName: cat.icon)
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(cat.iconColor)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(cat.localizedTitle)
                    .font(.system(size: FS.label, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(cat.localizedSubtitle)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(cat.sizeFormatted)
                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(cat.sizeBytes > 0 ? Color.primary : Color.secondary)

            Toggle(cat.localizedTitle, isOn: Binding<Bool>(
                get: {
                    cleanerManager.junkCategories.first(where: { $0.id == cat.id })?.isSelected ?? false
                },
                set: { newVal in
                    confirmCleanJunk = false
                    if let idx = cleanerManager.junkCategories.firstIndex(where: { $0.id == cat.id }) {
                        cleanerManager.junkCategories[idx].isSelected = newVal
                    }
                }
            ))
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .labelsHidden()
            .disabled(cat.sizeBytes == 0)
        }
        .padding(8)
        .cardBackground()
    }

    // MARK: - SECTION 1: APP UNINSTALLER

    private var appUninstallerSection: some View {
        VStack(spacing: 8) {
            // Search & Scan Bar
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)

                    TextField(tr("Tìm ứng dụng cần gỡ...", "Search apps to uninstall..."), text: Binding<String>(
                        get: { cleanerManager.appSearchQuery },
                        set: { cleanerManager.appSearchQuery = $0 }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: FS.label))

                    if !cleanerManager.appSearchQuery.isEmpty {
                        Button {
                            cleanerManager.appSearchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: FS.body))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                                .accessibilityHidden(true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Xóa từ khóa tìm kiếm", "Clear search query"))
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, cleanerManager.appSearchQuery.isEmpty ? 8 : 2)
                .frame(minHeight: 28)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))

                Button {
                    cleanerManager.scanInstalledApps()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: FS.label, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                        .contentShape(Rectangle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .help(tr("Quét lại danh sách ứng dụng", "Rescan application list"))
                .accessibilityLabel(tr("Quét lại ứng dụng", "Rescan applications"))
            }

            // Uninstall Result Alert (uses explicit uninstallDidWarn flag)
            if let msg = cleanerManager.uninstallMessage {
                let isWarning = cleanerManager.uninstallDidWarn
                HStack(spacing: 6) {
                    Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(isWarning ? Tone.warn : Tone.good)
                        .font(.system(size: FS.label))
                        .accessibilityHidden(true)
                    Text(msg)
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(isWarning ? Tone.warn : Tone.good)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill((isWarning ? Tone.warn : Tone.good).opacity(0.12)))
            }

            // Selected App Leftovers Inspector
            if let selected = cleanerManager.selectedApp {
                selectedAppDetailCard(app: selected)
            } else {
                let filtered = cleanerManager.installedApps.filter {
                    cleanerManager.appSearchQuery.isEmpty ||
                    $0.name.localizedCaseInsensitiveContains(cleanerManager.appSearchQuery) ||
                    $0.bundleID.localizedCaseInsensitiveContains(cleanerManager.appSearchQuery)
                }

                if cleanerManager.isScanningApps {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(tr("Đang quét ứng dụng trong /Applications...", "Scanning apps in /Applications..."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                } else if filtered.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "app.dashed")
                            .font(.system(size: FS.display))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Không tìm thấy ứng dụng nào.", "No applications found."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                } else {
                    LazyVStack(spacing: 5) {
                        HStack {
                            Text(tr("\(filtered.count) ứng dụng", "\(filtered.count) applications"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(tr("Bấm để xem & gỡ file rác", "Click to inspect & clean leftovers"))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 4)

                        ForEach(filtered) { app in
                            appRowCard(app: app)
                        }
                    }
                }
            }
        }
    }

    private func appRowCard(app: InstalledAppItem) -> some View {
        Button {
            confirmUninstallAppID = nil
            cleanerManager.inspectAppLeftovers(for: app)
        } label: {
            HStack(spacing: 8) {
                Image(nsImage: app.icon)
                    .resizable()
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(app.bundleID)
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(SystemCleanerManager.formatBytes(app.appSizeBytes))
                    .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Image(systemName: "chevron.right")
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(7)
            .frame(minHeight: 38)
            .contentShape(RoundedRectangle(cornerRadius: Rad.md, style: .continuous))
            .cardBackground()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(app.name), \(SystemCleanerManager.formatBytes(app.appSizeBytes))")
    }

    private func selectedAppDetailCard(app: InstalledAppItem) -> some View {
        let isConfirming = confirmUninstallAppID == app.id

        return VStack(spacing: 8) {
            // Header with back/close button
            HStack(spacing: 8) {
                Image(nsImage: app.icon)
                    .resizable()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                        .font(.system(size: FS.body, weight: .semibold))
                        .lineLimit(1)
                    Text(app.bundleID)
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    confirmUninstallAppID = nil
                    cleanerManager.selectedApp = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: FS.value))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .help(tr("Quay lại danh sách", "Back to list"))
                .accessibilityLabel(tr("Đóng chi tiết ứng dụng", "Close app details"))
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.04)))

            // Leftovers list
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(tr("Các tệp sẽ chuyển vào Thùng rác:", "Files to move to Trash:"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(tr("Tổng: \(app.totalSizeFormatted)", "Total: \(app.totalSizeFormatted)"))
                        .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.accentColor)
                }

                // 1. App binary itself
                HStack(spacing: 6) {
                    Image(systemName: "app.fill")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text(tr("Gói ứng dụng (.app)", "App bundle (.app)"))
                        .font(.system(size: FS.caption, weight: .medium))
                    Spacer()
                    Text(SystemCleanerManager.formatBytes(app.appSizeBytes))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.03)))

                // 2. Leftovers (ID-based safe binding)
                if app.isInspectingLeftovers {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(tr("Đang dò tìm file rác (Caches, Application Support...)...", "Searching for leftover files (Caches, Support...)..."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }
                    .padding(6)
                } else if app.leftovers.isEmpty {
                    Text(tr("Không tìm thấy file rác ngoài thư mục .app.", "No leftover files found outside .app bundle."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .padding(4)
                } else {
                    ForEach(app.leftovers) { item in
                        HStack(spacing: 6) {
                            Toggle(item.url.lastPathComponent, isOn: Binding<Bool>(
                                get: {
                                    cleanerManager.selectedApp?.leftovers.first(where: { $0.id == item.id })?.isSelected ?? true
                                },
                                set: { val in
                                    if let idx = cleanerManager.selectedApp?.leftovers.firstIndex(where: { $0.id == item.id }) {
                                        cleanerManager.selectedApp?.leftovers[idx].isSelected = val
                                    }
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .labelsHidden()

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.localizedCategoryName)
                                    .font(.system(size: FS.caption, weight: .semibold))
                                Text(item.url.lastPathComponent)
                                    .font(.system(size: FS.caption))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Text(item.sizeFormatted)
                                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.025)))
                    }
                }
            }

            // Uninstall Action Button (Two-step inline confirmation per Apple HIG)
            if isConfirming {
                HStack(spacing: 8) {
                    Button {
                        confirmUninstallAppID = nil
                        cleanerManager.uninstallSelectedApp()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "trash.fill")
                                .font(.system(size: FS.caption, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(tr("Xác nhận chuyển vào Thùng rác", "Confirm Move to Trash"))
                                .font(.system(size: FS.caption, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.bad))
                        .foregroundStyle(Color.white)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        confirmUninstallAppID = nil
                    } label: {
                        Text(tr("Hủy", "Cancel"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 30)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.primary)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button {
                    confirmUninstallAppID = app.id
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .font(.system(size: FS.caption, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(cleanerManager.isUninstalling
                             ? tr("Đang gỡ sạch...", "Uninstalling...")
                             : tr("Gỡ bỏ hoàn toàn (\(app.totalSizeFormatted))", "Uninstall Completely (\(app.totalSizeFormatted))"))
                            .font(.system(size: FS.caption, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.bad.opacity(0.14)))
                    .overlay(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).stroke(Tone.bad.opacity(0.35), lineWidth: 1))
                    .foregroundStyle(Tone.bad)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(cleanerManager.isUninstalling || app.isInspectingLeftovers)
            }
        }
        .padding(10)
        .cardBackground()
    }

    // MARK: - SECTION 2: LARGE & OLD FILES

    private var largeFilesSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 5) {
                Text(tr("Ngưỡng:", "Threshold:"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)

                ForEach([100, 200, 500, 1000], id: \.self) { mb in
                    let selected = cleanerManager.largeFileThresholdMB == mb
                    Button {
                        confirmTrashFileID = nil
                        cleanerManager.largeFileThresholdMB = mb
                        cleanerManager.scanLargeFiles()
                    } label: {
                        Text(mb >= 1000 ? "≥ 1GB" : "≥ \(mb)MB")
                            .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                            .padding(.horizontal, 7)
                            .frame(minHeight: 28)
                            .background(
                                Capsule()
                                    .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }

                Spacer()

                Button {
                    confirmTrashFileID = nil
                    cleanerManager.scanLargeFiles()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: FS.label, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                        .contentShape(Rectangle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .help(tr("Quét lại tệp lớn", "Rescan large files"))
                .accessibilityLabel(tr("Quét lại tệp lớn", "Rescan large files"))
            }
            .padding(.horizontal, 2)

            if let msg = cleanerManager.largeFileMessage {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .font(.system(size: FS.label))
                        .accessibilityHidden(true)
                    Text(msg)
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor.opacity(0.10)))
            }

            if cleanerManager.isScanningLargeFiles {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(tr("Đang quét tệp lớn trong Downloads, Movies, Documents...", "Scanning large files in Downloads, Movies, Documents..."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
            } else if cleanerManager.largeFiles.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: FS.display))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(tr("Không có tệp nào lớn hơn \(cleanerManager.largeFileThresholdMB)MB.", "No files larger than \(cleanerManager.largeFileThresholdMB)MB found."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }
                .padding(20)
            } else {
                LazyVStack(spacing: 5) {
                    ForEach(cleanerManager.largeFiles) { file in
                        largeFileRow(file: file)
                    }
                }
            }
        }
    }

    private func largeFileRow(file: LargeFileItem) -> some View {
        let isConfirming = confirmTrashFileID == file.id

        return HStack(spacing: 8) {
            Image(nsImage: file.icon)
                .resizable()
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(file.name)
                    .font(.system(size: FS.label, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(file.kind) • \(file.relativeDateFormatted)")
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(file.sizeFormatted)
                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.accentColor)

            // Reveal in Finder button (>= 28pt hit target)
            Button {
                cleanerManager.revealInFinder(file.url)
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: FS.label))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
                    .contentShape(Rectangle())
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(tr("Mở trong Finder", "Reveal in Finder"))
            .accessibilityLabel(tr("Mở \(file.name) trong Finder", "Reveal \(file.name) in Finder"))

            // Move to Trash button (two-click confirm, >= 28pt hit target)
            Button {
                if isConfirming {
                    confirmTrashFileID = nil
                    cleanerManager.trashLargeFile(file)
                } else {
                    confirmTrashFileID = file.id
                }
            } label: {
                Group {
                    if isConfirming {
                        Text(tr("Xóa?", "Trash?"))
                            .font(.system(size: FS.caption, weight: .bold))
                            .padding(.horizontal, 6)
                            .frame(minWidth: 28, minHeight: 28)
                            .background(Capsule().fill(Tone.bad))
                            .foregroundStyle(Color.white)
                    } else {
                        Image(systemName: "trash")
                            .font(.system(size: FS.label))
                            .foregroundStyle(Tone.bad)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Tone.bad.opacity(0.10)))
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isConfirming ? tr("Bấm lần nữa để chuyển vào Thùng rác", "Click again to move to Trash") : tr("Chuyển vào Thùng rác", "Move to Trash"))
            .accessibilityLabel(tr("Chuyển \(file.name) vào Thùng rác", "Move \(file.name) to Trash"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .cardBackground()
    }
}
