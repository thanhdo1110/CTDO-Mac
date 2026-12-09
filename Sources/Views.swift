// SPDX-License-Identifier: GPL-3.0-only
// HyperMac — Copyright (C) 2026 Nguyễn Khắc Đại

import SwiftUI

// MARK: - Main MenuBar View (Decomposed, Zero Root Churn)

/* Hallmark · pre-emit critique: P5 H5 E5 S5 R5 V5 */
public struct MainView: View {
    @ObservedObject var displayManager: DisplayManager
    @ObservedObject private var updateManager = UpdateManager.shared
    @ObservedObject private var languageManager = LanguageManager.shared
    @ObservedObject private var activationManager = ActivationManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(displayManager: DisplayManager) {
        self.displayManager = displayManager
    }

    public var body: some View {
        let modalVisible = updateManager.showUpdateModal || updateManager.showDonateModal || !activationManager.isActivated

        return ZStack {
            VStack(spacing: 0) {
                ModernHeaderBar(
                    onSelectThermal: {
                        displayManager.selectedMainTab = 1
                        ThermalManager.shared.selectedSection = 1
                    }
                )

                TopTabBar(selectedTab: Binding<Int>(
                    get: { displayManager.selectedMainTab },
                    set: { displayManager.selectedMainTab = $0 }
                ))

                Divider().padding(.horizontal, 12)

                Group {
                    switch displayManager.selectedMainTab {
                    case 0:
                        DisplaysTabView(displayManager: displayManager)
                    case 1:
                        HardwareCareTabView()
                    case 2:
                        ShortcutsTabView(displayManager: displayManager)
                    case 3:
                        CleanerTabView(cleanerManager: SystemCleanerManager.shared)
                    default:
                        DisplaysTabView(displayManager: displayManager)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().padding(.horizontal, 12)

                FooterView(updateManager: updateManager)
            }
            .id(languageManager.currentLanguage)

            if updateManager.showUpdateModal {
                UpdateModalView(updateManager: updateManager)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if updateManager.showDonateModal {
                DonateModalView(updateManager: updateManager)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if !activationManager.isActivated {
                ActivationModalView(activationManager: activationManager)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.84), value: modalVisible)
        .frame(width: AppDelegate.popoverWidth, height: AppDelegate.popoverHeight)
        .alert(isPresented: Binding<Bool>(
            get: { displayManager.showAlert },
            set: { displayManager.showAlert = $0 }
        )) {
            Alert(
                title: Text(tr("Thông báo", "Notice")),
                message: Text(displayManager.alertMessage ?? ""),
                dismissButton: .default(Text(tr("Đã hiểu", "OK")))
            )
        }
    }
}

// MARK: - Modern Compact Header Bar (Isolated Live Chips)

struct ModernHeaderBar: View {
    @ObservedObject private var updateManager = UpdateManager.shared
    @ObservedObject private var languageManager = LanguageManager.shared
    var onSelectThermal: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            // CTDO Logo & Title
            HStack(spacing: 6) {
                Button {
                    updateManager.showDonateModal = true
                } label: {
                    HStack(spacing: 6) {
                        if let logo = BrandAssets.appLogo {
                            Image(nsImage: logo)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 22)
                                .accessibilityHidden(true)
                        } else {
                            Image(systemName: "command.circle.fill")
                                .font(.system(size: FS.value, weight: .bold))
                                .foregroundStyle(BrandAssets.brandGradient)
                                .accessibilityHidden(true)
                        }

                        Text(BrandAssets.appName)
                            .font(.system(size: FS.subhead, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(2)
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tr("CTDO — CTDOTEAM · Dev by dothanh1110 (Bấm xem thông tin)", "CTDO — CTDOTEAM · Dev by dothanh1110 (Click for info)"))
                .accessibilityLabel(tr("Thông tin ứng dụng CTDO", "About CTDO"))

                Button {
                    updateManager.showDonateModal = true
                } label: {
                    Text("v\(UpdateManager.currentVersion)")
                        .font(.system(size: FS.caption, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(BrandAssets.brandCyan.opacity(0.14)))
                        .foregroundStyle(BrandAssets.brandCyan)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tr("CTDO v\(UpdateManager.currentVersion) • CTDOTEAM", "CTDO v\(UpdateManager.currentVersion) • CTDOTEAM"))
                .accessibilityLabel(tr("Phiên bản CTDO \(UpdateManager.currentVersion)", "CTDO version \(UpdateManager.currentVersion)"))

                // Instant Trilingual Switcher (VI ➔ EN ➔ 中文) — never dismisses popover
                Button {
                    languageManager.toggleLanguage()
                } label: {
                    Text(languageManager.currentLanguage.shortLabel)
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.85))
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help(tr(
                    "Đổi ngôn ngữ (VI ➔ EN ➔ 中文)",
                    "Switch language (EN ➔ 中文 ➔ VI)",
                    "切换界面语言 (中文 ➔ VI ➔ EN)"
                ))
                .accessibilityLabel(tr("Đổi ngôn ngữ giao diện", "Switch interface language", "切换界面语言"))
            }

            Spacer(minLength: 4)

            HeaderThermalChipView(onSelectThermal: onSelectThermal)
            HeaderBatteryStatusChipView()

            // Quit Button (>= 28pt target)
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: FS.label, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
                    .contentShape(Circle())
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .help(tr("Thoát CTDO", "Quit CTDO"))
            .accessibilityLabel(tr("Thoát CTDO", "Quit CTDO"))
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

private struct HeaderThermalChipView: View {
    @ObservedObject private var thermalManager = ThermalManager.shared
    var onSelectThermal: (() -> Void)?

    private var headerTempColor: Color {
        switch thermalManager.thermalLevel {
        case .cool: return Tone.good
        case .warm: return Tone.warn
        case .hot:  return Tone.bad
        }
    }

    var body: some View {
        if thermalManager.cpuAvgTemp > 0 {
            Button {
                onSelectThermal?()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(headerTempColor)
                        .accessibilityHidden(true)
                    Text(String(format: "%.0f°C", thermalManager.displayTemp))
                        .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 7)
                .frame(minHeight: 28)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(FanManager.shared.isAvailable
                  ? tr("CPU trung bình: \(String(format: "%.1f°C", thermalManager.displayTemp)) • Nhân nóng nhất: \(String(format: "%.1f°C", thermalManager.cpuPeakTemp)). Bấm để mở nhiệt độ & quạt",
                       "CPU avg: \(String(format: "%.1f°C", thermalManager.displayTemp)) • Peak core: \(String(format: "%.1f°C", thermalManager.cpuPeakTemp)). Click for thermals & fans")
                  : tr("CPU trung bình: \(String(format: "%.1f°C", thermalManager.displayTemp)) • Nhân nóng nhất: \(String(format: "%.1f°C", thermalManager.cpuPeakTemp)). Bấm để xem cảm biến nhiệt",
                       "CPU avg: \(String(format: "%.1f°C", thermalManager.displayTemp)) • Peak core: \(String(format: "%.1f°C", thermalManager.cpuPeakTemp)). Click for thermal sensors"))
            .accessibilityLabel(tr("Nhiệt độ CPU \(Int(thermalManager.displayTemp.rounded())) độ C", "CPU temperature \(Int(thermalManager.displayTemp.rounded())) degrees Celsius"))
        }
    }
}

private struct HeaderBatteryStatusChipView: View {
    @ObservedObject private var batteryManager = BatteryManager.shared

    private var statusColor: Color {
        if !batteryManager.hasBattery { return .secondary }
        if batteryManager.isProtectionEnabled && batteryManager.isBypassActive && batteryManager.isPluggedIn {
            return .accentColor
        } else if batteryManager.isCharging || (batteryManager.isPluggedIn && batteryManager.wattage > 0.05 && batteryManager.amperage > 0) {
            return Tone.good
        } else if batteryManager.isPluggedIn {
            return .secondary
        } else {
            return batteryManager.currentLevel <= 20 ? Tone.bad : .secondary
        }
    }

    private var statusIcon: String {
        if !batteryManager.hasBattery { return "powerplug.fill" }
        if batteryManager.isProtectionEnabled && batteryManager.isBypassActive && batteryManager.isPluggedIn {
            return "lock.shield.fill"
        } else if batteryManager.isCharging || (batteryManager.isPluggedIn && batteryManager.wattage > 0.05 && batteryManager.amperage > 0) {
            return "bolt.fill"
        } else if batteryManager.isPluggedIn {
            return "powerplug.fill"
        } else {
            return "battery.50"
        }
    }

    private var statusText: String {
        if !batteryManager.hasBattery { return "AC" }
        return "\(batteryManager.currentLevel)%"
    }

    var body: some View {
        HStack(spacing: 3.5) {
            Image(systemName: statusIcon)
                .font(.system(size: FS.caption, weight: .semibold))
                .foregroundStyle(statusColor)
                .accessibilityHidden(true)
            Text(statusText)
                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .frame(minHeight: 28)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(batteryManager.hasBattery
                            ? tr("Pin \(batteryManager.currentLevel) phần trăm", "Battery \(batteryManager.currentLevel) percent")
                            : tr("Nguồn điện trực tiếp AC", "Direct AC Power"))
    }
}

// MARK: - Top Tab Navigation Bar

struct TopTabBar: View {
    @Binding var selectedTab: Int

    var body: some View {
        HStack(spacing: 3) {
            tabButton(index: 0, title: tr("Màn hình", "Displays"), icon: "display")
            tabButton(index: 1, title: tr("Phần cứng", "Hardware"), icon: "bolt.batteryblock")
            tabButton(index: 2, title: tr("Phím tắt", "Shortcuts"), icon: "keyboard")
            tabButton(index: 3, title: tr("Dọn dẹp", "Cleaner"), icon: "sparkles")
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.05)))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func tabButton(index: Int, title: String, icon: String) -> some View {
        let active = selectedTab == index
        return Button {
            selectedTab = index
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: FS.caption, weight: .semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: FS.caption, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(active ? Color.accentColor : Color.clear)
            )
            .foregroundStyle(active ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - TAB 0: Displays View

struct DisplaysTabView: View {
    @ObservedObject var displayManager: DisplayManager

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    PermissionsCardView(permissionsManager: PermissionsManager.shared)

                    VirtualDisplayCardView()

                    // F1/F2 cursor-based brightness setting
                    HStack(spacing: 8) {
                        Image(systemName: "keyboard")
                            .font(.system(size: FS.body))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(tr("F1 / F2 chỉnh màn hình theo con trỏ chuột", "F1 / F2 controls brightness at mouse cursor"))
                                .font(.system(size: FS.label, weight: .semibold))
                            Text(tr("Bật để chỉnh màn ngoài theo chuột; Tắt để dùng mặc định macOS", "On: adjust display under cursor; Off: revert to native macOS"))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 4)

                        Toggle(tr("F1/F2 theo chuột", "F1/F2 at cursor"), isOn: Binding<Bool>(
                            get: { displayManager.isCursorBased },
                            set: { displayManager.isCursorBased = $0 }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .cardBackground()

                    // Display List
                    VStack(spacing: 8) {
                        if displayManager.monitors.isEmpty {
                            EmptyStateView()
                        } else {
                            ForEach(displayManager.monitors) { monitor in
                                DisplayCardView(
                                    monitor: monitor,
                                    displayManager: displayManager,
                                    isSelected: displayManager.selectedID == monitor.id
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }

            QuickActionsBar(displayManager: displayManager)
        }
    }
}

// MARK: - Virtual Display (Dummy Screen) Card View

struct VirtualDisplayCardView: View {
    @ObservedObject var virtualDisplayManager: VirtualDisplayManager = VirtualDisplayManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                        .fill(virtualDisplayManager.isVirtualDisplayActive ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06))
                        .frame(width: 28, height: 28)

                    Image(systemName: "display.2")
                        .font(.system(size: FS.title, weight: .semibold))
                        .foregroundStyle(virtualDisplayManager.isVirtualDisplayActive ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(tr("Màn hình ảo (Dummy)", "Virtual Display"))
                            .font(.system(size: FS.body, weight: .semibold))
                            .lineLimit(1)

                        if virtualDisplayManager.isVirtualDisplayActive {
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(Color.accentColor)
                                    .frame(width: 5, height: 5)
                                Text("\(virtualDisplayManager.currentResolution.width)×\(virtualDisplayManager.currentResolution.height)")
                                    .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                            .foregroundStyle(Color.accentColor)
                        }
                    }

                    Text(virtualDisplayManager.isVirtualDisplayActive
                         ? tr("Đang phát ảo · Tăng tốc GPU cho Parsec / TeamViewer", "Virtual screen active · GPU accelerated for Parsec / TeamViewer")
                         : tr("Tạo màn hình ảo cho máy gập hoặc Mac headless", "Create dummy display for clamshell or headless Mac"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Button {
                    if reduceMotion {
                        virtualDisplayManager.isCardExpanded.toggle()
                    } else {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            virtualDisplayManager.isCardExpanded.toggle()
                        }
                    }
                } label: {
                    Image(systemName: virtualDisplayManager.isCardExpanded ? "chevron.up" : "gearshape")
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(virtualDisplayManager.isCardExpanded ? Color.accentColor : Color.secondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.primary.opacity(0.05)))
                        .contentShape(Circle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .help(virtualDisplayManager.isCardExpanded ? tr("Thu gọn tùy chọn", "Collapse options") : tr("Tùy chỉnh độ phân giải, HiDPI, Bảo mật", "Customize resolution, HiDPI, Privacy"))
                .accessibilityLabel(tr("Tùy chỉnh màn hình ảo", "Configure virtual display"))

                Toggle(tr("Bật màn hình ảo", "Enable virtual display"), isOn: Binding<Bool>(
                    get: { virtualDisplayManager.isVirtualDisplayActive },
                    set: { _ in
                        if reduceMotion {
                            virtualDisplayManager.toggleVirtualDisplay()
                        } else {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                virtualDisplayManager.toggleVirtualDisplay()
                            }
                        }
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if virtualDisplayManager.isCardExpanded || virtualDisplayManager.isVirtualDisplayActive {
                VStack(spacing: 8) {
                    Divider().opacity(0.4)

                    HStack {
                        Text(tr("ĐỘ PHÂN GIẢI MÀN HÌNH ẢO", "VIRTUAL DISPLAY RESOLUTION"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(virtualDisplayManager.currentResolution.width)×\(virtualDisplayManager.currentResolution.height) @ \(Int(virtualDisplayManager.currentResolution.refreshRate))Hz")
                            .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.accentColor)
                    }

                    resolutionGrid

                    if virtualDisplayManager.currentResolution.isUltrawide {
                        Text(tr("Mirror: trong Cài đặt hệ thống → Màn hình, chọn Tối ưu hóa cho CTDO Virtual Display.",
                                "Mirroring: in System Settings → Displays, choose Optimize for CTDO Virtual Display."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !virtualDisplayManager.isVirtualDisplayActive {
                        Text(virtualDisplayManager.statusMessage)
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    quickOptionsRow
                }
            }
        }
        .padding(10)
        .cardBackground()
    }

    private var resolutionGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
            ForEach(Array(virtualDisplayManager.resolutions.enumerated()), id: \.offset) { index, res in
                let selected = virtualDisplayManager.selectedResolutionIndex == index
                Button {
                    virtualDisplayManager.selectedResolutionIndex = index
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.45))
                            .accessibilityHidden(true)

                        Text(res.isUltrawide ? "\(res.width) × \(res.height) UW" : res.name)
                            .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 7)
                    .frame(minHeight: 28)
                    .background(
                        RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                            .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                            .stroke(selected ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("\(res.name) · \(Int(res.refreshRate)) Hz")
                .accessibilityLabel("\(res.name), \(Int(res.refreshRate)) Hz")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var quickOptionsRow: some View {
        HStack(spacing: 6) {
            Button {
                virtualDisplayManager.isHiDPIEnabled.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: virtualDisplayManager.isHiDPIEnabled ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(virtualDisplayManager.isHiDPIEnabled ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                    Text("Retina (HiDPI)")
                        .font(.system(size: FS.caption, weight: .medium))
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 28)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.05)))
                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(tr("HiDPI giúp hiển thị văn bản và icon sắc nét chuẩn Retina", "HiDPI renders razor-sharp Retina text and icons"))

            Spacer()

            let canBlackout = virtualDisplayManager.isVirtualDisplayActive || virtualDisplayManager.isBlackoutPrimaryActive
            Button {
                virtualDisplayManager.toggleBlackoutPrimaryScreen()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: virtualDisplayManager.isBlackoutPrimaryActive ? "eye.slash.fill" : "eye.slash")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(virtualDisplayManager.isBlackoutPrimaryActive ? Tone.warn : Color.secondary)
                        .accessibilityHidden(true)
                    Text(virtualDisplayManager.isBlackoutPrimaryActive
                         ? tr("Đang tắt màn thật", "Primary Off")
                         : tr("Tắt tối màn thật", "Blackout Primary"))
                        .font(.system(size: FS.caption, weight: .medium))
                        .foregroundStyle(virtualDisplayManager.isBlackoutPrimaryActive ? Tone.warn : (canBlackout ? Color.primary : Color.secondary))
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 28)
                .background(
                    RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                        .fill(virtualDisplayManager.isBlackoutPrimaryActive ? Tone.warn.opacity(0.12) : Color.primary.opacity(0.05))
                )
                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!canBlackout)
            .opacity(canBlackout ? 1.0 : 0.55)
            .help(canBlackout
                  ? tr("Tắt tối đen màn hình thật chống nhìn trộm khi điều khiển từ xa (Parsec / TeamViewer)", "Black out primary screen for remote privacy")
                  : tr("Hãy bật Màn hình ảo trước để tránh mất màn hình chính", "Enable Virtual Display first so you don't lose your only screen"))
        }
        .padding(.top, 2)
    }
}

// MARK: - Display Card View

struct DisplayCardView: View {
    var monitor: DisplayInfo
    @ObservedObject var displayManager: DisplayManager
    var isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: monitor.isBuiltIn ? "laptopcomputer" : "display")
                    .font(.system(size: FS.body, weight: .semibold))
                    .foregroundStyle(monitor.isConnected ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(monitor.name)
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    Text("\(monitor.resolution) • \(monitor.isBuiltIn ? tr("Màn hình chính", "Built-in Display") : tr("Màn hình ngoài", "External Display"))")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text("\(Int(round(monitor.brightness * 100)))%")
                    .font(.system(size: FS.body, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(monitor.isConnected ? Color.primary : Color.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                displayManager.selectMonitor(monitor)
            }

            if monitor.isConnected {
                Slider(
                    value: Binding<Double>(
                        get: { monitor.brightness },
                        set: { displayManager.setBrightness($0, for: monitor) }
                    ),
                    in: 0...1
                )
                .controlSize(.small)
                .accessibilityLabel(tr("Độ sáng \(monitor.name)", "Brightness for \(monitor.name)"))
                .accessibilityValue("\(Int(round(monitor.brightness * 100)))%")

                DisplayModeControls(displayID: monitor.id, manager: .shared) {
                    let canDisc = displayManager.canDisconnect(monitor)
                    Button {
                        displayManager.toggleConnection(for: monitor)
                    } label: {
                        Text(monitor.isBuiltIn ? tr("Tắt màn", "Turn Off") : tr("Ngắt mềm", "Disconnect"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(canDisc ? Color.secondary : Color.secondary.opacity(0.45))
                            .padding(.horizontal, 6)
                            .frame(minHeight: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canDisc)
                    .help(canDisc
                          ? tr("Ngắt mềm màn hình này (có thể bật lại tức thì)", "Soft-disconnect this display (reversible)")
                          : tr("Không thể tắt màn hình duy nhất đang hoạt động", "Cannot disconnect the only active display"))
                }
            } else {
                HStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Tone.warn)
                            .frame(width: 6, height: 6)
                        Text(tr("Đang ngắt mềm (Đã tắt)", "Disconnected (Turned Off)"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        displayManager.toggleConnection(for: monitor)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "power")
                                .font(.system(size: FS.caption, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(tr("Bật lại", "Turn On"))
                                .font(.system(size: FS.caption, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(Color.white)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(10)
        .cardBackground(highlighted: isSelected)
    }
}

// MARK: - Quick Actions Bar

struct QuickActionsBar: View {
    @ObservedObject var displayManager: DisplayManager

    var body: some View {
        let ext = displayManager.monitors.first(where: { !$0.isBuiltIn })
        let hasDisconnected = displayManager.monitors.contains(where: { !$0.isConnected })

        if ext != nil || hasDisconnected {
            HStack(spacing: 8) {
                if let ext {
                    Button {
                        displayManager.toggleConnection(for: ext)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: ext.isConnected ? "display.slash" : "display")
                                .font(.system(size: FS.caption))
                                .accessibilityHidden(true)
                            Text(ext.isConnected ? tr("Ngắt màn ngoài", "Disconnect External") : tr("Bật màn ngoài", "Connect External"))
                                .font(.system(size: FS.caption, weight: ext.isConnected ? .medium : .semibold))
                        }
                        .padding(.horizontal, 9)
                        .frame(minHeight: 28)
                        .background(
                            RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                                .overlay(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).stroke(Color.primary.opacity(0.10), lineWidth: 1))
                        )
                        .foregroundStyle(ext.isConnected ? Color.primary : Color.accentColor)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if hasDisconnected {
                    Button {
                        displayManager.connectAllDisplays()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: FS.caption))
                                .accessibilityHidden(true)
                            Text(tr("Bật tất cả màn hình", "Turn On All"))
                                .font(.system(size: FS.caption, weight: .semibold))
                        }
                        .padding(.horizontal, 8)
                        .frame(minHeight: 28)
                        .foregroundStyle(Color.accentColor)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }
}

// MARK: - Empty State

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "display.trianglebadge.exclamationmark")
                .font(.system(size: FS.display))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(tr("Không tìm thấy màn hình nào", "No displays detected"))
                .font(.system(size: FS.label))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

// MARK: - TAB 1: Hardware Care, Battery & Thermal View

struct HardwareCareTabView: View {
    @ObservedObject private var thermalManager = ThermalManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                sectionButton(
                    index: 0,
                    title: tr("Pin & Nguồn SMC", "Battery & Power SMC"),
                    icon: "bolt.shield.fill"
                )
                sectionButton(
                    index: 1,
                    title: tr("Nhiệt độ & Quạt", "Thermals & Fans"),
                    icon: "thermometer.sun.fill",
                    badge: thermalManager.cpuAvgTemp > 0 ? String(format: "%.0f°C", thermalManager.displayTemp) : nil
                )
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.05)))
            .padding(.horizontal, 12)
            .padding(.top, 4)

            FileTransferSpeedCard()
                .padding(.horizontal, 12)
                .padding(.top, 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    if thermalManager.selectedSection == 0 {
                        BatteryCardView(
                            batteryManager: BatteryManager.shared,
                            onSelectThermalSection: {
                                if reduceMotion {
                                    thermalManager.selectedSection = 1
                                } else {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                        thermalManager.selectedSection = 1
                                    }
                                }
                            }
                        )
                    } else {
                        ThermalAndFanCardView(
                            thermalManager: thermalManager,
                            systemMonitor: SystemMonitorManager.shared
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }
        }
    }

    private func sectionButton(index: Int, title: String, icon: String, badge: String? = nil) -> some View {
        let active = thermalManager.selectedSection == index
        return Button {
            if reduceMotion {
                thermalManager.selectedSection = index
            } else {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                    thermalManager.selectedSection = index
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: FS.caption, weight: .semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: FS.caption, weight: active ? .semibold : .medium))
                    .lineLimit(1)

                if let badge = badge, !badge.isEmpty {
                    Text(badge)
                        .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(active ? Color.white.opacity(0.25) : Color.primary.opacity(0.08)))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                    .fill(active ? Color.accentColor : Color.clear)
            )
            .foregroundStyle(active ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - File Transfer Speed Card (ổ vật lý + LAN/NAS)

struct FileTransferSpeedCard: View {
    @ObservedObject var diskSpeed: DiskSpeedManager = DiskSpeedManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isActive: Bool {
        diskSpeed.totalReadMBps >= 0.05 || diskSpeed.totalWriteMBps >= 0.05 ||
        diskSpeed.networkReadMBps >= 0.05 || diskSpeed.networkWriteMBps >= 0.05
    }

    private var busiestDisk: DiskSpeedInfo? {
        diskSpeed.disks.filter(\.isActive).max { $0.totalMBps < $1.totalMBps }
    }

    private var transferPath: String? {
        let reader = diskSpeed.disks.filter { $0.readMBps >= 1 }.max { $0.readMBps < $1.readMBps }
        let writer = diskSpeed.disks.filter { $0.writeMBps >= 1 }.max { $0.writeMBps < $1.writeMBps }

        switch (reader, writer) {
        case let (source?, destination?) where source.bsdName != destination.bsdName:
            return "\(source.displayName) → \(destination.displayName)"
        case let (_, destination?):
            return destination.displayName
        case let (source?, nil):
            return "\(tr("Đọc từ", "Reading from")) \(source.displayName)"
        default:
            return busiestDisk?.displayName
        }
    }

    private var networkActive: Bool {
        diskSpeed.networkReadMBps >= 0.05 || diskSpeed.networkWriteMBps >= 0.05
    }

    private var detailText: String? {
        var parts: [String] = []
        if let path = transferPath { parts.append(path) }
        if networkActive, let label = diskSpeed.networkLabel { parts.append("\(label) (NAS)") }
        if let process = diskSpeed.topProcessName {
            parts.append("\(process) \(Self.speedText(max(diskSpeed.topProcessWriteMBps, diskSpeed.topProcessReadMBps)))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var tooltip: String {
        var lines = [tr("Tổng hợp mọi ổ vật lý đang đọc/ghi", "Aggregated active physical drives read/write")]
        for disk in diskSpeed.disks where disk.isActive {
            lines.append("\(disk.displayName): ↓\(Self.speedText(disk.readMBps)) ↑\(Self.speedText(disk.writeMBps))")
        }
        if let label = diskSpeed.networkLabel {
            lines.append("\(label): ↓\(Self.speedText(diskSpeed.networkReadMBps)) ↑\(Self.speedText(diskSpeed.networkWriteMBps))")
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.arrow.down.circle.fill")
                    .font(.system(size: FS.label))
                    .foregroundStyle(diskSpeed.isEnabled && isActive ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)

                Text(diskSpeed.isEnabled ? tr("Chép file", "Transfer") : tr("Đo tốc độ chép file", "Transfer Speed"))
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                if diskSpeed.isEnabled {
                    speedChip(icon: "arrow.down", value: diskSpeed.totalReadMBps, color: .accentColor)
                    speedChip(icon: "arrow.up", value: diskSpeed.totalWriteMBps, color: .secondary)

                    if diskSpeed.networkLabel != nil {
                        Divider().frame(height: 10)
                        speedChip(icon: "network", value: max(diskSpeed.networkReadMBps, diskSpeed.networkWriteMBps), color: .secondary)
                    }
                }

                Toggle(tr("Đo tốc độ chép file", "Measure transfer speed"), isOn: Binding(
                    get: { diskSpeed.isEnabled },
                    set: { diskSpeed.setEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .help(diskSpeed.isEnabled
                      ? tr("Đang đo khi bảng này mở. Tắt để CTDO ngừng quét hoàn toàn.", "Measuring while popover is open. Turn off to stop polling completely.")
                      : tr("Bật để đo tốc độ chép file (ổ cứng, thẻ nhớ, NAS qua LAN).", "Enable to measure disk & LAN/NAS transfer speed."))
            }

            if diskSpeed.isEnabled, let detail = detailText {
                Text(detail)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .cardBackground()
        .help(diskSpeed.isEnabled ? tooltip : tr("Đo tốc độ chép file đang tắt", "File transfer speed monitor is off"))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: detailText)
    }

    private func speedChip(icon: String, value: Double, color: Color) -> some View {
        let active = value >= 0.05
        return HStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: FS.caption, weight: .semibold))
                .accessibilityHidden(true)
            Text(Self.speedText(value))
                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
        }
        .fixedSize()
        .foregroundStyle(active ? color : Color.secondary.opacity(0.7))
    }

    static func speedText(_ mbps: Double) -> String {
        if mbps >= 1024 { return String(format: "%.1f GB/s", mbps / 1024) }
        if mbps >= 10 { return String(format: "%.0f MB/s", mbps) }
        if mbps >= 0.1 { return String(format: "%.1f MB/s", mbps) }
        if mbps >= 0.01 { return String(format: "%.0f KB/s", mbps * 1024) }
        return "0 MB/s"
    }
}

// MARK: - Battery Protection Card View

struct BatteryCardView: View {
    @ObservedObject var batteryManager: BatteryManager
    var onSelectThermalSection: (() -> Void)? = nil

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()

    private static let capacityFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !batteryManager.hasBattery {
                desktopACHeader
                Divider().opacity(0.4)
                ProcessFreezeSubTabView()
            } else {
                batteryHeroSection
                batteryMetricsRow

                if batteryManager.temperature >= batteryManager.tempAlertThreshold {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: FS.body))
                            .foregroundStyle(Tone.bad)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(tr("Cảnh báo: Pin đang ấm (\(String(format: "%.1f°C", batteryManager.temperature)))!", "Warning: Battery is warm (\(String(format: "%.1f°C", batteryManager.temperature)))!"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .foregroundStyle(Tone.bad)
                            Text(tr("Cân nhắc chuyển sang tab 'Đóng băng' để tạm dừng tiến trình nặng hoặc tăng tốc quạt.", "Consider switching to 'Freeze' to pause heavy tasks or boost fan speed."))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                    }
                    .padding(7)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.bad.opacity(0.10)))
                }

                // Sub-Navigation Pills
                HStack(spacing: 3) {
                    subTabButton(index: 0, title: tr("Nguồn SMC", "SMC Power"))
                    subTabButton(index: 1, title: "Sleep Guard")
                    subTabButton(index: 2, title: tr("Đóng băng", "Freeze"))
                    subTabButton(index: 3, title: tr("Hiệu chuẩn", "Calibrate"))
                }
                .padding(2.5)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.05)))

                switch batteryManager.selectedHardwareTab {
                case 0:
                    powerOverviewSubTab
                case 1:
                    sleepGuardSubTab
                case 2:
                    ProcessFreezeSubTabView()
                case 3:
                    autoScheduledCalibrationSubTab
                default:
                    powerOverviewSubTab
                }
            }
        }
        .padding(10)
        .cardBackground()
    }

    private var desktopACHeader: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 36, height: 36)
                Image(systemName: "powerplug.fill")
                    .font(.system(size: FS.value, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Nguồn AC trực tiếp (Máy để bàn)", "Direct AC Power (Desktop Mac)"))
                    .font(.system(size: FS.body, weight: .semibold))
                Text(tr("Máy Mac này không có pin tích hợp. Dùng Đóng băng tiến trình bên dưới để giảm nhiệt CPU.", "This Mac has no internal battery. Use Process Freeze below to reduce CPU heat."))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
    }

    private var batteryHeroSection: some View {
        VStack(spacing: 5) {
            HStack(alignment: .lastTextBaseline) {
                HStack(spacing: 2) {
                    Text("\(batteryManager.currentLevel)")
                        .font(.system(size: FS.hero, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("%")
                        .font(.system(size: FS.body, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if batteryManager.isProtectionEnabled && batteryManager.isBypassActive && batteryManager.isPluggedIn {
                    Text("0.0W (" + tr("Nguồn AC trực tiếp", "Direct AC Power") + ")")
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                } else if batteryManager.isCharging || (batteryManager.isPluggedIn && batteryManager.wattage > 0.05 && batteryManager.amperage > 0) {
                    Text(String(format: "+%.1fW (" + tr("Đang sạc", "Charging") + ")", batteryManager.wattage))
                        .font(.system(size: FS.label, weight: .semibold))
                        .foregroundStyle(Tone.good)
                } else if batteryManager.isPluggedIn {
                    if batteryManager.isFullyCharged || batteryManager.currentLevel >= 100 {
                        Text(tr("Đã sạc đầy 100%", "Fully Charged"))
                            .font(.system(size: FS.label, weight: .semibold))
                            .foregroundStyle(Tone.good)
                    } else if batteryManager.adapterWatts > 0 {
                        Text(String(format: "0.0W (" + tr("Củ sạc %dW", "Charger %dW") + ")", batteryManager.adapterWatts))
                            .font(.system(size: FS.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("0.0W (" + tr("Đã cắm sạc", "Plugged in") + ")")
                            .font(.system(size: FS.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    let mins = batteryManager.timeRemaining
                    let timeStr = mins > 0 ? " • " + tr("Còn ~\(mins / 60)h\(mins % 60)m", "~\(mins / 60)h\(mins % 60)m left") : ""
                    Text(String(format: "-%.1fW%@", batteryManager.wattage, timeStr))
                        .font(.system(size: FS.label, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            GeometryReader { geo in
                let width = geo.size.width
                let levelFraction = min(1.0, max(0.0, Double(batteryManager.currentLevel) / 100.0))
                let limitFraction = min(1.0, max(0.0, Double(batteryManager.chargeLimit) / 100.0))

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: Rad.sm)
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 8)

                    RoundedRectangle(cornerRadius: Rad.sm)
                        .fill(
                            LinearGradient(
                                colors: (batteryManager.isProtectionEnabled && batteryManager.isBypassActive && batteryManager.isPluggedIn)
                                    ? [Color.accentColor, Color.accentColor]
                                    : [Tone.good, Color.accentColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, width * levelFraction), height: 8)

                    if batteryManager.isProtectionEnabled {
                        Rectangle()
                            .fill(Tone.warn)
                            .frame(width: 2.5, height: 12)
                            .offset(x: max(0, width * limitFraction - 1.25), y: 0)
                    }
                }
            }
            .frame(height: 12)
            .accessibilityLabel(tr("Mức pin hiện tại", "Current battery level"))
            .accessibilityValue("\(batteryManager.currentLevel)%")

            if batteryManager.isProtectionEnabled {
                HStack {
                    Spacer()
                    Text(tr("Ngưỡng khóa: \(batteryManager.chargeLimit)%", "Charge limit: \(batteryManager.chargeLimit)%"))
                        .font(.system(size: FS.caption, weight: .medium))
                        .foregroundStyle(Tone.warn)
                }
            }
        }
    }

    private var batteryMetricsRow: some View {
        let capSub: String = {
            if batteryManager.nominalCapacity > 0 && batteryManager.designCapacity > 0 {
                let nom = Self.capacityFormatter.string(from: NSNumber(value: batteryManager.nominalCapacity)) ?? "\(batteryManager.nominalCapacity)"
                let des = Self.capacityFormatter.string(from: NSNumber(value: batteryManager.designCapacity)) ?? "\(batteryManager.designCapacity)"
                return "\(nom)/\(des)"
            }
            return tr("Đang đọc…", "Reading…")
        }()

        return HStack(spacing: 5) {
            metricChip(
                title: tr("Độ khỏe pin", "Cell Health"),
                val: batteryManager.designCapacity > 0 ? String(format: "%.1f%%", batteryManager.exactHealthPercent) : "—",
                sub: capSub
            )
            metricChip(
                title: tr("Chu kỳ sạc", "Cycle Count"),
                val: "\(batteryManager.cycleCount) " + tr("lần", "cycles"),
                sub: tr("Thiết kế: 1000", "Design: 1000")
            )
            Button {
                onSelectThermalSection?()
            } label: {
                metricChip(
                    title: tr("Nhiệt độ pin", "Battery Temp"),
                    val: batteryManager.temperature > 0 ? String(format: "%.1f°C", batteryManager.temperature) : "—",
                    sub: (batteryManager.temperature > 0 ? tempStatusText : tr("Cảm biến", "Sensors")) + " ›",
                    valColor: batteryManager.temperature > 0 ? tempBadgeColor : .secondary
                )
            }
            .buttonStyle(.plain)
            .help(tr("Bấm để mở kiểm soát nhiệt độ & quạt", "Click to open thermals & fans"))

            metricChip(
                title: tr("Củ sạc", "Adapter"),
                val: (batteryManager.isPluggedIn && batteryManager.adapterWatts > 0)
                    ? "\(batteryManager.adapterWatts)W"
                    : (batteryManager.isPluggedIn ? "AC" : tr("Dùng Pin", "Battery")),
                sub: (batteryManager.isPluggedIn && batteryManager.adapterWatts > 0)
                    ? (batteryManager.adapterDescription.isEmpty ? "USB-C PD" : batteryManager.adapterDescription)
                    : (batteryManager.isPluggedIn ? tr("Đã cắm sạc", "Plugged in") : tr("Không cắm sạc", "Unplugged"))
            )
        }
    }

    private func metricChip(title: String, val: String, sub: String, valColor: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: FS.caption, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(val)
                .font(.system(size: FS.body, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(valColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(sub)
                .font(.system(size: FS.caption))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .padding(.horizontal, 4)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.04)))
    }

    private func subTabButton(index: Int, title: String) -> some View {
        let active = batteryManager.selectedHardwareTab == index
        return Button {
            batteryManager.selectedHardwareTab = index
        } label: {
            Text(title)
                .font(.system(size: FS.caption, weight: active ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 28)
                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                        .fill(active ? Color.accentColor : Color.clear)
                )
                .foregroundStyle(active ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // SUB-TAB 0: NGUỒN SMC
    private var powerOverviewSubTab: some View {
        VStack(spacing: 8) {
            if !batteryManager.isHelperInstalled {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.system(size: FS.body))
                        .foregroundStyle(Tone.warn)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        let isOldHelper = batteryManager.helperVersion > 0 && batteryManager.helperVersion < PrivilegedHelper.requiredVersion
                        Text(isOldHelper
                             ? tr("Cần cập nhật Helper SMC v\(PrivilegedHelper.requiredVersion)", "SMC Helper update required (v\(PrivilegedHelper.requiredVersion))")
                             : tr("Chưa cài đặt Helper SMC", "SMC Helper not installed"))
                            .font(.system(size: FS.caption, weight: .semibold))
                        Text(tr("Xác nhận Touch ID / mật khẩu 1 lần để khóa sạc & chỉnh quạt", "One-time Touch ID / password for charge lock & fan control"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Button {
                        batteryManager.installHelper()
                    } label: {
                        HStack(spacing: 4) {
                            if batteryManager.isInstallingHelper { ProgressView().controlSize(.mini) }
                            let isOldHelper = batteryManager.helperVersion > 0 && batteryManager.helperVersion < PrivilegedHelper.requiredVersion
                            Text(batteryManager.isInstallingHelper
                                 ? tr("Đang cài...", "Installing...")
                                 : (isOldHelper ? tr("Cập nhật", "Update") : tr("Cài ngay", "Install")))
                                .font(.system(size: FS.caption, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .frame(minHeight: 28)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.warn.opacity(0.15)))
                        .foregroundStyle(Tone.warn)
                        .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(batteryManager.isInstallingHelper)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.warn.opacity(0.09)))
            }

            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.system(size: FS.label))
                    .foregroundStyle(batteryManager.isProtectionEnabled ? Color.accentColor : Color.secondary)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Khóa sạc ở \(batteryManager.chargeLimit)% (Chạy điện trực tiếp)", "Charge limit at \(batteryManager.chargeLimit)% (Bypass Mode)"))
                        .font(.system(size: FS.label, weight: .semibold))
                    Text(tr("Cắm sạc liên tục giảm chai pin (SMC / PowerUI)", "Plug in continuously with minimal wear"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Toggle(tr("Khóa sạc pin", "Charge limit protection"), isOn: Binding<Bool>(
                    get: { batteryManager.isProtectionEnabled },
                    set: { newVal in
                        if newVal && !batteryManager.isHelperInstalled && batteryManager.chargeLimit < 80 {
                            batteryManager.installHelper { success in
                                if success { batteryManager.isProtectionEnabled = true }
                            }
                        } else {
                            batteryManager.isProtectionEnabled = newVal
                        }
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if batteryManager.isProtectionEnabled {
                HStack(spacing: 6) {
                    Text(tr("Mức khóa:", "Limit:"))
                        .font(.system(size: FS.caption, weight: .medium))
                        .foregroundStyle(.secondary)
                    ForEach([70, 80, 90], id: \.self) { val in
                        let selected = batteryManager.chargeLimit == val
                        Button {
                            if val < 80 && !batteryManager.isHelperInstalled {
                                batteryManager.installHelper { success in
                                    if success { batteryManager.chargeLimit = val }
                                }
                            } else {
                                batteryManager.chargeLimit = val
                            }
                        } label: {
                            Text("\(val)%\(val == 80 ? " (" + tr("Chuẩn", "Std") + ")" : "")")
                                .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                                .padding(.horizontal, 8)
                                .frame(minHeight: 28)
                                .background(Capsule().fill(selected ? Color.accentColor : Color.primary.opacity(0.06)))
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                    Spacer()
                }
            }

            HStack(spacing: 8) {
                Button {
                    batteryManager.isTopUpActive.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: batteryManager.isTopUpActive ? "xmark.circle" : "bolt.fill")
                            .font(.system(size: FS.caption))
                            .accessibilityHidden(true)
                        Text(batteryManager.isTopUpActive
                             ? tr("Hủy sạc 100% (Khóa lại)", "Cancel 100% (Re-lock)")
                             : tr("Sạc đầy 100% tạm thời", "Temporary 100% Top-up"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .frame(minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(batteryManager.isTopUpActive ? Tone.warn.opacity(0.14) : Color.primary.opacity(0.06)))
                    .foregroundStyle(batteryManager.isTopUpActive ? Tone.warn : Color.primary)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)

                Spacer()
                Text(tr("Khi mang máy ra ngoài", "Before traveling"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            toggleRow(
                icon: "thermometer.sun.fill",
                title: tr("Thông báo khi pin nóng > 38°C", "Alert when battery temp > 38°C"),
                isOn: Binding(get: { batteryManager.isTempAlertEnabled }, set: { batteryManager.isTempAlertEnabled = $0 })
            )
            toggleRow(
                icon: "bell.badge.fill",
                title: tr("Cảnh báo chống chai pin (Màn ngoài, pin < 20%)", "Battery health warning (External display, < 20%)"),
                isOn: Binding(get: { batteryManager.isSmartAlertsEnabled }, set: { batteryManager.isSmartAlertsEnabled = $0 })
            )

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb")
                    .font(.system(size: FS.label))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(tr("Lưu ý: Tắt 'Sạc pin tối ưu hoá' trong Cài đặt hệ thống để tránh macOS tự sạc lên 100%.", "Tip: Turn off 'Optimized Battery Charging' in System Settings to prevent macOS overriding the charge limit."))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
    }

    // SUB-TAB 1: SLEEP GUARD
    private var sleepGuardSubTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "moon")
                    .font(.system(size: FS.label))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Bảo vệ Sleep Guard khi gập máy", "Sleep Guard Clamshell Protection"))
                        .font(.system(size: FS.label, weight: .semibold))
                    Text(tr("Chống Dark Wake và hạn chế hao pin trong balo", "Prevents Dark Wake & overnight battery drain"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Toggle(tr("Bật Sleep Guard", "Enable Sleep Guard"), isOn: Binding(
                    get: { batteryManager.isSleepGuardEnabled },
                    set: { batteryManager.isSleepGuardEnabled = $0 }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if batteryManager.isSleepGuardEnabled {
                HStack(spacing: 8) {
                    Image(systemName: "wave.3.forward")
                        .font(.system(size: FS.label))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Tự ngắt Bluetooth khi gập máy", "Auto-disconnect Bluetooth on lid close"))
                            .font(.system(size: FS.label, weight: .semibold))
                        Text(tr("AirPods/chuột không đánh thức máy qua đêm. Tự bật lại khi mở nắp.", "Prevents peripheral wakes overnight. Restores on wake."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Toggle(tr("Ngắt Bluetooth khi ngủ", "Turn off Bluetooth on sleep"), isOn: Binding(
                        get: { batteryManager.sleepGuardTurnOffBluetooth },
                        set: { batteryManager.sleepGuardTurnOffBluetooth = $0 }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                }

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: FS.label))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                        .accessibilityHidden(true)
                    Text(tr("Ngưỡng khóa sạc \(batteryManager.chargeLimit)% được bảo lưu trong lúc ngủ và tái áp dụng ngay khi thức dậy.", "Charge limit (\(batteryManager.chargeLimit)%) is preserved during sleep and reapplied on wake."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !batteryManager.lastSleepReport.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: FS.label))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                            .accessibilityHidden(true)
                        Text(tr("Lần gần nhất: \(batteryManager.lastSleepReport)", "Last report: \(batteryManager.lastSleepReport)"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // SUB-TAB 3: AUTO-SCHEDULED BATTERY CALIBRATION
    private var autoScheduledCalibrationSubTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: FS.body))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Đặt lịch hiệu chuẩn pin định kỳ", "Periodic Battery Calibration Schedule"))
                        .font(.system(size: FS.label, weight: .semibold))
                    Text(tr("Cân bằng điện áp cell & khôi phục thước đo dung lượng", "Balances cell voltage & recalibrates gauge"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Toggle(tr("Tự động đặt lịch hiệu chuẩn", "Auto-schedule calibration"), isOn: Binding(
                    get: { batteryManager.isAutoCalibrationEnabled },
                    set: { batteryManager.isAutoCalibrationEnabled = $0 }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            if batteryManager.isAutoCalibrationEnabled {
                HStack(spacing: 5) {
                    Text(tr("Chu kỳ:", "Interval:"))
                        .font(.system(size: FS.caption, weight: .medium))
                        .foregroundStyle(.secondary)

                    ForEach([30, 45, 60], id: \.self) { days in
                        let selected = batteryManager.calibrationIntervalDays == days
                        Button {
                            batteryManager.calibrationIntervalDays = days
                        } label: {
                            Text(tr("\(days) ngày", "\(days) days") + (days == 30 ? " ★" : ""))
                                .font(.system(size: FS.caption, weight: selected ? .semibold : .medium))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 28)
                                .background(
                                    Capsule().fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }

                    Spacer()
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Lịch tiếp theo:", "Next date:"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(Self.dateFormatter.string(from: batteryManager.nextScheduledCalibrationDate))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .foregroundStyle(.primary)

                        Spacer()

                        Text(tr("Còn \(batteryManager.daysRemainingUntilCalibration) ngày", "\(batteryManager.daysRemainingUntilCalibration) days left"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }

                    HStack {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(tr("Lần gần nhất:", "Last completed:"))
                            .font(.system(size: FS.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(batteryManager.lastCalibrationDate.map { Self.dateFormatter.string(from: $0) } ?? tr("Chưa thực hiện", "Never performed"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }

                    Text(tr("Quy trình: Rút sạc dùng xuống ≤ 20%, sau đó cắm sạc lại để CTDO sạc 100% ➔ giữ ổn định 15p ➔ tự khóa lại \(batteryManager.chargeLimit)%.",
                            "Procedure: Discharge to ≤ 20%, then plug in. CTDO charges to 100% ➔ rests 15m ➔ re-locks to \(batteryManager.chargeLimit)%."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.035)))
            }

            if batteryManager.calibrationState == .idle {
                Button {
                    batteryManager.startCalibration()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: FS.caption))
                            .accessibilityHidden(true)
                        Text(tr("Hiệu chuẩn ngay bây giờ", "Calibrate Now"))
                            .font(.system(size: FS.caption, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor.opacity(0.12)))
                    .foregroundStyle(Color.accentColor)
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(batteryManager.calibrationMessage)
                            .font(.system(size: FS.caption, weight: .semibold))
                            .foregroundStyle(Tone.warn)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                    }
                    .padding(7)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Tone.warn.opacity(0.12)))

                    Button {
                        batteryManager.cancelCalibration()
                    } label: {
                        Text(tr("Hủy hiệu chuẩn (Quay về khóa \(batteryManager.chargeLimit)%)", "Cancel calibration (Revert to \(batteryManager.chargeLimit)% lock)"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.07)))
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: FS.label))
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: FS.label))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    private var tempBadgeColor: Color {
        if batteryManager.temperature < 32.0 { return Tone.good }
        if batteryManager.temperature < 38.0 { return Tone.warn }
        return Tone.bad
    }

    private var tempStatusText: String {
        if batteryManager.temperature < 32.0 { return tr("Mát mẻ", "Cool") }
        if batteryManager.temperature < 38.0 { return tr("Ấm nhẹ", "Warm") }
        return tr("Nóng!", "Hot!")
    }
}

// MARK: - Dedicated Process Freeze Sub-Tab (Isolated Observer)

struct ProcessFreezeSubTabView: View {
    @ObservedObject private var energyManager = ProcessEnergyManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(tr("Tiến trình ngốn CPU & Tỏa nhiệt:", "Heavy CPU & Heat Processes:"))
                    .font(.system(size: FS.caption, weight: .semibold))
                Spacer()
                Button {
                    energyManager.refreshProcesses()
                } label: {
                    HStack(spacing: 4) {
                        if energyManager.isScanning {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: FS.caption))
                                .accessibilityHidden(true)
                        }
                        Text(energyManager.isScanning ? tr("Đang quét...", "Scanning...") : tr("Quét lại", "Refresh"))
                            .font(.system(size: FS.caption, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .frame(minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(energyManager.isScanning)
            }

            if let msg = energyManager.statusMessage {
                Text(msg)
                    .font(.system(size: FS.caption, weight: .medium))
                    .foregroundStyle(Tone.warn)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if energyManager.processes.isEmpty {
                HStack {
                    Spacer()
                    Text(energyManager.isScanning
                         ? tr("Đang quét tiến trình...", "Scanning processes...")
                         : tr("Máy đang mát mẻ, không có tiến trình nền nặng.", "System is running cool, no heavy background processes."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.vertical, 6)
            } else {
                VStack(spacing: 4) {
                    ForEach(energyManager.processes) { p in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(p.isFrozen ? Color.accentColor : (p.cpu > 25.0 ? Tone.bad : Tone.warn))
                                .frame(width: 6, height: 6)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name)
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .lineLimit(1)
                                Text("PID: \(p.pid)")
                                    .font(.system(size: FS.caption))
                                    .foregroundStyle(.tertiary)
                            }

                            Spacer(minLength: 4)

                            if p.isFrozen {
                                Text(tr("ĐÃ ĐÓNG BĂNG", "FROZEN"))
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                            } else {
                                Text(String(format: "%.1f%%", p.cpu))
                                    .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(p.cpu > 25.0 ? Tone.bad : Tone.warn)
                            }

                            Button {
                                if p.isFrozen {
                                    energyManager.resumeProcess(pid: p.pid)
                                } else {
                                    energyManager.freezeProcess(pid: p.pid)
                                }
                            } label: {
                                Text(p.isFrozen ? tr("Rã đông", "Resume") : tr("Đóng băng", "Freeze"))
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .padding(.horizontal, 8)
                                    .frame(minHeight: 28)
                                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(p.isFrozen ? Tone.good.opacity(0.14) : Color.accentColor.opacity(0.14)))
                                    .foregroundStyle(p.isFrozen ? Tone.good : Color.accentColor)
                                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.035)))
                    }
                }
            }

            Text(tr("Đóng băng (SIGSTOP) giữ nguyên cửa sổ & dữ liệu trong RAM nhưng tạm ngừng 100% tiêu thụ CPU và tỏa nhiệt. Tự động rã đông khi thoát CTDO.",
                    "Freezing (SIGSTOP) preserves windows & memory while halting 100% of CPU heat. Automatically resumes when CTDO quits."))
                .font(.system(size: FS.caption))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            if energyManager.processes.isEmpty && !energyManager.isScanning {
                energyManager.refreshProcesses()
            }
        }
    }
}
