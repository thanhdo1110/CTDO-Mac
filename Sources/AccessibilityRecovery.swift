import Foundation
import ApplicationServices
import Security

/// Tự khôi phục quyền Accessibility sau khi chữ ký app đổi.
///
/// Bản ad-hoc đổi cdhash mỗi lần build, nên macOS coi đó là app khác. Công tắc
/// trong Cài đặt vẫn hiện là bật, nhưng không áp cho binary mới và hộp thoại
/// "muốn điều khiển máy Mac này" cứ hiện lại.
///
/// Reset entry TCC cũ một lần cho mỗi cdhash, rồi hỏi lại. Cùng một chữ ký thì
/// không reset nữa, nên quyền vừa cấp không bị xoá.
@MainActor
enum AccessibilityRecovery {
    private static let lastResetIdentityKey = "ax_recovery_identity"

    static func handleLaunch() {
        if AXIsProcessTrusted() { return }

        let defaults = UserDefaults.standard
        let bundleURL = Bundle.main.bundleURL
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let fallbackVersion = UpdateManager.currentVersion
        let previousIdentity = defaults.string(forKey: lastResetIdentityKey)

        guard !bundleID.isEmpty else { return }

        DispatchQueue.global(qos: .utility).async {
            let identity = computeIdentity(bundleURL: bundleURL, fallbackVersion: fallbackVersion)
            guard previousIdentity != identity else { return }

            let result = runProcess(
                "/usr/bin/tccutil",
                arguments: ["reset", "Accessibility", bundleID],
                timeout: 5.0
            )
            let ok = (result.exitCode == 0)
            appLog("🔐 AccessibilityRecovery: reset quyền Accessibility cho \(bundleID) (mã \(result.exitCode))")

            DispatchQueue.main.async {
                if ok {
                    UserDefaults.standard.set(identity, forKey: lastResetIdentityKey)
                }
                // Đợi TCC xoá xong rồi mới hỏi lại, tránh prompt bị nuốt.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    guard !AXIsProcessTrusted() else { return }
                    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                    _ = AXIsProcessTrustedWithOptions(options)
                }
            }
        }
    }

    /// cdhash của chữ ký hiện tại. Đổi binary là đổi giá trị này.
    private nonisolated static func computeIdentity(bundleURL: URL, fallbackVersion: String) -> String {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundleURL as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode else {
            return fallbackVersion
        }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, [], &info) == errSecSuccess,
              let dict = info as? [String: Any],
              let unique = dict[kSecCodeInfoUnique as String] as? Data else {
            return fallbackVersion
        }
        return unique.map { String(format: "%02x", $0) }.joined()
    }
}
