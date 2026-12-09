import Foundation
import AppKit
import ServiceManagement

/// Native macOS 14+ Launch at Login backed strictly by `SMAppService.mainApp`
/// (zero `System Events` Automation TCC prompts and zero off-main-thread AppleScript).
@MainActor
public class LaunchAtLoginManager: ObservableObject {
    public static let shared = LaunchAtLoginManager()

    @Published public var isEnabled: Bool = false

    private let serialQueue = DispatchQueue(label: "com.opensource.hypermac.launchatlogin", qos: .utility)

    private init() {
        let status = SMAppService.mainApp.status
        self.isEnabled = (status == .enabled)
        UserDefaults.standard.set(self.isEnabled, forKey: "launch_at_login_enabled")
    }

    public func setEnabled(_ enabled: Bool) {
        self.isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "launch_at_login_enabled")

        serialQueue.async { [weak self] in
            do {
                let status = SMAppService.mainApp.status
                if enabled {
                    if status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } else {
                    if status == .enabled || status == .requiresApproval {
                        try SMAppService.mainApp.unregister()
                    }
                }
            } catch {
                appLog("⚠️ SMAppService setEnabled(\(enabled)): \(error.localizedDescription)")
            }

            let actual = (SMAppService.mainApp.status == .enabled)
            DispatchQueue.main.async {
                guard let self else { return }
                if self.isEnabled != actual { self.isEnabled = actual }
                UserDefaults.standard.set(actual, forKey: "launch_at_login_enabled")
            }
        }
    }

    public func checkSystemStatus() {
        let actual = (SMAppService.mainApp.status == .enabled)
        if self.isEnabled != actual {
            self.isEnabled = actual
        }
        UserDefaults.standard.set(actual, forKey: "launch_at_login_enabled")
    }
}

