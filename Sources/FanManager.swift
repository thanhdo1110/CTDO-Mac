import Foundation
import IOKit
import AppKit

// MARK: - Direct AppleSMC Fan Telemetry Reader (Zero Process Spawn, Shared SMC Client)

private struct SMCFanReader: Sendable {
    private let smc = AppleSMCClient.shared

    func readFanCount() -> Int? {
        guard let val = smc.readNumber("FNum") else { return nil }
        return max(0, Int(val.rounded()))
    }

    func readRPM(key: String) -> Double? {
        guard let val = smc.readNumber(key), val.isFinite, val >= 0 else { return nil }
        return val
    }
}

/// Điều khiển tốc độ quạt (Apple Silicon M1–M5 & Intel) theo kiểu iStat Menus:
/// System Controlled / Medium / High / thanh trượt thủ công.
/// Đọc trực tiếp qua IOKit AppleSMC chia sẻ (0 tiến trình con); ghi đồng bộ toàn bộ quạt qua PrivilegedHelper.
@MainActor
public final class FanManager: ObservableObject {
    public static let shared = FanManager()

    public enum Mode: Equatable, Sendable {
        case system
        case medium
        case high
        case manual
    }

    nonisolated private static let requiredHelperVersion = PrivilegedHelper.requiredVersion
    nonisolated private static let helperPath = PrivilegedHelper.powerPath
    private static let safetyTempOn = 90.0
    private static let safetyTempOff = 80.0
    private static let fullControlKey = "fan_full_control_enabled"

    @Published public private(set) var fanCount: Int = 0
    @Published public private(set) var minRPM: Double = 0
    @Published public private(set) var maxRPM: Double = 0
    @Published public private(set) var currentRPM: Double = 0
    @Published public private(set) var mode: Mode = .system
    /// Tốc độ đích đang áp dụng (RPM) khi không ở System.
    @Published public private(set) var targetRPM: Double = 0
    @Published public private(set) var isHelperReady: Bool = false
    @Published public private(set) var isBusy: Bool = false
    @Published public private(set) var errorMessage: String? = nil
    @Published public private(set) var safetyTripped: Bool = false
    /// Bật trong cài đặt quạt: không trả quạt về hệ thống khi máy ≥ 90°C.
    @Published public private(set) var fullControlEnabled: Bool = UserDefaults.standard.bool(forKey: fullControlKey)
    /// Đang ở vùng nhiệt mà khóa an toàn sẽ chiếm quyền, nếu toàn quyền đang tắt.
    @Published public private(set) var isThermallyHot: Bool = false

    // UI View State (Stored here to prevent CommandLineTools SwiftUIMacros @State crash)
    @Published public var sliderPercent: Double = 50
    @Published public var isDragging: Bool = false

    public var isAvailable: Bool { fanCount > 0 && maxRPM > 0 }

    private let smcReader = SMCFanReader()
    private let fanQueue = DispatchQueue(label: "com.opensource.hypermac.fan", qos: .utility)
    private var fanRanges: [(min: Double, max: Double)] = []
    private var pollTimer: Timer?
    private var smcPath: String?
    private var pendingApply: DispatchWorkItem?
    private var applyGeneration: UInt64 = 0
    private var isPopoverVisible = false
    private var isPollingRPM = false
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    public var needsSafetyMonitoring: Bool { isAvailable && (mode != .system || safetyTripped) }

