import Foundation
import AppKit
import CoreGraphics
import ApplicationServices
import Combine

// MARK: - Permissions Manager (Centralized TCC & System Permissions Hub)

@MainActor
public class PermissionsManager: ObservableObject {
    public static let shared = PermissionsManager()

    @Published public var hasAccessibility: Bool = false
    @Published public var hasScreenCapture: Bool = false
    @Published public var hasSMCHelper: Bool = false
    @Published public var hasBluetooth: Bool = false
    @Published public var helperVersion: Int = 0

    @Published public var isExpanded: Bool = false
    @Published public var isProbing: Bool = false

    private var pollTimer: Timer?
    private var isPopoverVisible = false
    private var hadMissingRequired = false
    private var activeObserver: NSObjectProtocol?
    private var cancellables: Set<AnyCancellable> = []

    public var allGranted: Bool {
        hasAccessibility && hasScreenCapture && hasSMCHelper
    }

    public var requiredGranted: Bool {
        hasAccessibility
    }

    public var missingCount: Int {
        var count = 0
        if !hasAccessibility { count += 1 }
        if !hasScreenCapture { count += 1 }
        if !hasSMCHelper { count += 1 }
        return count
    }

    private init() {
        refreshStatus()
        hadMissingRequired = !hasAccessibility
        if !hasAccessibility {
            self.isExpanded = true
        }

        // Stay automatically synced with BatteryManager's async helper verification!
        BatteryManager.shared.$isHelperInstalled
            .receive(on: RunLoop.main)
            .sink { [weak self] installed in
                guard let self else { return }
                if self.hasSMCHelper != installed {
                    self.hasSMCHelper = installed
                    self.syncPollingTimer()
                }
            }
            .store(in: &cancellables)

        BatteryManager.shared.$helperVersion
            .receive(on: RunLoop.main)
            .sink { [weak self] ver in
                if self?.helperVersion != ver { self?.helperVersion = ver }
            }
            .store(in: &cancellables)

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshStatus()
            }
        }
    }

    deinit {
        pollTimer?.invalidate()
        if let observer = activeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public func setPopoverVisible(_ visible: Bool) {
        isPopoverVisible = visible
        if visible {
            refreshStatus()
        }
        syncPollingTimer()
    }

    private func syncPollingTimer() {
        // Stop polling immediately when popover is closed OR all core permissions are granted (0 wasted ticks!).
        guard isPopoverVisible && !allGranted else {
            pollTimer?.invalidate()
            pollTimer = nil
            return
        }
        guard pollTimer == nil else { return }
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshStatus()
            }
        }
        t.tolerance = 0.4
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    // MARK: - Live Permission Checks

    public func refreshStatus() {
        let axTrusted = AXIsProcessTrusted()
        if self.hasAccessibility != axTrusted {
            self.hasAccessibility = axTrusted
        }

        let screenTrusted = CGPreflightScreenCaptureAccess()
        if self.hasScreenCapture != screenTrusted {
            self.hasScreenCapture = screenTrusted
        }

        let smcInstalled = BatteryManager.shared.isHelperInstalled
        if self.hasSMCHelper != smcInstalled {
            self.hasSMCHelper = smcInstalled
        }
        if self.helperVersion != BatteryManager.shared.helperVersion {
            self.helperVersion = BatteryManager.shared.helperVersion
        }

        // Bluetooth Sleep Guard uses IOBluetooth bridge (not CBCentralManager), so check real bridge availability
        let btAvailable = BluetoothManager.shared.isAvailable
        if self.hasBluetooth != btAvailable {
            self.hasBluetooth = btAvailable
        }

        // Auto-collapse once user grants the missing Accessibility permission
        if hadMissingRequired && axTrusted {
            hadMissingRequired = false
            self.isExpanded = false
        }

        syncPollingTimer()
    }

    // MARK: - Deep Probe

    public func runDeepProbe() {
        guard !isProbing else { return }
        self.isProbing = true
        BatteryManager.shared.checkHelperStatus { [weak self] _ in
            self?.refreshStatus()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self?.isProbing = false
            }
        }
    }

    // MARK: - Actions

    public func openAccessibilitySettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openScreenCaptureSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    public func installSMCHelper() {
        BatteryManager.shared.installHelper(enableProtectionOnSuccess: false) { [weak self] _ in
            self?.refreshStatus()
        }
    }

    public func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
            NSWorkspace.shared.open(url)
        }
    }
}

