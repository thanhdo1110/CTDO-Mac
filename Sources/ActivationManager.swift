import Foundation
import AppKit
import Combine

// MARK: - Community Activation Manager (Zalo Group Onboarding)

@MainActor
public final class ActivationManager: ObservableObject {
    public static let shared = ActivationManager()

    public static let zaloGroupURL = URL(string: "https://github.com/thanhdo1110/CTDO-Mac")!
    private static let validActivationKey = "happy"
    private static let userDefaultsKey = "hypermac_activated_v1"

    @Published public var isActivated: Bool = false
    @Published public var inputKey: String = ""
    @Published public var errorMessage: String? = nil
    @Published public var isSuccess: Bool = false

    private var cachedZaloQRImage: NSImage?
    private var didAttemptQRLoad: Bool = false

    private init() {
        self.isActivated = checkActivationStatus()
    }

    // MARK: - Check Permanent Activation

    public func checkActivationStatus() -> Bool {
        // Local build: skip the Zalo activation key gate.
        return true
    }

    // MARK: - Validate Key

    @discardableResult
    public func submitKey() -> Bool {
        let clean = inputKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if clean == Self.validActivationKey {
            self.errorMessage = nil
            self.isSuccess = true
            NSSound(named: "Glass")?.play()

            UserDefaults.standard.set(true, forKey: Self.userDefaultsKey)
            saveBackupLicenseFiles()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self.isActivated = true
            }
            return true
        } else {
            self.errorMessage = tr(
                "Mã kích hoạt chưa đúng. Hãy kiểm tra tin nhắn ghim trong nhóm Zalo!",
                "Invalid activation key. Please check the pinned message in the Zalo group!"
            )
            NSSound(named: "Basso")?.play()
            return false
        }
    }

    // MARK: - Reset (For Testing Only)

    public func resetActivationForTesting() {
        self.isActivated = false
        self.isSuccess = false
        self.inputKey = ""
        self.errorMessage = nil
        UserDefaults.standard.removeObject(forKey: Self.userDefaultsKey)

        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let licenseFile = appSupport.appendingPathComponent("HyperMac/.license_v1")
            try? FileManager.default.removeItem(at: licenseFile)
        }
        let homeMarker = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".hypermac_activated")
        try? FileManager.default.removeItem(at: homeMarker)
    }

    // MARK: - Save Backup License Files

    private func saveBackupLicenseFiles() {
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let dir = appSupport.appendingPathComponent("HyperMac", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let licenseFile = dir.appendingPathComponent(".license_v1")
            try? "activated_lifetime".write(to: licenseFile, atomically: true, encoding: .utf8)
        }

        let homeMarker = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".hypermac_activated")
        try? "activated_lifetime".write(to: homeMarker, atomically: true, encoding: .utf8)
    }

    // MARK: - Open Zalo Group

    public func openZaloGroup() {
        NSWorkspace.shared.open(Self.zaloGroupURL)
    }

    // MARK: - QR Code Asset Loader (cached)

    public func getZaloQRImage() -> NSImage? {
        if didAttemptQRLoad { return cachedZaloQRImage }
        didAttemptQRLoad = true
        return nil
    }
}