    private init() {
        smcPath = FanManager.locateSMC()
        refreshStaticAsync { [weak self] in
            guard let self else { return }
            self.checkHelper(restoreOnReady: self.isAvailable)
            self.startPolling()
        }

        let nc = NSWorkspace.shared.notificationCenter
        sleepObserver = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.mode != .system else { return }
                self.selectSystem()
            }
        }
        wakeObserver = nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkHelper()
                self?.refreshRPM()
            }
        }
    }

    deinit {
        pollTimer?.invalidate()
        pendingApply?.cancel()
        let nc = NSWorkspace.shared.notificationCenter
        if let sleepObserver { nc.removeObserver(sleepObserver) }
        if let wakeObserver { nc.removeObserver(wakeObserver) }
    }

    // MARK: - Percent <-> RPM

    public func percent(forRPM rpm: Double) -> Int {
        guard maxRPM > 0 else { return 0 }
        return min(max(Int((rpm / maxRPM * 100).rounded()), 0), 100)
    }

    /// Always <= 99 so SwiftUI Slider(in: Double(minPercent)...100) never crashes with empty range.
    public var minPercent: Int { min(max(percent(forRPM: minRPM), 0), 99) }

    public func rpm(forPercent pct: Double) -> Double {
        let raw = maxRPM * pct / 100
        return min(max(raw, minRPM), maxRPM)
    }

    public var mediumRPM: Double { rpm(forPercent: 50) }
    public var highRPM: Double { rpm(forPercent: 80) }

    // MARK: - Public actions

    public func selectSystem() {
        pendingApply?.cancel()
        applyGeneration &+= 1
        mode = .system
        targetRPM = 0
        errorMessage = nil
        if isHelperReady {
            restoreAllFansAutoAsync()
        }
        startPolling()
    }

    public func selectMedium() { apply(rpm: mediumRPM, as: .medium) }
    public func selectHigh() { apply(rpm: highRPM, as: .high) }

    /// Giữ tốc độ người dùng đặt kể cả khi CPU/GPU trên ngưỡng an toàn.
    public func setFullControl(_ enabled: Bool) {
        fullControlEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.fullControlKey)
        if enabled {
            safetyTripped = false
            errorMessage = nil
        } else {
            enforceSafety()
        }
        startPolling()
    }

    /// Gọi liên tục khi kéo thanh trượt; debounce để không gọi sudo mỗi pixel.
    public func setManual(rpm: Double) {
        let clamped = min(max(rpm.rounded(), minRPM), maxRPM)
        mode = .manual
        targetRPM = clamped
        pendingApply?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.apply(rpm: clamped, as: .manual) }
        }
        pendingApply = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    public func installHelperIfNeeded() {
        guard !isHelperReady else { return }
        BatteryManager.shared.installHelper(enableProtectionOnSuccess: false) { [weak self] _ in
            Task { @MainActor in self?.checkHelper() }
        }
    }

    /// Gọi khi thoát app (đồng bộ cho tất cả quạt 0..<fanCount qua 1 lệnh duy nhất).
    public func restoreSystemSync() {
        guard isAvailable, isHelperReady, mode != .system else { return }
        _ = runProcess("/usr/bin/sudo", arguments: ["-n", FanManager.helperPath, "fan-auto", "all"], timeout: 3.0)
        mode = .system
        targetRPM = 0
    }

    // MARK: - Internals

    private func restoreAllFansAutoAsync() {
        let helper = FanManager.helperPath
        fanQueue.async {
            _ = runProcess("/usr/bin/sudo", arguments: ["-n", helper, "fan-auto", "all"], timeout: 5.0)
        }
    }

    private func apply(rpm: Double, as newMode: Mode) {
        guard isAvailable else { return }
        guard fullControlEnabled || !safetyTripped else {
            errorMessage = tr("Máy đang quá nóng, quạt do hệ thống điều khiển.",
                              "Mac is too hot; fan stays under system control.")
            return
        }
        guard isHelperReady else {
            errorMessage = tr("Cần cài helper (hỏi mật khẩu quản trị một lần).",
                              "Helper install needed (one admin password prompt).")
            mode = .system
            startPolling()
            return
        }
        pendingApply?.cancel()
        applyGeneration &+= 1
        let gen = applyGeneration
        mode = newMode
        targetRPM = rpm
        errorMessage = nil
        isBusy = true
        startPolling()

        // Tính tỷ lệ phần trăm tốc độ và áp dụng đồng bộ cho TOÀN BỘ quạt (F0, F1... trên Pro/Max/Ultra)
        let ratio = maxRPM > 0 ? min(max(rpm / maxRPM, 0), 1) : 0.5
        let count = max(1, min(fanCount, 4))
        let primaryValue = Int(min(max(rpm.rounded(), minRPM), maxRPM))
        var targets: [(id: Int, rpm: Int)] = []
        for i in 0..<count {
            let range = i < fanRanges.count ? fanRanges[i] : (min: minRPM, max: maxRPM)
            let fanRpm = Int(min(max((range.max * ratio).rounded(), range.min), range.max))
            targets.append((i, fanRpm))
        }
        let helper = FanManager.helperPath

        fanQueue.async { [weak self] in
            var ok = true
            var lastOut = ""
            var lastCode: Int32 = 0
            for t in targets {
                let (out, code) = runProcess("/usr/bin/sudo", arguments: ["-n", helper, "fan-set", "\(t.id)", "\(t.rpm)"], timeout: 5.0)
                if code != 0 || !out.contains("FAN_SET_OK") {
                    ok = false
                    lastOut = out
                    lastCode = code
                    break
                }
            }
            if !ok { appLog("⚠️ Fan helper apply: code=\(lastCode) \(lastOut)") }
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.applyGeneration == gen else { return }
                self.isBusy = false
                if !ok {
                    self.mode = .system
                    self.targetRPM = 0
                    self.errorMessage = tr("Không đặt được tốc độ quạt trên máy này.",
                                           "Could not set fan speed on this Mac.")
                    self.startPolling()
                    return
                }
                // Ghi SMC có độ trễ: đọc lại sau ~1.5s rồi kiểm chứng (có kiểm tra generation tránh race).
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    self?.verifyTarget(expected: Double(primaryValue), generation: gen)
                }
            }
        }
    }

    private func verifyTarget(expected: Double, generation: UInt64) {
        guard applyGeneration == generation, mode != .system else { return }
        let reader = smcReader
        let smc = smcPath
        fanQueue.async { [weak self] in
            var tg = reader.readRPM(key: "F0Tg") ?? 0
            if tg <= 0, let smc {
                let (out, _) = runProcess(smc, arguments: ["-k", "F0Tg", "-r"], timeout: 2.0)
                tg = FanManager.parseFloat(out)
            }
            DispatchQueue.main.async {
                guard let self, self.applyGeneration == generation, self.mode != .system else { return }
                if abs(tg - expected) > 25 {
                    if self.fullControlEnabled {
                        // macOS ghi đè mục tiêu khi máy nóng. Giữ chế độ người dùng đã chọn.
                        return
                    }
                    self.mode = .system
                    self.targetRPM = 0
                    self.errorMessage = tr("macOS không giữ tốc độ quạt (đã trả về Tự động).",
                                           "macOS did not keep the fan speed (returned to Auto).")
                    self.restoreAllFansAutoAsync()
                    self.startPolling()
                }
            }
        }
    }

    public func checkHelper(restoreOnReady: Bool = false) {
        let path = FanManager.helperPath
        let reqVer = FanManager.requiredHelperVersion
        fanQueue.async { [weak self] in
            let (out, code) = runProcess("/usr/bin/sudo", arguments: ["-n", path, "version"], timeout: 3.0)
            var ver = 0
            if code == 0, let r = out.range(of: "HELPER_VERSION:") {
                ver = Int(out[r.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).prefix(while: { $0.isNumber })) ?? 0
            }
            let ready = ver >= reqVer
            DispatchQueue.main.async {
                guard let self else { return }
                if self.isHelperReady != ready {
                    self.isHelperReady = ready
                }
                if restoreOnReady && ready && self.mode == .system {
                    self.restoreAllFansAutoAsync()
                }
            }
        }
    }

    private func refreshStaticAsync(completion: @escaping @MainActor () -> Void) {
        let reader = smcReader
        let smc = smcPath
        fanQueue.async { [weak self] in
            var count = reader.readFanCount() ?? 0
            if count == 0, let smc {
                let (n, _) = runProcess(smc, arguments: ["-k", "FNum", "-r"], timeout: 2.0)
                count = Int(FanManager.parseFloat(n))
            }
            var ranges: [(min: Double, max: Double)] = []
            for i in 0..<min(count, 4) {
                var mn = reader.readRPM(key: "F\(i)Mn") ?? 0
                var mx = reader.readRPM(key: "F\(i)Mx") ?? 0
                if mx <= 0, let smc {
                    mn = FanManager.parseFloat(runProcess(smc, arguments: ["-k", "F\(i)Mn", "-r"], timeout: 2.0).0)
                    mx = FanManager.parseFloat(runProcess(smc, arguments: ["-k", "F\(i)Mx", "-r"], timeout: 2.0).0)
                }
                if mx > 0 {
                    ranges.append((min: mn, max: mx))
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.fanCount = count
                self.fanRanges = ranges
                if let first = ranges.first {
                    self.minRPM = first.min
                    self.maxRPM = first.max
                }
                if count > 0 {
                    self.refreshRPM()
                }
                completion()
            }
        }
    }

    private func refreshRPM() {
        guard fanCount > 0, !isPollingRPM else { return }
        isPollingRPM = true
        let count = min(fanCount, 4)
        let reader = smcReader
        let smc = smcPath
        fanQueue.async { [weak self] in
            var total: Double = 0
            var validCount = 0
            for i in 0..<count {
                if let rpm = reader.readRPM(key: "F\(i)Ac") {
                    total += rpm
                    validCount += 1
                }
            }
            var avg: Double? = validCount > 0 ? (total / Double(validCount)) : nil
            if avg == nil, let smc {
                let (out, code) = runProcess(smc, arguments: ["-k", "F0Ac", "-r"], timeout: 2.0)
                if code == 0 {
                    avg = FanManager.parseFloat(out)
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPollingRPM = false
                if let avg, (abs(avg - self.currentRPM) >= 5.0 || (self.currentRPM == 0 && avg > 0) || (avg == 0 && self.currentRPM > 0)) {
                    self.currentRPM = avg
                }
            }
        }
    }

    public func setPopoverVisible(_ visible: Bool) {
        isPopoverVisible = visible
        if visible && fanCount > 0 {
            checkHelper()
            tick()
        }
        startPolling()
    }

    private func startPolling() {
        ThermalManager.shared.setFanThermalMonitorNeeded(needsSafetyMonitoring)
        guard fanCount > 0 else {
            pollTimer?.invalidate()
            pollTimer = nil
            return
        }
        let shouldRun = isPopoverVisible || mode != .system || safetyTripped
        guard shouldRun else {
            pollTimer?.invalidate()
            pollTimer = nil
            return
        }
        guard pollTimer == nil else { return }
        let t = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    private var lastForceRewrite = Date.distantPast

    private func tick() {
        refreshRPM()
        enforceSafety()
        reassertForcedSpeedIfNeeded()
        // Re-evaluate whether polling is still needed so timer stops cleanly when closed & Auto.
        startPolling()
    }

    /// Khi toàn quyền bật, macOS hay ghi đè F0Tg/F1Tg lúc máy nóng. Ghi lại tốc độ đã chọn.
    private func reassertForcedSpeedIfNeeded() {
        guard fullControlEnabled, mode != .system, targetRPM > 0, isHelperReady, !isBusy else { return }
        guard Date().timeIntervalSince(lastForceRewrite) > 6 else { return }
        let count = max(1, min(fanCount, 4))
        let ratio = maxRPM > 0 ? min(max(targetRPM / maxRPM, 0), 1) : 0.5
        let ranges = fanRanges
        let fallbackRange = (min: minRPM, max: maxRPM)
        let reader = smcReader
        let expectedMode = mode
        let expectedRPM = targetRPM
        let gen = applyGeneration

        fanQueue.async { [weak self] in
            var needsRewrite = false
            for i in 0..<count {
                let r = i < ranges.count ? ranges[i] : fallbackRange
                let fanExpected = min(max((r.max * ratio).rounded(), r.min), r.max)
                let tg = reader.readRPM(key: "F\(i)Tg") ?? 0
                if tg <= 0 || abs(tg - fanExpected) > 80 {
                    needsRewrite = true
                    break
                }
            }
            guard needsRewrite else { return }
            DispatchQueue.main.async {
                guard let self, self.applyGeneration == gen, self.fullControlEnabled, self.mode == expectedMode else { return }
                self.lastForceRewrite = Date()
                self.apply(rpm: expectedRPM, as: expectedMode)
            }
        }
    }

    /// Ngưỡng an toàn: CPU/GPU >= 90°C thì ép về System, mở lại khi < 80°C.
    /// Toàn quyền tắt khóa này và giữ tốc độ người dùng đặt.
    private func enforceSafety() {
        let t = ThermalManager.shared
        let hottest = max(t.cpuPeakTemp, t.gpuAvgTemp, t.hotspotTemp)
        let hotNow = hottest >= FanManager.safetyTempOn ? true : (hottest < FanManager.safetyTempOff ? false : isThermallyHot)
        if isThermallyHot != hotNow { isThermallyHot = hotNow }

        if fullControlEnabled {
            if safetyTripped { safetyTripped = false }
            return
        }

        if !safetyTripped, hottest >= FanManager.safetyTempOn {
            safetyTripped = true
            if mode != .system {
                selectSystem()
                errorMessage = tr("Quá nóng (≥90°C): đã trả quạt về hệ thống.",
                                  "Too hot (≥90°C): fan returned to system control.")
            }
        } else if safetyTripped, hottest < FanManager.safetyTempOff {
            safetyTripped = false
            errorMessage = nil
        }
    }

    // MARK: - Helpers

    private static func locateSMC() -> String? {
        let candidates = [
            Bundle.main.path(forResource: "smc", ofType: nil),
            PrivilegedHelper.smcPath
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Phân tích dòng `  F0Ac  [flt ]  2985 (bytes ...)` hoặc `[fpe2]  2985 (bytes ...)` → số.
    nonisolated static func parseFloat(_ s: String) -> Double {
        guard let close = s.range(of: "]") else { return 0 }
        let rest = s[close.upperBound...].trimmingCharacters(in: .whitespaces)
        let token = rest.split(separator: " ").first.map(String.init) ?? ""
        return Double(token) ?? 0
    }
}
