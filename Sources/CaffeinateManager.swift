import Foundation
import IOKit
import IOKit.pwr_mgt
import AppKit
import Combine

public enum CaffeinateDuration: Int, CaseIterable, Identifiable {
    case indefinite = 0
    case min15 = 900
    case min30 = 1800
    case hour1 = 3600
    case hour2 = 7200

    public var id: Int { self.rawValue }

    public var title: String {
        switch self {
        case .indefinite: return tr("Vô hạn", "Infinite")
        case .min15: return "15m"
        case .min30: return "30m"
        case .hour1: return "1h"
        case .hour2: return "2h"
        }
    }
}

// MARK: - Caffeinate Manager (Native Apple IOKit Keep-Awake)

@MainActor
public class CaffeinateManager: ObservableObject {
    public static let shared = CaffeinateManager()

    @Published public var isActive: Bool = false
    @Published public var selectedDuration: CaffeinateDuration = .indefinite
    @Published public var remainingSeconds: Int = 0
    @Published public var remainingFormatted: String = ""

    private var assertionID: IOPMAssertionID = 0
    private var countdownTimer: Timer?
    private var expiryWorkItem: DispatchWorkItem?
    private var endDate: Date?
    private var isPopoverVisible: Bool = false
    private var terminateObserver: NSObjectProtocol?

    private init() {
        // Register cleanup on app quit so assertion is never leaked
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.disable()
            }
        }
    }

    deinit {
        countdownTimer?.invalidate()
        expiryWorkItem?.cancel()
        if let observer = terminateObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
        }
    }

    /// Only run the 1s UI countdown timer while the popover is open; when closed use a single one-shot deadline wakeup (0 idle CPU!).
    public func setPopoverVisible(_ visible: Bool) {
        isPopoverVisible = visible
        syncCountdownTimer()
    }

    public func toggle() {
        if isActive {
            disable()
        } else {
            enable(duration: selectedDuration)
        }
    }

    public func enable(duration: CaffeinateDuration = .indefinite) {
        self.selectedDuration = duration

        if assertionID == 0 {
            let type = kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
            let reason = "CTDO Keep-Awake (Anti-Sleep)" as CFString
            var newID: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                type,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &newID
            )
            if result == kIOReturnSuccess {
                assertionID = newID
                appLog("☕️ CaffeinateManager: Native IOKit display assertion active (ID: \(assertionID))")
            } else {
                appLog("⚠️ CaffeinateManager: Failed to create assertion (Error: \(result))")
                self.isActive = false
                return
            }
        }

        self.isActive = true
        if duration == .indefinite {
            self.endDate = nil
            self.remainingSeconds = 0
        } else {
            self.endDate = Date().addingTimeInterval(TimeInterval(duration.rawValue))
            self.remainingSeconds = duration.rawValue
        }
        updateRemainingFormatted()
        scheduleExpiryWorkItem()
        syncCountdownTimer()
    }

    public func disable() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        expiryWorkItem?.cancel()
        expiryWorkItem = nil
        endDate = nil

        if assertionID != 0 {
            let res = IOPMAssertionRelease(assertionID)
            appLog("☕️ CaffeinateManager: Display assertion released (Result: \(res == kIOReturnSuccess))")
            assertionID = 0
        }

        self.isActive = false
        self.remainingSeconds = 0
        self.remainingFormatted = ""
    }

    public func setDuration(_ duration: CaffeinateDuration) {
        self.selectedDuration = duration
        if isActive {
            enable(duration: duration)
        }
    }

    private func scheduleExpiryWorkItem() {
        expiryWorkItem?.cancel()
        expiryWorkItem = nil
        guard isActive, let endDate else { return }
        let remaining = max(0, endDate.timeIntervalSinceNow)
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleTimerExpired()
            }
        }
        expiryWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    private func syncCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        guard isActive, let endDate else { return }

        // Immediately refresh remaining display when popover opens
        let left = Int(ceil(endDate.timeIntervalSinceNow))
        if left <= 0 {
            handleTimerExpired()
            return
        }
        if left != remainingSeconds {
            remainingSeconds = left
            updateRemainingFormatted()
        }

        guard isPopoverVisible else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    private func tick() {
        guard isActive, let endDate else { return }
        let left = Int(ceil(endDate.timeIntervalSinceNow))
        if left > 0 {
            if left != remainingSeconds {
                remainingSeconds = left
                updateRemainingFormatted()
            }
        } else {
            handleTimerExpired()
        }
    }

    private func handleTimerExpired() {
        guard isActive else { return }
        disable()
        let body = tr(
            "Hết thời gian hẹn giờ giữ màn hình. Màn hình đã trở lại chế độ ngủ bình thường của macOS.",
            "Keep-awake timer ended. Display sleep has returned to normal macOS settings."
        ).replacingOccurrences(of: "\"", with: "\\\"")
        let title = tr("☕️ Chống sleep màn kết thúc", "☕️ Keep-Awake Finished")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "display notification \"\(body)\" with title \"\(title)\""
        DispatchQueue.global(qos: .utility).async {
            _ = runProcess("/usr/bin/osascript", arguments: ["-e", script], timeout: 5)
        }
    }

    private func updateRemainingFormatted() {
        if selectedDuration == .indefinite {
            remainingFormatted = "∞"
            return
        }
        let hours = remainingSeconds / 3600
        let minutes = (remainingSeconds % 3600) / 60
        let seconds = remainingSeconds % 60
        if hours > 0 {
            remainingFormatted = String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            remainingFormatted = String(format: "%02d:%02d", minutes, seconds)
        }
    }
}
