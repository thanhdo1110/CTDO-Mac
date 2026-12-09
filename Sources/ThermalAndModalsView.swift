// SPDX-License-Identifier: GPL-3.0-only
// HyperMac — Copyright (C) 2026 Nguyễn Khắc Đại

import SwiftUI
import AppKit

// MARK: - Thermal & Fan Control View

/* Hallmark · pre-emit critique: P5 H5 E5 S5 R5 V5 */
struct ThermalAndFanCardView: View {
    @ObservedObject var thermalManager: ThermalManager
    @ObservedObject var systemMonitor: SystemMonitorManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            deviceHeaderCard
            FanControlCardView(fan: FanManager.shared)
            menuBarMonitorRow
            thermalMatrixGrid
            detailedSensorsAccordion
        }
    }

    // MARK: - 1. Device Header Card

    private var deviceHeaderCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: FS.subhead, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(thermalManager.machineModelName)
                            .font(.system(size: FS.body, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text("SMC + HID")
                            .font(.system(size: FS.caption, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }

                    HStack(spacing: 5) {
                        Circle()
                            .fill(stateColor)
                            .frame(width: 6, height: 6)
                        Text(localizedThermalStateDescription)
                            .font(.system(size: FS.caption, weight: .semibold))
                            .foregroundStyle(stateColor)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    thermalManager.isRefreshing = true
                    thermalManager.refreshMetrics()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        thermalManager.isRefreshing = false
                    }
                } label: {
                    Group {
                        if thermalManager.isRefreshing {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: FS.label, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(thermalManager.isRefreshing)
                .help(tr("Làm mới cảm biến nhiệt ngay lập tức", "Refresh thermal sensors immediately"))
                .accessibilityLabel(tr("Làm mới cảm biến nhiệt", "Refresh thermal sensors"))
            }
        }
        .padding(10)
        .cardBackground()
    }

    // MARK: - 2. Menu Bar Monitor (Temperature, CPU/RAM, Separate GPU Option)

    private var menuBarMonitorRow: some View {
        VStack(spacing: 7) {
            menuBarToggleRow(
                icon: "menubar.dock.rectangle",
                title: tr("Hiện nhiệt độ trên Menu Bar", "Show temperature on Menu Bar"),
                preview: thermalManager.showMenuBarMetrics && thermalManager.displayTemp > 0
                    ? "\(Int(thermalManager.displayTemp.rounded()))°C"
                    : nil,
                isOn: Binding(
                    get: { thermalManager.showMenuBarMetrics },
                    set: { thermalManager.showMenuBarMetrics = $0 }
                )
            )

            Divider().opacity(0.45)

            menuBarToggleRow(
                icon: "cpu",
                title: tr("Hiện % CPU & RAM trên Menu Bar", "Show CPU & RAM % on Menu Bar"),
                preview: systemMonitor.showCPURAMMenuBar
                    ? "CPU \(Int(systemMonitor.cpuUsagePercent.rounded()))% · RAM \(Int(systemMonitor.ramUsagePercent.rounded()))%"
                    : nil,
                isOn: Binding(
                    get: { systemMonitor.showCPURAMMenuBar },
                    set: { systemMonitor.showCPURAMMenuBar = $0 }
                ),
                tooltip: tr("Hiển thị % CPU và % RAM đang dùng lên thanh Menu Bar", "Display live CPU and RAM percentage on the Menu Bar")
            )

            Divider().opacity(0.45)

            menuBarToggleRow(
                icon: "square.3.layers.3d",
                title: tr("Hiện % GPU trên Menu Bar", "Show GPU % on Menu Bar"),
                preview: !systemMonitor.hasGPU
                    ? tr("Không hỗ trợ", "Unsupported")
                    : (systemMonitor.showGPUMenuBar ? "GPU \(Int(systemMonitor.gpuUsagePercent.rounded()))%" : nil),
                isOn: Binding(
                    get: { systemMonitor.showGPUMenuBar && systemMonitor.hasGPU },
                    set: { systemMonitor.showGPUMenuBar = $0 }
                ),
                isDisabled: !systemMonitor.hasGPU,
                isMutedPreview: !systemMonitor.hasGPU,
                tooltip: tr("Tùy chọn riêng để hiển thị % GPU lên Menu Bar", "Separate option to show GPU utilization on Menu Bar")
            )
        }
        .padding(10)
        .cardBackground()
    }

    private func menuBarToggleRow(
        icon: String,
        title: String,
        preview: String?,
        isOn: Binding<Bool>,
        isDisabled: Bool = false,
        isMutedPreview: Bool = false,
        tooltip: String? = nil
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: FS.caption))
                .foregroundStyle(isDisabled ? Tone.muted : Color.accentColor)
                .frame(width: 16)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: FS.caption, weight: .medium))
                    .foregroundStyle(isDisabled ? .tertiary : .primary)
                    .lineLimit(1)

                if let preview {
                    Text(preview)
                        .font(.system(size: FS.caption, weight: isMutedPreview ? .regular : .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isMutedPreview ? Color.secondary.opacity(0.7) : Color.accentColor)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .disabled(isDisabled)
        }
        .help(tooltip ?? "")
    }

    // MARK: - 3. Thermal Matrix (6 Core Metrics)

    private var thermalMatrixGrid: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(tr("Bản đồ nhiệt cảm biến", "Thermal Sensor Matrix"), systemImage: "cpu")
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Text(tr("Cập nhật 2.5s", "2.5s live"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.tertiary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                sensorTile(
                    title: tr("CPU Trung bình", "CPU Average"),
                    temp: thermalManager.cpuAvgTemp,
                    icon: "cpu",
                    sub: tr("Trung bình các nhân", "All Cores Avg")
                )
                sensorTile(
                    title: tr("CPU Nóng nhất", "CPU Peak"),
                    temp: thermalManager.cpuPeakTemp,
                    icon: "flame.fill",
                    sub: tr("Điểm nóng nhất", "Core Hotspot")
                )
                sensorTile(
                    title: tr("GPU Đồ họa", "GPU Core"),
                    temp: thermalManager.gpuAvgTemp,
                    icon: "gamecontroller.fill",
                    sub: tr("Cụm nhân GPU", "GPU Cluster")
                )
                sensorTile(
                    title: tr("Pin Cell", "Battery Pack"),
                    temp: thermalManager.batteryTemp,
                    icon: "battery.100.bolt",
                    sub: tr("Cảm biến pin", "Battery Sensor")
                )
                sensorTile(
                    title: tr("Ổ cứng SSD", "SSD Storage"),
                    temp: thermalManager.ssdTemp,
                    icon: "internaldrive.fill",
                    sub: tr("Bộ nhớ NAND", "NAND Flash")
                )
                sensorTile(
                    title: tr("Bo mạch chủ", "Mainboard"),
                    temp: thermalManager.hotspotTemp,
                    icon: "thermometer.sun.fill",
                    sub: tr("Cảm biến nguồn PMU", "PMU Hotspot")
                )
            }
        }
        .padding(10)
        .cardBackground()
    }

    private func sensorTile(title: String, temp: Double, icon: String, sub: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: FS.body))
                .foregroundStyle(tempColor(temp))
                .frame(width: 18)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: FS.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(temp > 0 ? String(format: "%.1f°C", temp) : "—")
                    .font(.system(size: FS.body, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tempColor(temp))

                Text(sub)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.035)))
    }

    // MARK: - 4. Detailed Sensor Breakdown Accordion

    private var detailedSensorsAccordion: some View {
        VStack(spacing: 4) {
            Button {
                if reduceMotion {
                    thermalManager.isDetailExpanded.toggle()
                } else {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                        thermalManager.isDetailExpanded.toggle()
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)

                    Text(tr("Chi tiết \(thermalManager.detailedSensors.count) cảm biến trên chip", "Detailed \(thermalManager.detailedSensors.count) on-chip sensors"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(systemName: thermalManager.isDetailExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 30)
                .cardBackground()
                .contentShape(RoundedRectangle(cornerRadius: Rad.md, style: .continuous))
            }
            .buttonStyle(.plain)

            if thermalManager.isDetailExpanded {
                LazyVStack(spacing: 3) {
                    ForEach(thermalManager.detailedSensors) { s in
                        HStack {
                            Text(s.displayName)
                                .font(.system(size: FS.caption, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("(\(s.name))")
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(String(format: "%.1f°C", s.temp))
                                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(tempColor(s.temp))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                    }
                }
                .padding(6)
                .cardBackground()
            }
        }
    }

    private func tempColor(_ temp: Double) -> Color {
        guard temp > 0 else { return .secondary }
        if temp < 55.0 { return Tone.good }
        if temp < 75.0 { return Tone.warn }
        return Tone.bad
    }

    private var stateColor: Color {
        if thermalManager.isThrottling { return Tone.bad }
        switch thermalManager.thermalLevel {
        case .cool: return Tone.good
        case .warm: return Tone.warn
        case .hot:  return Tone.bad
        }
    }

    private var localizedThermalStateDescription: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal, .fair:
            switch thermalManager.thermalLevel {
            case .cool: return tr("Mát mẻ (Bình thường)", "Cool (Normal)")
            case .warm: return tr("Ấm (Tải vừa)", "Warm (Moderate)")
            case .hot:  return tr("Nóng (Chưa giảm xung)", "Hot (Not throttling)")
            }
        case .serious: return tr("Nóng (Đang giảm xung)", "Serious (Throttling)")
        case .critical: return tr("Rất nóng (Throttling tối đa!)", "Critical (Heavy Throttling!)")
        @unknown default: return tr("Bình thường", "Normal")
        }
    }
}

// MARK: - Footer

struct FooterView: View {
    @ObservedObject var updateManager: UpdateManager

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                if let logo = BrandAssets.appLogo {
                    Image(nsImage: logo)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                } else {
                    Circle()
                        .fill(BrandAssets.brandGradient)
                        .frame(width: 7, height: 7)
                }
                Text("\(BrandAssets.teamName) • Dev by \(BrandAssets.developer)")
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .help(tr("CTDO — Sản phẩm của CTDOTEAM • Dev by dothanh1110", "CTDO — Built by CTDOTEAM • Dev by dothanh1110"))

            Spacer()

            Button {
                updateManager.showDonateModal = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: FS.caption))
                        .foregroundStyle(BrandAssets.brandCyan)
                        .accessibilityHidden(true)
                    Text(tr("Thông tin", "About"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 9)
                .frame(minHeight: 28)
                .background(Capsule().fill(BrandAssets.brandCyan.opacity(0.12)))
                .foregroundStyle(Color.primary)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(tr("Giới thiệu CTDO • CTDOTEAM", "About CTDO • CTDOTEAM"))
            .accessibilityLabel(tr("Thông tin CTDO", "About CTDO"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

// MARK: - In-App Update Modal View

struct UpdateModalView: View {
    @ObservedObject var updateManager: UpdateManager

    private var canDismiss: Bool {
        !updateManager.isBusyDownloadingOrInstalling
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    if canDismiss { updateManager.showUpdateModal = false }
                }

            VStack(spacing: 12) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.system(size: FS.value, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 0) {
                            Text(tr("Cập nhật CTDO", "Update CTDO"))
                                .font(.system(size: FS.body, weight: .semibold))
                            Text(tr("Phiên bản hiện tại: v\(UpdateManager.currentVersion)", "Current version: v\(UpdateManager.currentVersion)"))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if canDismiss {
                        Button {
                            updateManager.showUpdateModal = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: FS.value))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                                .accessibilityHidden(true)
                        }
                        .buttonStyle(.plain)
                        .help(tr("Đóng", "Close"))
                        .accessibilityLabel(tr("Đóng hộp thoại cập nhật", "Close update dialog"))
                    }
                }

                Divider()

                switch updateManager.state {
                case .idle:
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: FS.hero))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Button {
                            updateManager.checkForUpdates(silent: false)
                        } label: {
                            Text(tr("Kiểm tra cập nhật ngay", "Check for Updates"))
                                .font(.system(size: FS.label, weight: .semibold))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 30)
                                .background(Capsule().fill(Color.accentColor))
                                .foregroundStyle(Color.white)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)

                case .checking:
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.regular)
                        Text(tr("Đang kiểm tra bản cập nhật mới trên GitHub...", "Checking for updates on GitHub..."))
                            .font(.system(size: FS.label))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)

                case .upToDate(let ver):
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: FS.huge))
                            .foregroundStyle(Tone.good)
                            .accessibilityHidden(true)

                        Text(tr("Bạn đang dùng phiên bản mới nhất!", "You are using the latest version!"))
                            .font(.system(size: FS.body, weight: .semibold))

                        Text(tr("CTDO v\(ver) hiện là bản mới nhất.", "CTDO v\(ver) is the latest release."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 10)

                        Button {
                            updateManager.checkForUpdates(silent: false)
                        } label: {
                            Text(tr("Kiểm tra lại", "Check Again"))
                                .font(.system(size: FS.label, weight: .medium))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 28)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)

                case .updateAvailable(let ver, let notes, let dlUrl, _):
                    let displayVer = ver.hasPrefix("v") || ver.hasPrefix("V") ? ver : "v\(ver)"
                    VStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: FS.subhead))
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                            Text(tr("Đã có phiên bản mới: \(displayVer)", "New version available: \(displayVer)"))
                                .font(.system(size: FS.body, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(tr("Điểm mới trong bản \(displayVer):", "What's new in \(displayVer):"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .foregroundStyle(.secondary)

                            ScrollView(.vertical, showsIndicators: true) {
                                Text(notes)
                                    .font(.system(size: FS.caption))
                                    .lineSpacing(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(6)
                            }
                            .frame(height: 95)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.04)))
                        }

                        VStack(spacing: 6) {
                            Button {
                                if dlUrl != nil {
                                    updateManager.startUpdate()
                                } else {
                                    updateManager.openReleasePage()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: dlUrl != nil ? "arrow.down.circle.fill" : "arrow.up.right.square")
                                        .font(.system(size: FS.body, weight: .semibold))
                                        .accessibilityHidden(true)
                                    Text(dlUrl != nil
                                         ? tr("Cập nhật ngay (Tự động tải & Cài đặt)", "Update Now (Auto Download & Install)")
                                         : tr("Mở trang GitHub Releases ↗", "Open GitHub Releases ↗"))
                                        .font(.system(size: FS.label, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity, minHeight: 32)
                                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor))
                                .foregroundStyle(Color.white)
                                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            if dlUrl != nil {
                                Button {
                                    updateManager.openReleasePage()
                                } label: {
                                    Text(tr("Xem chi tiết trên GitHub", "View details on GitHub"))
                                        .font(.system(size: FS.caption))
                                        .foregroundStyle(.secondary)
                                        .frame(minHeight: 28)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                case .downloading(let progress):
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.down.app.fill")
                            .font(.system(size: FS.hero))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)

                        Text(tr("Đang tải bản cập nhật: \(Int(progress * 100))%", "Downloading update: \(Int(progress * 100))%"))
                            .font(.system(size: FS.body, weight: .semibold))
                            .monospacedDigit()

                        ProgressView(value: progress, total: 1.0)
                            .progressViewStyle(.linear)
                            .padding(.horizontal, 16)

                        Text(tr("CTDO sẽ tự động thay thế và khởi động lại ngay sau khi tải xong.", "CTDO will automatically install and restart once complete."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 10)

                        Button {
                            updateManager.cancelDownload()
                        } label: {
                            Text(tr("Hủy tải xuống", "Cancel Download"))
                                .font(.system(size: FS.caption, weight: .medium))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 28)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, minHeight: 130)

                case .extracting, .readyToRestart:
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.regular)
                        Text(tr("Đang cài đặt & chuẩn bị khởi động lại...", "Installing & preparing to restart..."))
                            .font(.system(size: FS.body, weight: .semibold))
                        Text(tr("Ứng dụng sẽ tự động mở lại trong giây lát.", "The application will reopen automatically in a moment."))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)

                case .failed(let errorMsg):
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: FS.hero))
                            .foregroundStyle(Tone.warn)
                            .accessibilityHidden(true)

                        Text(tr("Không thể cập nhật tự động", "Automatic update failed"))
                            .font(.system(size: FS.body, weight: .semibold))

                        Text(errorMsg)
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)

                        HStack(spacing: 8) {
                            Button {
                                updateManager.checkForUpdates(silent: false)
                            } label: {
                                Text(tr("Thử lại", "Try Again"))
                                    .font(.system(size: FS.caption, weight: .medium))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 28)
                                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                updateManager.openReleasePage()
                            } label: {
                                Text(tr("Mở GitHub Releases", "Open GitHub Releases"))
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 28)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                                    .foregroundStyle(Color.accentColor)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                }

                Divider()

                HStack {
                    Text(tr("Tự động kiểm tra bản mới khi mở app", "Automatically check for updates on launch"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle(tr("Tự kiểm tra cập nhật", "Auto check updates"), isOn: $updateManager.autoCheckEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.25), radius: 16, x: 0, y: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - CTDO Brand & About Modal (CTDOTEAM · Dev by dothanh1110)

struct DonateModalView: View {
    @ObservedObject var updateManager: UpdateManager

    private var features: [(icon: String, label: String)] {
        [
            ("display.2", tr("Màn hình & HiDPI", "Displays & HiDPI")),
            ("battery.100.bolt", tr("Pin & SMC", "Battery & SMC")),
            ("macwindow.on.rectangle", tr("AltTab Lưới", "Grid AltTab")),
            ("doc.on.clipboard", tr("Clipboard theo chuột", "Cursor Clipboard")),
            ("sparkles", tr("Dọn dẹp hệ thống", "System Cleaner")),
        ]
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.48)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    updateManager.showDonateModal = false
                }

            VStack(spacing: 0) {
                // Hero Cover Banner with overlaid Close button
                ZStack(alignment: .topTrailing) {
                    if let cover = BrandAssets.coverImage {
                        Image(nsImage: cover)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fill)
                            .frame(height: 124)
                            .clipped()
                            .accessibilityHidden(true)
                    } else {
                        Rectangle()
                            .fill(BrandAssets.brandGradient.opacity(0.35))
                            .frame(height: 124)
                    }

                    LinearGradient(
                        colors: [Color.clear, Color(NSColor.windowBackgroundColor)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .frame(height: 124)

                    Button {
                        updateManager.showDonateModal = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: FS.value))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.black.opacity(0.35)))
                            .contentShape(Circle())
                            .accessibilityHidden(true)
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .help(tr("Đóng", "Close"))
                    .accessibilityLabel(tr("Đóng hộp thoại thông tin CTDO", "Close CTDO about dialog"))
                }

                // Brand Identity Block
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        if let logo = BrandAssets.appLogo {
                            Image(nsImage: logo)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 56, height: 56)
                                .shadow(color: BrandAssets.brandCyan.opacity(0.35), radius: 10, x: 0, y: 4)
                                .accessibilityHidden(true)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(BrandAssets.appName)
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundStyle(.primary)

                                Text("v\(UpdateManager.currentVersion)")
                                    .font(.system(size: FS.caption, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(BrandAssets.brandCyan.opacity(0.15)))
                                    .foregroundStyle(BrandAssets.brandCyan)
                            }

                            HStack(spacing: 5) {
                                Text(BrandAssets.teamName)
                                    .font(.system(size: FS.caption, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(BrandAssets.brandGradient))
                                    .foregroundStyle(Color.white)

                                Text("• Dev by \(BrandAssets.developer)")
                                    .font(.system(size: FS.label, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.top, -18)

                    Text(tr(
                        "Bộ công cụ hệ thống tất-cả-trong-một siêu nhẹ cho macOS — tối ưu hiển thị, bảo vệ pin SMC, chuyển cửa sổ AltTab mượt mà và quản lý Clipboard thông minh ngay tại con trỏ chuột.",
                        "Ultra-light all-in-one macOS control suite — Display & HiDPI control, SMC battery care, instant grid AltTab switcher, and cursor-positioned smart Clipboard."
                    ))
                    .font(.system(size: FS.label))
                    .lineSpacing(2.5)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(features, id: \.label) { feat in
                            HStack(spacing: 4) {
                                Image(systemName: feat.icon)
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .foregroundStyle(BrandAssets.brandEmerald)
                                    .accessibilityHidden(true)
                                Text(feat.label)
                                    .font(.system(size: FS.caption, weight: .medium))
                                    .foregroundStyle(.primary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.primary.opacity(0.055))
                                    .overlay(Capsule().stroke(BrandAssets.brandCyan.opacity(0.18), lineWidth: 0.75))
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider().opacity(0.5)

                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("© 2026 \(BrandAssets.teamName)")
                                .font(.system(size: FS.caption, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("Developed by \(BrandAssets.developer) • Apple Silicon Native")
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            updateManager.showDonateModal = false
                        } label: {
                            Text(tr("Đóng", "Close"))
                                .font(.system(size: FS.label, weight: .semibold))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 28)
                                .background(Capsule().fill(BrandAssets.brandGradient))
                                .foregroundStyle(Color.white)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
            .background(
                RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 8)
            )
            .clipShape(RoundedRectangle(cornerRadius: Rad.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                    .stroke(BrandAssets.brandCyan.opacity(0.24), lineWidth: 1)
            )
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Community Activation Modal

struct ActivationModalView: View {
    @ObservedObject var activationManager: ActivationManager
    private let zaloBlue = Color.accentColor

    var body: some View {
        ZStack {
            Color.black.opacity(0.65)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.system(size: FS.subhead, weight: .bold))
                        .foregroundStyle(zaloBlue)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(zaloBlue.opacity(0.14)))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(tr("Kích hoạt CTDO", "Activate CTDO"))
                                .font(.system(size: FS.title, weight: .bold))
                            Text(tr("MIỄN PHÍ", "FREE"))
                                .font(.system(size: FS.caption, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Tone.good.opacity(0.16)))
                                .foregroundStyle(Tone.good)
                        }
                        Text(tr("Tham gia cộng đồng Zalo để nhận mã vĩnh viễn", "Join our Zalo group to receive the lifetime key"))
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

                Divider()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tr("Hướng dẫn nhận mã:", "How to get your key:"))
                                .font(.system(size: FS.label, weight: .semibold))
                            Text(tr(
                                "1. Nhấn nút bên dưới để tham gia cộng đồng CTDOTEAM.\n2. Xem tin nhắn đã ghim để lấy mã kích hoạt.\n3. Nhập mã vào ô bên dưới và bấm Kích hoạt.",
                                "1. Click below to join the CTDOTEAM community.\n2. Check the pinned message for the activation key.\n3. Enter the key below and click Activate."
                            ))
                            .font(.system(size: FS.label))
                            .lineSpacing(2.5)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.04)))

                        Button {
                            activationManager.openZaloGroup()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "bubble.left.and.bubble.right.fill")
                                    .font(.system(size: FS.body))
                                    .accessibilityHidden(true)
                                Text(tr("Tham gia nhóm Zalo lấy Key ↗", "Join Zalo Group for Key ↗"))
                                    .font(.system(size: FS.body, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(zaloBlue))
                            .foregroundStyle(Color.white)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if let qrImg = activationManager.getZaloQRImage() {
                            VStack(spacing: 5) {
                                Image(nsImage: qrImg)
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 140, height: 140)
                                    .padding(6)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                                    .accessibilityLabel(tr("Mã QR cộng đồng CTDO", "CTDO community QR code"))

                                Text(tr("Hoặc quét mã QR bằng Zalo trên điện thoại", "Or scan this QR code with Zalo on your phone"))
                                    .font(.system(size: FS.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr("Nhập mã kích hoạt:", "Enter Activation Key:"))
                                .font(.system(size: FS.label, weight: .semibold))

                            HStack(spacing: 8) {
                                TextField(tr("Nhập mã từ tin nhắn ghim...", "Enter key from pinned message..."), text: $activationManager.inputKey)
                                    .onSubmit { activationManager.submitKey() }
                                    .textFieldStyle(.plain)
                                    .font(.system(size: FS.body, weight: .medium, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 30)
                                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
                                    .overlay(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).stroke(activationManager.errorMessage != nil ? Tone.bad : Color.primary.opacity(0.15), lineWidth: 1))

                                Button {
                                    activationManager.submitKey()
                                } label: {
                                    HStack(spacing: 4) {
                                        if activationManager.isSuccess {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: FS.label, weight: .bold))
                                                .accessibilityHidden(true)
                                        }
                                        Text(activationManager.isSuccess ? tr("Đã xong", "Done") : tr("Kích hoạt", "Activate"))
                                            .font(.system(size: FS.label, weight: .semibold))
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 30)
                                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(activationManager.isSuccess ? Tone.good : Tone.accent))
                                    .foregroundStyle(Color.white)
                                    .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .disabled(activationManager.inputKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }

                            if let err = activationManager.errorMessage {
                                HStack(spacing: 4) {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .font(.system(size: FS.caption))
                                        .accessibilityHidden(true)
                                    Text(err)
                                        .font(.system(size: FS.caption))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(Tone.bad)
                            } else if activationManager.isSuccess {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: FS.caption))
                                        .accessibilityHidden(true)
                                    Text(tr("Kích hoạt thành công!", "Successfully activated!"))
                                        .font(.system(size: FS.caption, weight: .medium))
                                }
                                .foregroundStyle(Tone.good)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.04)))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .frame(maxHeight: 450)
            }
            .background(
                RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.35), radius: 20, x: 0, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )
            .padding(.horizontal, 14)
        }
    }
}
