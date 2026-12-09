import SwiftUI

/// Thẻ điều khiển quạt kiểu iStat Menus: Hệ thống / Trung bình / Cao + thanh trượt %.
struct FanControlCardView: View {
    @ObservedObject var fan: FanManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draftPercent: Double? = nil

    private static let rpmFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = 0
        return f
    }()

    private var displayedPercent: Double {
        if let draft = draftPercent { return draft }
        if fan.mode == .system || fan.targetRPM <= 0 {
            return max(Double(fan.minPercent), Double(fan.percent(forRPM: fan.currentRPM)))
        }
        return Double(fan.percent(forRPM: fan.targetRPM))
    }

    var body: some View {
        if fan.isAvailable {
            VStack(alignment: .leading, spacing: 8) {
                header
                modeRow
                sliderRow
                fullControlRow
                statusRow
            }
            .padding(10)
            .cardBackground()
        }
    }

    private var header: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "fanblades.fill")
                    .font(.system(size: FS.title, weight: .semibold))
                    .foregroundStyle(fan.mode == .system ? Color.secondary : Color.accentColor)
                    .accessibilityHidden(true)
                Text(fan.fanCount > 1 ? tr("Quạt (\(fan.fanCount))", "Fans (\(fan.fanCount))") : tr("Quạt", "Fan"))
                    .font(.system(size: FS.body, weight: .semibold))
                Spacer()
                if fan.isBusy {
                    ProgressView().controlSize(.mini)
                }
                Text("\(Self.fmt(fan.currentRPM)) RPM")
                    .font(.system(size: FS.body, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            rpmBar
        }
    }

    /// Thanh RPM thực tế (0 → max), như thanh quạt trong iStat Menus.
    private var rpmBar: some View {
        GeometryReader { geo in
            let ratio = fan.maxRPM > 0 ? min(max(fan.currentRPM / fan.maxRPM, 0), 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(fan.isThermallyHot ? Color.orange : Color.accentColor)
                    .frame(width: max(ratio > 0 ? 4 : 0, geo.size.width * ratio))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: ratio)
            }
        }
        .frame(height: 5)
        .accessibilityLabel(tr("Tốc độ quạt thực tế", "Actual fan speed"))
        .accessibilityValue("\(Self.fmt(fan.currentRPM)) RPM")
    }

    private static func fmt(_ v: Double) -> String {
        rpmFormatter.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }

    private var modeRow: some View {
        HStack(spacing: 6) {
            modeButton(tr("Hệ thống", "System"), active: fan.mode == .system, requiresHelper: false) {
                draftPercent = nil
                fan.selectSystem()
            }
            modeButton(tr("Trung bình", "Medium"), active: fan.mode == .medium, requiresHelper: true) {
                draftPercent = nil
                fan.selectMedium()
            }
            modeButton(tr("Cao", "High"), active: fan.mode == .high, requiresHelper: true) {
                draftPercent = nil
                fan.selectHigh()
            }
        }
    }

    private func modeButton(
        _ title: String,
        active: Bool,
        requiresHelper: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            if requiresHelper && !fan.isHelperReady {
                fan.installHelperIfNeeded()
            } else {
                action()
            }
        } label: {
            Text(title)
                .font(.system(size: FS.label, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous).fill(active ? Color.accentColor : Color.primary.opacity(0.07)))
                .foregroundStyle(active ? Color.white : Color.primary)
                .contentShape(RoundedRectangle(cornerRadius: Rad.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var sliderRow: some View {
        let pct = displayedPercent
        let minPct = Double(min(99, max(0, fan.minPercent)))

        return VStack(spacing: 3) {
            HStack {
                Text(fan.mode == .system && draftPercent == nil
                     ? tr("Tự động (hệ thống) · kéo để đặt tay", "Automatic (system) · drag to set manually")
                     : (fan.mode == .manual ? tr("Thủ công", "Manual") : tr("Tốc độ đặt", "Target speed")))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer()
                if fan.mode != .system || draftPercent != nil {
                    Text("\(Self.fmt(fan.rpm(forPercent: pct))) RPM (\(Int(pct.rounded()))%)")
                        .font(.system(size: FS.label, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
            Slider(
                value: Binding(
                    get: { min(100, max(minPct, pct)) },
                    set: { newVal in
                        draftPercent = newVal
                        fan.sliderPercent = newVal
                    }
                ),
                in: minPct...100,
                onEditingChanged: { editing in
                    fan.isDragging = editing
                    if !editing {
                        let chosen = draftPercent ?? pct
                        draftPercent = nil
                        commitSlider(percent: chosen)
                    }
                }
            )
            .controlSize(.small)
            .disabled(!fan.isHelperReady)
            .accessibilityLabel(tr("Tốc độ quạt thủ công", "Manual fan speed"))
            .accessibilityValue("\(Int(pct.rounded()))%")

            HStack {
                Text("\(Self.fmt(fan.minRPM)) RPM")
                Spacer()
                Text("\(Self.fmt(fan.maxRPM)) RPM")
            }
            .font(.system(size: FS.caption))
            .monospacedDigit()
            .foregroundStyle(.tertiary)
        }
    }

    private var fullControlRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: FS.label))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(tr("Toàn quyền quạt", "Full fan control"))
                    .font(.system(size: FS.label, weight: .semibold))
                Spacer()
                Toggle(tr("Toàn quyền quạt", "Full fan control"), isOn: Binding(
                    get: { fan.fullControlEnabled },
                    set: { fan.setFullControl($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .disabled(!fan.isHelperReady)
            }
            Text(tr("Giữ đúng tốc độ bạn đặt, kể cả khi máy trên 90°C.",
                    "Keep the speed you set, even above 90°C."))
                .font(.system(size: FS.caption))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        if let msg = fan.errorMessage {
            Label(msg, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: FS.caption))
                .foregroundStyle(Tone.warn)
                .fixedSize(horizontal: false, vertical: true)
        } else if !fan.isHelperReady {
            Button {
                fan.installHelperIfNeeded()
            } label: {
                Label(tr("Cài helper để điều khiển quạt (hỏi mật khẩu 1 lần)",
                         "Install helper to control the fan (asks password once)"),
                      systemImage: "lock.shield")
                    .font(.system(size: FS.caption, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        } else if fan.fullControlEnabled && fan.isThermallyHot {
            Label(tr("Máy đang nóng. Toàn quyền vẫn giữ tốc độ bạn đặt.",
                     "Mac is hot. Full control is keeping your speed."),
                  systemImage: "flame.fill")
                .font(.system(size: FS.caption))
                .foregroundStyle(Tone.warn)
                .fixedSize(horizontal: false, vertical: true)
        } else if fan.safetyTripped {
            Label(tr("Quá nóng: quạt do hệ thống điều khiển.", "Too hot: fan under system control."),
                  systemImage: "flame.fill")
                .font(.system(size: FS.caption))
                .foregroundStyle(Tone.bad)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func commitSlider(percent: Double) {
        guard fan.isHelperReady else { return }
        fan.setManual(rpm: fan.rpm(forPercent: percent))
    }
}
