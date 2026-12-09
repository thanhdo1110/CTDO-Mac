import SwiftUI
import AppKit

// MARK: - Permissions Card View (Centralized Permission Control Hub)

/* Hallmark · pre-emit critique: P5 H5 E5 S5 R5 V5 */
public struct PermissionsCardView: View {
    @ObservedObject var permissionsManager: PermissionsManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(permissionsManager: PermissionsManager) {
        self.permissionsManager = permissionsManager
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header Row: Expand/Collapse button + sibling Re-scan button (no nested Buttons)
            HStack(spacing: 6) {
                Button {
                    if reduceMotion {
                        permissionsManager.isExpanded.toggle()
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            permissionsManager.isExpanded.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill((permissionsManager.allGranted ? Tone.good : Tone.warn).opacity(0.14))
                                .frame(width: 28, height: 28)

                            Image(systemName: permissionsManager.allGranted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                                .font(.system(size: FS.title, weight: .medium))
                                .foregroundStyle(permissionsManager.allGranted ? Tone.good : Tone.warn)
                                .accessibilityHidden(true)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(tr("Cấp quyền phần mềm", "Permissions Hub"))
                                    .font(.system(size: FS.label, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if !permissionsManager.allGranted {
                                    Text(tr("Thiếu \(permissionsManager.missingCount)", "\(permissionsManager.missingCount) missing"))
                                        .font(.system(size: FS.caption, weight: .semibold))
                                        .foregroundStyle(Tone.warn)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Tone.warn.opacity(0.14)))
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                            }

                            Text(permissionsManager.allGranted
                                 ? tr("Tất cả quyền cần thiết đã sẵn sàng", "All required system permissions granted")
                                 : tr("Bấm để xem & cấp các quyền còn thiếu", "Click to inspect & grant missing permissions"))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        // Status Pill
                        HStack(spacing: 4) {
                            Circle()
                                .fill(permissionsManager.allGranted ? Tone.good : Tone.bad)
                                .frame(width: 6, height: 6)
                            Text(permissionsManager.allGranted ? tr("Đầy đủ", "Ready") : tr("Thiếu", "Missing"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .foregroundStyle(permissionsManager.allGranted ? Tone.good : Tone.bad)

                        Image(systemName: permissionsManager.isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: FS.caption, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Mở rộng danh sách quyền hệ thống", "Toggle permissions details"))

                // Sibling Re-scan Button (>= 28pt hit target)
                Button {
                    permissionsManager.runDeepProbe()
                } label: {
                    Group {
                        if permissionsManager.isProbing {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: FS.label, weight: .medium))
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(permissionsManager.isProbing)
                .help(tr("Quét lại trạng thái quyền", "Re-scan permission status"))
                .accessibilityLabel(tr("Quét lại quyền", "Re-scan permissions"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            // Expanded Permission Details
            if permissionsManager.isExpanded {
                VStack(spacing: 8) {
                    Divider()
                        .padding(.horizontal, 4)

                    if !permissionsManager.allGranted {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: FS.body))
                                .foregroundStyle(Tone.warn)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("Một số quyền chưa được cấp", "Some permissions are not granted yet"))
                                    .font(.system(size: FS.caption, weight: .bold))
                                    .foregroundStyle(Tone.warn)
                                Text(tr("Các tính năng phím tắt, khóa sạc SMC, điều khiển quạt hoặc AltTab cần quyền tương ứng bên dưới để hoạt động đầy đủ.", "Shortcuts, SMC charge limit, fan control, or AltTab require the corresponding permissions below."))
                                    .font(.system(size: FS.caption))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: Rad.sm).fill(Tone.warn.opacity(0.12)))
                    }

                    // 1. Accessibility - Required
                    permissionRow(
                        title: tr("1. Quyền Trợ năng (Accessibility)", "1. Accessibility Permission"),
                        tag: tr("BẮT BUỘC", "REQUIRED"),
                        icon: "hand.raised.fill",
                        isGranted: permissionsManager.hasAccessibility,
                        reason: tr("Cần để bắt phím tắt chia cửa sổ, F1/F2 màn ngoài, AltTab và Cắt/Dán Finder (⌘X ➔ ⌘V).", "Required for window snapping, external F1/F2 brightness, AltTab, and Finder Cut & Paste (⌘X ➔ ⌘V)."),
                        actionTitle: tr("Cấp quyền", "Grant"),
                        action: { permissionsManager.openAccessibilitySettings() }
                    )

                    // 2. Screen Recording - Recommended
                    permissionRow(
                        title: tr("2. Ghi màn hình (Screen Recording)", "2. Screen Recording Permission"),
                        tag: tr("KHUYÊN DÙNG", "RECOMMENDED"),
                        icon: "record.circle",
                        isGranted: permissionsManager.hasScreenCapture,
                        reason: tr("Dùng cho ảnh xem trước cửa sổ AltTab và chụp màn hình. Nếu vừa bật mà chưa nhận, hãy khởi động lại app.", "Used for live AltTab previews and screenshots. Relaunch CTDO if macOS asks after enabling."),
                        actionTitle: tr("Mở Cài đặt", "Settings"),
                        action: { permissionsManager.openScreenCaptureSettings() }
                    )

                    // 3. SMC Helper - Hardware
                    let helperVer = permissionsManager.helperVersion
                    let helperActionTitle = (helperVer > 0 && helperVer < PrivilegedHelper.requiredVersion)
                        ? tr("Cập nhật v\(PrivilegedHelper.requiredVersion)", "Update v\(PrivilegedHelper.requiredVersion)")
                        : tr("Cài Helper", "Install")

                    permissionRow(
                        title: tr("3. Helper SMC Nguồn & Quạt", "3. Power & Fan SMC Helper"),
                        tag: tr("PHẦN CỨNG", "HARDWARE"),
                        icon: "bolt.batteryblock.fill",
                        isGranted: permissionsManager.hasSMCHelper,
                        reason: tr("Giao tiếp trực tiếp SMC để khóa sạc pin và chỉnh tốc độ quạt. Xác nhận Touch ID / mật khẩu 1 lần.", "Direct SMC hardware access for charge limiting and fan speed control. One-time Touch ID / password."),
                        actionTitle: helperActionTitle,
                        action: { permissionsManager.installSMCHelper() }
                    )

                    // 4. Bluetooth - Optional
                    permissionRow(
                        title: tr("4. Bluetooth (Sleep Guard)", "4. Bluetooth (Sleep Guard)"),
                        tag: tr("TÙY CHỌN", "OPTIONAL"),
                        icon: "wave.3.forward.circle.fill",
                        isGranted: permissionsManager.hasBluetooth,
                        reason: tr("Tự ngắt Bluetooth khi gập nắp máy để hạn chế hao pin qua đêm.", "Automatically turns off Bluetooth on lid close to reduce overnight battery drain."),
                        actionTitle: tr("Mở Cài đặt", "Settings"),
                        action: { permissionsManager.openBluetoothSettings() }
                    )
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
        .cardBackground()
    }

    // MARK: - Single Permission Row Card

    private func permissionRow(
        title: String,
        tag: String,
        icon: String,
        isGranted: Bool,
        reason: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: FS.body, weight: .semibold))
                .foregroundStyle(isGranted ? Tone.good : .secondary)
                .frame(width: 18, height: 18)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: FS.label, weight: .semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(tag)
                    .font(.system(size: FS.caption, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.secondary.opacity(0.14)))
                    .foregroundStyle(.secondary)

                Text(reason)
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if isGranted {
                    HStack(spacing: 4) {
                        Circle().fill(Tone.good).frame(width: 6, height: 6)
                        Text(tr("Đã cấp", "Granted"))
                            .font(.system(size: FS.caption, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Tone.good)
                    .padding(.top, 2)
                } else {
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 4) {
                            Circle().fill(Tone.warn).frame(width: 5, height: 5)
                            Text(tr("Chưa cấp", "Missing"))
                                .font(.system(size: FS.caption, weight: .semibold))
                                .foregroundStyle(Tone.warn)
                                .lineLimit(1)
                        }

                        Button {
                            action()
                        } label: {
                            HStack(spacing: 3) {
                                Text(actionTitle)
                                    .font(.system(size: FS.caption, weight: .semibold))
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.forward.app")
                                    .font(.system(size: FS.caption))
                                    .accessibilityHidden(true)
                            }
                            .padding(.horizontal, 8)
                            .frame(minHeight: 28)
                            .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(Color.accentColor))
                            .foregroundStyle(Color.white)
                            .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(actionTitle) \(title)")
                    }
                }
            }
            .fixedSize()
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                .fill(isGranted ? Color.primary.opacity(0.025) : Tone.warn.opacity(0.09))
        )
        .overlay(alignment: .leading) {
            if !isGranted {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Tone.warn)
                    .frame(width: 3)
                    .padding(.vertical, 6)
            }
        }
    }
}
