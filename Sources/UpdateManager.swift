import Foundation
import AppKit
import Combine

// MARK: - Update Status States

public enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(version: String)
    case updateAvailable(version: String, notes: String, downloadUrl: URL?, htmlUrl: URL?)
    case downloading(progress: Double)
    case extracting
    case readyToRestart
    case failed(String)
}

// MARK: - GitHub Release API Models

struct GitHubRelease: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlUrl: String
    let assets: [GitHubAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlUrl = "html_url"
        case assets
    }
}

struct GitHubAsset: Decodable {
    let name: String
    let browserDownloadUrl: String
    let size: Int?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
        case size
    }
}

struct VersionManifest: Decodable {
    let version: String
    let name: String?
    let notes: String?
    let downloadUrl: String?
    let htmlUrl: String?

    enum CodingKeys: String, CodingKey {
        case version
        case name
        case notes
        case downloadUrl = "download_url"
        case htmlUrl = "html_url"
    }
}

// MARK: - Update Manager

@MainActor
public class UpdateManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    public static let shared = UpdateManager()

    public static let currentVersion: String = {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        return "1.9.8"
    }()

    @Published public var state: UpdateState = .idle
    @Published public var downloadProgress: Double = 0.0
    @Published public var showUpdateModal: Bool = false
    @Published public var showDonateModal: Bool = false
    @Published public var hasNewUpdate: Bool = false
    @Published public var latestVersionString: String = ""
    @Published public var releaseNotes: String = ""
    @Published public var autoCheckEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(autoCheckEnabled, forKey: "hypermac_auto_check_updates")
        }
    }

    private var isChecking: Bool = false
    private var activeDownloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeTempDir: URL?
    private var downloadUrl: URL?
    private var htmlUrl: URL?
    private var downloadRetryCount: Int = 0
    private static let maxDownloadRetries: Int = 2

    private lazy var delegateQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.opensource.hypermac.updater.delegate"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInitiated
        return q
    }()

    public override init() {
        super.init()
        if UserDefaults.standard.object(forKey: "hypermac_auto_check_updates") != nil {
            self.autoCheckEnabled = UserDefaults.standard.bool(forKey: "hypermac_auto_check_updates")
        } else {
            self.autoCheckEnabled = true
        }

        // Silent background update check after 10 seconds on launch (avoid startup spike)
        if autoCheckEnabled && ProcessInfo.processInfo.environment["HYPERMAC_PREVIEW"] != "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                self?.checkForUpdates(silent: true)
            }
        }
    }

    // MARK: - Version Comparison

    public static func isVersion(_ v1: String, greaterThan v2: String) -> Bool {
        let parsed1 = parseVersion(v1)
        let parsed2 = parseVersion(v2)

        let count = max(parsed1.numbers.count, parsed2.numbers.count)
        for i in 0..<count {
            let p1 = i < parsed1.numbers.count ? parsed1.numbers[i] : 0
            let p2 = i < parsed2.numbers.count ? parsed2.numbers[i] : 0
            if p1 > p2 { return true }
            if p1 < p2 { return false }
        }
        // Stable release beats prerelease of identical core version (e.g. 1.9.8 > 1.9.8-beta)
        if parsed1.prerelease == nil && parsed2.prerelease != nil { return true }
        if parsed1.prerelease != nil && parsed2.prerelease == nil { return false }
        if let pre1 = parsed1.prerelease, let pre2 = parsed2.prerelease {
            return pre1.compare(pre2, options: .numeric) == .orderedDescending
        }
        return false
    }

    private static func parseVersion(_ raw: String) -> (numbers: [Int], prerelease: String?) {
        let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: "vV \t\n"))
        let noBuild = trimmed.split(separator: "+", maxSplits: 1).first.map(String.init) ?? trimmed
        let hyphenParts = noBuild.split(separator: "-", maxSplits: 1)
        let core = String(hyphenParts.first ?? "")
        let pre = hyphenParts.count > 1 ? String(hyphenParts[1]) : nil
        let nums = core.split(separator: ".").map { part -> Int in
            let digits = part.prefix(while: { $0.isNumber })
            return Int(digits) ?? 0
        }
        return (nums, pre)
    }

    // MARK: - Check For Updates

    /// Tắt tự động cập nhật từ kho nguồn cũ để bảo vệ nguyên vẹn bản CTDO (CTDOTEAM · Dev by dothanh1110).
    nonisolated public static let updatesDisabled = true

    public var isBusyDownloadingOrInstalling: Bool {
        switch state {
        case .downloading, .extracting, .readyToRestart:
            return true
        default:
            return false
        }
    }

    public func checkForUpdates(silent: Bool = false) {
        if Self.updatesDisabled {
            if !silent {
                self.showUpdateModal = true
                self.state = .failed(tr(
                    "Kiểm tra cập nhật đã bị tắt trong bản build này.",
                    "Update check is disabled in this build."
                ))
            }
            return
        }
        if isBusyDownloadingOrInstalling {
            if !silent { self.showUpdateModal = true }
            return
        }
        if isChecking {
            if !silent { self.showUpdateModal = true }
            return
        }

        isChecking = true
        if !silent {
            self.showUpdateModal = true
        }
        self.state = .checking

        Task {
            defer { self.isChecking = false }

            var lastStatusCode: Int = 0
            var apiUpToDate: (ver: String, notes: String, dl: URL?, html: URL?)? = nil

            // Attempt 1: Standard GitHub Releases API
            let releaseUrl = URL(string: "https://api.github.com/repos/thanhdo1110/CTDO-Mac/releases/latest")!
            var request = URLRequest(url: releaseUrl)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("CTDO-Mac-App", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 8.0

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let httpResp = response as? HTTPURLResponse {
                    lastStatusCode = httpResp.statusCode
                    if httpResp.statusCode == 200 {
                        let decoder = JSONDecoder()
                        let release = try decoder.decode(GitHubRelease.self, from: data)

                        let tagVer = release.tagName
                        let notes = release.body ?? release.name ?? tr(
                            "Bản cập nhật mới dành cho CTDO.",
                            "A new CTDO update is available."
                        )
                        let releasePage = URL(string: release.htmlUrl)

                        // Find zip asset specifically (.zip only, reject .dmg or disk image)
                        let zipAsset = release.assets.first(where: {
                            $0.name.lowercased().hasSuffix(".zip")
                        }) ?? release.assets.first(where: {
                            $0.name.lowercased().contains("ctdo") && !$0.name.lowercased().hasSuffix(".dmg")
                        })
                        let dlUrl = zipAsset.flatMap { URL(string: $0.browserDownloadUrl) }

                        if Self.isVersion(tagVer, greaterThan: Self.currentVersion) {
                            self.handleDiscoveredVersion(
                                latestVer: tagVer,
                                notes: notes,
                                downloadUrl: dlUrl,
                                htmlUrl: releasePage,
                                silent: silent
                            )
                            return
                        }

                        // If API already returned HTTP 200 and matches current version on silent check, skip 2nd call
                        if silent {
                            self.handleDiscoveredVersion(
                                latestVer: tagVer,
                                notes: notes,
                                downloadUrl: dlUrl,
                                htmlUrl: releasePage,
                                silent: silent
                            )
                            return
                        }

                        apiUpToDate = (tagVer, notes, dlUrl, releasePage)
                    }
                }
            } catch {
                appLog("⚠️ GitHub API check failed: \(error.localizedDescription), trying raw fallback...")
            }

            // Attempt 2: Fast raw manifest fallback (raw.githubusercontent.com - no rate limits)
            let manifestUrl = URL(string: "https://raw.githubusercontent.com/thanhdo1110/CTDO-Mac/main/version.json")!
            var manifestReq = URLRequest(url: manifestUrl)
            manifestReq.cachePolicy = .reloadIgnoringLocalCacheData
            manifestReq.timeoutInterval = 8.0

            do {
                let (mData, mResp) = try await URLSession.shared.data(for: manifestReq)
                if let httpResp = mResp as? HTTPURLResponse {
                    lastStatusCode = httpResp.statusCode
                    if httpResp.statusCode == 200 {
                        let decoder = JSONDecoder()
                        let manifest = try decoder.decode(VersionManifest.self, from: mData)

                        let dlUrl = manifest.downloadUrl.flatMap { URL(string: $0) }
                        let pageUrl = manifest.htmlUrl.flatMap { URL(string: $0) }
                            ?? URL(string: "https://github.com/thanhdo1110/CTDO-Mac/releases")
                        let notes = manifest.notes ?? manifest.name ?? tr(
                            "Bản cập nhật mới dành cho CTDO.",
                            "A new CTDO update is available."
                        )

                        self.handleDiscoveredVersion(
                            latestVer: manifest.version,
                            notes: notes,
                            downloadUrl: dlUrl,
                            htmlUrl: pageUrl,
                            silent: silent
                        )
                        return
                    }
                }
            } catch {
                appLog("⚠️ Raw manifest check failed: \(error.localizedDescription)")
            }

            // Manifest unavailable but API succeeded and reported up-to-date
            if let api = apiUpToDate {
                self.handleDiscoveredVersion(
                    latestVer: api.ver,
                    notes: api.notes,
                    downloadUrl: api.dl,
                    htmlUrl: api.html,
                    silent: silent
                )
                return
            }

            // If both failed
            if !silent {
                if lastStatusCode == 404 {
                    self.state = .failed(tr(
                        "Kho lưu trữ GitHub đang ở chế độ Riêng tư hoặc chưa có Release công khai (404).",
                        "GitHub repository is private or has no public release yet (404)."
                    ))
                } else if lastStatusCode == 403 {
                    self.state = .failed(tr(
                        "Bị giới hạn tần suất truy vấn từ GitHub API (403). Vui lòng thử lại sau ít phút.",
                        "GitHub API rate limit reached (403). Please try again in a few minutes."
                    ))
                } else {
                    self.state = .failed(tr(
                        "Không thể kết nối đến máy chủ GitHub. Vui lòng kiểm tra lại kết nối mạng.",
                        "Unable to reach GitHub servers. Please check your network connection."
                    ))
                }
            } else {
                self.state = .idle
            }
        }
    }

    private func handleDiscoveredVersion(
        latestVer: String,
        notes: String,
        downloadUrl: URL?,
        htmlUrl: URL?,
        silent: Bool
    ) {
        let cleanVer = latestVer.trimmingCharacters(in: CharacterSet(charactersIn: "vV \t\n"))
        self.latestVersionString = cleanVer
        self.releaseNotes = notes
        self.downloadUrl = downloadUrl
        self.htmlUrl = htmlUrl

        if Self.isVersion(cleanVer, greaterThan: Self.currentVersion) {
            self.hasNewUpdate = true
            self.state = .updateAvailable(
                version: cleanVer,
                notes: notes,
                downloadUrl: downloadUrl,
                htmlUrl: htmlUrl
            )
            if !silent {
                self.showUpdateModal = true
            }
            appLog("✨ UpdateManager: New update available: \(latestVer) (Current: \(Self.currentVersion))")
        } else {
            self.hasNewUpdate = false
            self.state = .upToDate(version: Self.currentVersion)
            appLog("✅ UpdateManager: Already up to date: \(Self.currentVersion)")
        }
    }

    // MARK: - Download & Automatic Installation

    public func startUpdate() {
        if Self.updatesDisabled { return }
        guard !isBusyDownloadingOrInstalling else { return }
        guard let url = downloadUrl else {
            if let html = htmlUrl ?? URL(string: "https://github.com/thanhdo1110/CTDO-Mac/releases") {
                NSWorkspace.shared.open(html)
            }
            return
        }

        self.downloadRetryCount = 0
        self.state = .downloading(progress: 0.0)
        self.downloadProgress = 0.0
        self.performDownloadAttempt(baseUrl: url)
    }

    public func cancelDownload() {
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadSession = nil
        if let dir = activeTempDir {
            try? FileManager.default.removeItem(at: dir)
            activeTempDir = nil
        }
        if case .downloading = state {
            state = .idle
        }
    }

    private func performDownloadAttempt(baseUrl: URL) {
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadSession = nil

        var targetUrl = baseUrl
        if downloadRetryCount > 0, var comps = URLComponents(url: baseUrl, resolvingAgainstBaseURL: false) {
            var items = comps.queryItems ?? []
            items.append(URLQueryItem(name: "retry", value: "\(downloadRetryCount)_\(Int(Date().timeIntervalSince1970))"))
            comps.queryItems = items
            if let bustUrl = comps.url { targetUrl = bustUrl }
        }

        let config = URLSessionConfiguration.ephemeral
        if downloadRetryCount > 0 {
            config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        }
        let session = URLSession(configuration: config, delegate: self, delegateQueue: delegateQueue)
        self.activeDownloadSession = session

        var req = URLRequest(url: targetUrl)
        req.setValue("CTDO-Mac-App", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 30.0
        let task = session.downloadTask(with: req)
        self.activeDownloadTask = task
        task.resume()
        appLog("🚀 UpdateManager: Downloading update from \(targetUrl) (attempt \(downloadRetryCount + 1))")
    }

    public func openReleasePage() {
        if let url = htmlUrl ?? URL(string: "https://github.com/thanhdo1110/CTDO-Mac/releases") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - URLSessionDownloadDelegate

    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let progress = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
            Task { @MainActor in
                self.downloadProgress = progress
                self.state = .downloading(progress: progress)
            }
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
        guard status == 200 else {
            Task { @MainActor in
                if (status == 502 || status == 503 || status == 504) && self.downloadRetryCount < Self.maxDownloadRetries,
                   let baseUrl = self.downloadUrl {
                    self.downloadRetryCount += 1
                    appLog("⚠️ UpdateManager: GitHub CDN returned HTTP \(status), retrying (\(self.downloadRetryCount)/\(Self.maxDownloadRetries))...")
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    self.performDownloadAttempt(baseUrl: baseUrl)
                    return
                }
                self.state = .failed(tr(
                    "Máy chủ GitHub trả về mã lỗi \(status). Bản cập nhật chưa được tải, app hiện tại vẫn nguyên vẹn.",
                    "GitHub returned HTTP \(status). Download aborted; your current app is untouched."
                ))
            }
            return
        }

        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("HyperMacUpdate-\(UUID().uuidString)", isDirectory: true)
        let tempZip = workDir.appendingPathComponent("HyperMac_update.zip")

        do {
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
            let attrs = try fm.attributesOfItem(atPath: location.path)
            let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
            // HTML error page / empty file would be a few KB at most.
            guard size > 100_000 else {
                try? fm.removeItem(at: workDir)
                Task { @MainActor in
                    self.state = .failed(tr(
                        "Tệp cập nhật tải về không hợp lệ (\(size / 1024) KB). Có thể Release chưa đính kèm HyperMac.zip.",
                        "Downloaded update is invalid (\(size / 1024) KB). Release may be missing HyperMac.zip."
                    ))
                }
                return
            }

            try fm.moveItem(at: location, to: tempZip)
            Task { @MainActor in
                self.activeTempDir = workDir
                self.state = .extracting
                self.stageAndInstall(workDir: workDir, zipPath: tempZip.path)
            }
        } catch {
            try? fm.removeItem(at: workDir)
            Task { @MainActor in
                self.state = .failed(tr(
                    "Lỗi lưu tệp cập nhật: \(error.localizedDescription)",
                    "Failed to save update file: \(error.localizedDescription)"
                ))
            }
        }
    }

    nonisolated public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        session.finishTasksAndInvalidate()
        Task { @MainActor in
            if self.activeDownloadSession === session {
                self.activeDownloadSession = nil
                self.activeDownloadTask = nil
            }
            if let error = error {
                let nsErr = error as NSError
                if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                    return
                }
                self.state = .failed(tr(
                    "Lỗi tải bản cập nhật: \(error.localizedDescription)",
                    "Download failed: \(error.localizedDescription)"
                ))
            }
        }
    }

    // MARK: - Stage & Validate (KHÔNG đụng vào app đang chạy)

    /// Giải nén + kiểm tra gói cập nhật TRƯỚC khi thoát app.
    /// Nếu zip hỏng/không phải HyperMac, app đang chạy vẫn nguyên vẹn.
    private func stageAndInstall(workDir: URL, zipPath: String) {
        let stagingDir = workDir.appendingPathComponent("staging", isDirectory: true)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            try? fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

            let ditto = runProcess(
                "/usr/bin/ditto",
                arguments: ["-x", "-k", zipPath, stagingDir.path],
                timeout: 45.0
            )
            guard ditto.exitCode == 0 else {
                try? fm.removeItem(at: workDir)
                DispatchQueue.main.async {
                    self?.activeTempDir = nil
                    self?.state = .failed(tr(
                        "Tệp cập nhật bị hỏng hoặc không phải ZIP hợp lệ. App hiện tại không bị ảnh hưởng.",
                        "Update archive is corrupted or invalid ZIP. Your current app is untouched."
                    ))
                }
                return
            }

            let appPath = stagingDir.appendingPathComponent("HyperMac.app").path
            let binaryPath = appPath + "/Contents/MacOS/HyperMac"
            let bundleID = Bundle(path: appPath)?.bundleIdentifier

            guard fm.fileExists(atPath: binaryPath), bundleID == "com.opensource.hypermac" else {
                try? fm.removeItem(at: workDir)
                DispatchQueue.main.async {
                    self?.activeTempDir = nil
                    self?.state = .failed(tr(
                        "Gói cập nhật không chứa HyperMac.app hợp lệ. App hiện tại không bị ảnh hưởng.",
                        "Update archive does not contain a valid HyperMac.app. Current app is untouched."
                    ))
                }
                return
            }

            DispatchQueue.main.async {
                self?.performInPlaceUpdate(workDir: workDir, stagedAppPath: appPath)
            }
        }
    }

    // MARK: - In-Place Atomic Replacement & Relaunch

    private func performInPlaceUpdate(workDir: URL, stagedAppPath: String) {
        let currentPid = ProcessInfo.processInfo.processIdentifier
        let updaterScriptPath = workDir.appendingPathComponent("hypermac_in_place_updater.sh").path

        let bundlePath = Bundle.main.bundleURL.path
        let appPath = bundlePath.hasSuffix(".app") ? bundlePath : "/Applications/HyperMac.app"
        let parentDir = (appPath as NSString).deletingLastPathComponent
        let newPath = (parentDir as NSString).appendingPathComponent(".HyperMac.new")
        let backupPath = (parentDir as NSString).appendingPathComponent(".HyperMac.bak")
        let logDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/HyperMac").path
        let logFile = (logDir as NSString).appendingPathComponent("updater.log")

        let script = """
        #!/bin/bash
        mkdir -p "\(logDir)"
        exec > "\(logFile)" 2>&1

        echo "🔄 HyperMac Updater started for PID \(currentPid)..."
        PID="\(currentPid)"
        APP="\(appPath)"
        NEW="\(newPath)"
        BAK="\(backupPath)"
        STAGED="\(stagedAppPath)"
        WORKDIR="\(workDir.path)"

        # 1. Chờ app thoát hẳn
        while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done
        sleep 0.4
        echo "🛑 Current instance exited."

        # 2. Copy sang thư mục tạm cạnh app (cùng volume → mv là atomic)
        rm -rf "$NEW"
        if ! cp -R "$STAGED" "$NEW"; then
            echo "❌ cp thất bại, giữ nguyên app cũ."
            rm -rf "$NEW" "$WORKDIR"
            open "$APP"
            exit 1
        fi
        if [ ! -x "$NEW/Contents/MacOS/HyperMac" ]; then
            echo "❌ Binary không tồn tại, giữ nguyên app cũ."
            rm -rf "$NEW" "$WORKDIR"
            open "$APP"
            exit 1
        fi
        xattr -cr "$NEW" 2>/dev/null || true

        # 3. Đổi chỗ có backup để rollback nếu lỗi
        rm -rf "$BAK"
        if [ -d "$APP" ]; then mv "$APP" "$BAK"; fi
        if mv "$NEW" "$APP"; then
            echo "✅ Đã cài bản mới."
            open "$APP"
            sleep 4
            rm -rf "$BAK"
        else
            echo "❌ mv thất bại, rollback."
            rm -rf "$APP"
            if [ -d "$BAK" ]; then mv "$BAK" "$APP"; fi
            open "$APP"
        fi

        # 4. Dọn dẹp toàn bộ thư mục tạm
        rm -rf "$WORKDIR"
        echo "✅ Update complete."
        """

        do {
            try script.write(toFile: updaterScriptPath, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: updaterScriptPath)

            let updateProcess = Process()
            updateProcess.executableURL = URL(fileURLWithPath: "/bin/bash")
            updateProcess.arguments = [updaterScriptPath]
            updateProcess.standardInput = FileHandle.nullDevice
            try updateProcess.run()

            self.state = .readyToRestart
            appLog("✨ UpdateManager: Updater script launched. Quitting current application...")

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                NSApplication.shared.terminate(nil)
            }
        } catch {
            try? FileManager.default.removeItem(at: workDir)
            self.activeTempDir = nil
            self.state = .failed(tr(
                "Không thể khởi động tiến trình cập nhật: \(error.localizedDescription)",
                "Failed to launch updater process: \(error.localizedDescription)"
            ))
        }
    }
}
