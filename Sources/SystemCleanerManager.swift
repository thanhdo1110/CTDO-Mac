import Foundation
import AppKit
import SwiftUI
import Combine

// MARK: - Models

public struct JunkCategoryItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let icon: String
    public let iconColor: Color
    public var sizeBytes: Int64
    public var fileCount: Int
    public var isSelected: Bool
    public let directoryURLs: [URL]

    public var sizeFormatted: String {
        SystemCleanerManager.formatBytes(sizeBytes)
    }

    public var localizedTitle: String {
        switch id {
        case "caches": return tr("Bộ nhớ đệm ứng dụng & web", "App & Web Caches")
        case "logs": return tr("Nhật ký & Báo cáo lỗi", "Logs & Crash Reports")
        case "trash": return tr("Thùng rác hệ thống (Trash)", "System Trash")
        case "developer": return tr("Dữ liệu rác lập trình viên (Xcode)", "Developer Junk (Xcode)")
        default: return title
        }
    }

    public var localizedSubtitle: String {
        switch id {
        case "caches": return tr("Cache Chrome, Safari, Spotify, Zalo, Adobe...", "Cache from Chrome, Safari, Spotify, Adobe...")
        case "logs": return tr("Các tệp .log, .crash tích tụ lâu ngày", "Accumulated .log and .crash files")
        case "trash": return tr("Các tệp đang nằm chờ dọn dẹp trong Thùng rác", "Files waiting in the Trash")
        case "developer": return tr("DerivedData và bộ nhớ build tạm", "DerivedData and build artifacts")
        default: return subtitle
        }
    }

    public static func == (lhs: JunkCategoryItem, rhs: JunkCategoryItem) -> Bool {
        lhs.id == rhs.id && lhs.sizeBytes == rhs.sizeBytes && lhs.isSelected == rhs.isSelected && lhs.fileCount == rhs.fileCount
    }
}

public struct LeftoverFileItem: Identifiable, Equatable, Sendable {
    public let id: UUID = UUID()
    public let categoryName: String
    public let url: URL
    public let sizeBytes: Int64
    public var isSelected: Bool

    public var sizeFormatted: String {
        SystemCleanerManager.formatBytes(sizeBytes)
    }

    public var localizedCategoryName: String {
        switch categoryName {
        case "Bộ nhớ đệm (Caches)": return tr("Bộ nhớ đệm (Caches)", "App Caches")
        case "Cài đặt (Preferences)": return tr("Cài đặt (Preferences)", "Preferences")
        case "Trạng thái lưu (Saved State)": return tr("Trạng thái lưu (Saved State)", "Saved Application State")
        case "Nhật ký (Logs)": return tr("Nhật ký (Logs)", "Logs & Diagnostics")
        case "Application Support": return "Application Support"
        default: return categoryName
        }
    }

    public static func == (lhs: LeftoverFileItem, rhs: LeftoverFileItem) -> Bool {
        lhs.id == rhs.id && lhs.isSelected == rhs.isSelected && lhs.sizeBytes == rhs.sizeBytes
    }
}

public struct InstalledAppItem: Identifiable, Equatable, Sendable {
    public let id: String // Bundle ID or path
    public let name: String
    public let bundleID: String
    public let appURL: URL
    public var appSizeBytes: Int64
    public var leftovers: [LeftoverFileItem] = []
    public var isInspectingLeftovers: Bool = false

    public var totalSizeBytes: Int64 {
        appSizeBytes + leftovers.filter { $0.isSelected }.reduce(0) { $0 + $1.sizeBytes }
    }

    public var totalSizeFormatted: String {
        SystemCleanerManager.formatBytes(totalSizeBytes)
    }

    public var icon: NSImage {
        SystemCleanerManager.cachedIcon(forPath: appURL.path)
    }

    public static func == (lhs: InstalledAppItem, rhs: InstalledAppItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.totalSizeBytes == rhs.totalSizeBytes &&
        lhs.leftovers.count == rhs.leftovers.count &&
        lhs.isInspectingLeftovers == rhs.isInspectingLeftovers
    }
}

public struct LargeFileItem: Identifiable, Equatable, Sendable {
    public let id: UUID = UUID()
    public let name: String
    public let url: URL
    public let sizeBytes: Int64
    public let modificationDate: Date
    public let kind: String

    public var sizeFormatted: String {
        SystemCleanerManager.formatBytes(sizeBytes)
    }

    public var relativeDateFormatted: String {
        let elapsed = Date().timeIntervalSince(modificationDate)
        if elapsed < 86400 {
            return tr("Hôm nay", "Today")
        } else if elapsed < 86400 * 30 {
            let days = Int(elapsed / 86400)
            return tr("\(days) ngày trước", "\(days)d ago")
        } else if elapsed < 86400 * 365 {
            let months = Int(elapsed / (86400 * 30))
            return tr("\(months) tháng trước", "\(months)mo ago")
        } else {
            let years = Int(elapsed / (86400 * 365))
            return tr("\(years) năm trước", "\(years)y ago")
        }
    }

    public var icon: NSImage {
        SystemCleanerManager.cachedIcon(forPath: url.path)
    }

    public static func == (lhs: LargeFileItem, rhs: LargeFileItem) -> Bool {
        lhs.id == rhs.id && lhs.sizeBytes == rhs.sizeBytes
    }
}

// MARK: - System Cleaner Manager Singleton

@MainActor
public class SystemCleanerManager: ObservableObject {
    public static let shared = SystemCleanerManager()

    /// Bounded icon cache (cleared when popover closes to reclaim RAM).
    nonisolated(unsafe) private static let iconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 48
        return cache
    }()

    nonisolated static func cachedIcon(forPath path: String) -> NSImage {
        let key = path as NSString
        if let cached = iconCache.object(forKey: key) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 32, height: 32)
        iconCache.setObject(icon, forKey: key)
        return icon
    }

    // Sub-segment navigation: 0: Dọn rác, 1: Gỡ ứng dụng, 2: Tệp lớn
    @Published public var selectedSection: Int = 0

    // 1. System Junk State
    @Published public var junkCategories: [JunkCategoryItem] = []
    @Published public var isScanningJunk: Bool = false
    @Published public var isCleaningJunk: Bool = false
    @Published public var totalJunkBytes: Int64 = 0
    @Published public var cleanedMessage: String? = nil
    @Published public var lastCleanedTimestamp: Date? = nil

    public var selectedJunkBytes: Int64 {
        junkCategories.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    // 2. App Uninstaller State
    @Published public var installedApps: [InstalledAppItem] = []
    @Published public var isScanningApps: Bool = false
    @Published public var appSearchQuery: String = ""
    @Published public var selectedApp: InstalledAppItem? = nil
    @Published public var isUninstalling: Bool = false
    @Published public var uninstallMessage: String? = nil
    @Published public var uninstallDidWarn: Bool = false

    // 3. Large Files State
    @Published public var largeFiles: [LargeFileItem] = []
    @Published public var isScanningLargeFiles: Bool = false
    @Published public var largeFileThresholdMB: Int = 200
    @Published public var largeFileMessage: String? = nil

    private var inspectGeneration: UInt64 = 0
    private var largeFilesGeneration: UInt64 = 0
    private var toastToken: UInt64 = 0

    nonisolated private static let protectedCachePrefixes: [String] = [
        "com.apple.", "CloudKit", "FamilyCircle", "GeoServices",
        "Homebrew", "org.swift.", "go-build", "pip", "pnpm", "yarn", "npm",
        "com.opensource.hypermac"
    ]

    nonisolated private static let genericAppSubnames: Set<String> = [
        "app", "apps", "client", "desktop", "macos", "helper", "agent",
        "notes", "player", "music", "chat", "mail", "video", "photo",
        "browser", "editor", "reader", "viewer", "studio", "updater", "launcher"
    ]

    private init() {
        setupDefaultJunkCategories()
    }

    /// Release large scan lists & decoded icons when popover closes to keep idle RAM well under 100 MB.
    public func releaseTransientMemory() {
        if !isScanningApps && !isUninstalling && selectedApp == nil {
            installedApps.removeAll(keepingCapacity: false)
        }
        if !isScanningLargeFiles {
            largeFiles.removeAll(keepingCapacity: false)
        }
        Self.iconCache.removeAllObjects()
    }

    // MARK: - Utilities

    nonisolated public static func formatBytes(_ bytes: Int64) -> String {
        let b = Double(max(0, bytes))
        if b >= 1024 * 1024 * 1024 {
            return String(format: "%.2f GB", b / (1024 * 1024 * 1024))
        } else if b >= 1024 * 1024 {
            return String(format: "%.1f MB", b / (1024 * 1024))
        } else if b >= 1024 {
            return String(format: "%.0f KB", b / 1024)
        } else {
            return "\(max(0, bytes)) B"
        }
    }

    nonisolated private static func escapeAppleScriptString(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// 64-bit native directory size via FileManager enumerator (fast, zero subprocesses, never overflows 32-bit int).
    nonisolated private static func calculateSize(at url: URL) -> (bytes: Int64, files: Int) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return (0, 0) }

        if !isDir.boolValue {
            let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
            let size = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
            return (size, 1)
        }

        // For large .app bundles or directories, `du -sk` in C is fastest and respects APFS clones/hardlinks accurately.
        let (out, code) = runProcess("/usr/bin/du", arguments: ["-sk", url.path], timeout: 10.0)
        if code == 0,
           let kbStr = out.split(separator: "\t").first,
           let kb = Int64(kbStr.trimmingCharacters(in: .whitespacesAndNewlines)),
           kb >= 0 {
            return (kb * 1024, 1)
        }

        // Fallback: native 64-bit Swift enumerator
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return (0, 0) }

        var total: Int64 = 0
        var count = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true {
                total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                count += 1
            }
        }
        return (total, count)
    }

    // MARK: - SECTION 1: SYSTEM JUNK CLEANER

    private func setupDefaultJunkCategories() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let cachesURL = home.appendingPathComponent("Library/Caches")
        let logsURL = home.appendingPathComponent("Library/Logs")
        let trashURL = home.appendingPathComponent(".Trash")
        let derivedDataURL = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")

        self.junkCategories = [
            JunkCategoryItem(
                id: "caches",
                title: "Bộ nhớ đệm ứng dụng & web",
                subtitle: "Cache Chrome, Safari, Spotify, Zalo, Adobe...",
                icon: "globe.americas.fill",
                iconColor: .secondary,
                sizeBytes: 0,
                fileCount: 0,
                isSelected: true,
                directoryURLs: [cachesURL]
            ),
            JunkCategoryItem(
                id: "logs",
                title: "Nhật ký & Báo cáo lỗi",
                subtitle: "Các tệp .log, .crash tích tụ lâu ngày",
                icon: "doc.text.fill",
                iconColor: .secondary,
                sizeBytes: 0,
                fileCount: 0,
                isSelected: true,
                directoryURLs: [logsURL]
            ),
            JunkCategoryItem(
                id: "trash",
                title: "Thùng rác hệ thống (Trash)",
                subtitle: "Các tệp đang nằm chờ dọn dẹp trong Thùng rác",
                icon: "trash.fill",
                iconColor: .secondary,
                sizeBytes: 0,
                fileCount: 0,
                isSelected: true,
                directoryURLs: [trashURL]
            ),
            JunkCategoryItem(
                id: "developer",
                title: "Dữ liệu rác lập trình viên (Xcode)",
                subtitle: "DerivedData và bộ nhớ build tạm",
                icon: "hammer.fill",
                iconColor: .secondary,
                sizeBytes: 0,
                fileCount: 0,
                // Opt-in by default so developers don't accidentally wipe active Xcode builds
                isSelected: false,
                directoryURLs: [derivedDataURL]
            )
        ]
    }

    /// 64-bit native Trash size (eliminates AppleScript 32-bit >2.14GB overflow AND Finder Automation TCC popup!).
    nonisolated private static func getTrashSizeBytes() -> (bytes: Int64, files: Int) {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey]) else {
            return (0, 0)
        }
        var total: Int64 = 0
        var count = 0
        for item in items where item.lastPathComponent != ".DS_Store" {
            let (bytes, _) = calculateSize(at: item)
            total += bytes
            count += 1
        }
        return (total, count)
    }

    nonisolated private static func emptyTrashSafely() -> Int64 {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        let fm = FileManager.default
        var freed: Int64 = 0
        if let items = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) {
            var anyFailed = false
            for item in items where item.lastPathComponent != ".DS_Store" {
                let (bytes, _) = calculateSize(at: item)
                do {
                    try fm.removeItem(at: item)
                    freed += bytes
                } catch {
                    anyFailed = true
                }
            }
            if !anyFailed { return freed }
        }
        // Fallback via Finder only when macOS TCC restricts ~/.Trash directly
        let (before, _) = getTrashSizeBytes()
        let (_, code) = runProcess("/usr/bin/osascript", arguments: ["-e", "tell application \"Finder\" to empty trash"], timeout: 15.0)
        if code == 0 {
            let (after, _) = getTrashSizeBytes()
            freed += max(0, before - after)
        }
        return freed
    }

    nonisolated private static func isSafeToCleanCacheItem(_ itemName: String, runningBundleIDs: Set<String>) -> Bool {
        for prefix in protectedCachePrefixes {
            if itemName.hasPrefix(prefix) || itemName == prefix { return false }
        }
        if runningBundleIDs.contains(itemName) { return false }
        return true
    }

    public func scanJunk(preserveMessage: Bool = false) {
        guard !isScanningJunk else { return }
        isScanningJunk = true
        if !preserveMessage {
            cleanedMessage = nil
        }

        let categoriesToScan = self.junkCategories
        let runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let group = DispatchGroup()
            let lock = NSLock()
            var categoryResults: [String: (bytes: Int64, files: Int)] = [:]

            for cat in categoriesToScan {
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    var catBytes: Int64 = 0
                    var catFiles = 0

                    if cat.id == "trash" {
                        let (bytes, files) = Self.getTrashSizeBytes()
                        catBytes = bytes
                        catFiles = files
                    } else if cat.id == "caches" {
                        let fm = FileManager.default
                        for dir in cat.directoryURLs {
                            guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
                            for entry in entries where Self.isSafeToCleanCacheItem(entry.lastPathComponent, runningBundleIDs: runningBundleIDs) {
                                let (s, c) = Self.calculateSize(at: entry)
                                catBytes += s
                                catFiles += c
                            }
                        }
                    } else {
                        let fm = FileManager.default
                        for dir in cat.directoryURLs {
                            guard fm.fileExists(atPath: dir.path) else { continue }
                            let (s, c) = Self.calculateSize(at: dir)
                            catBytes += s
                            catFiles += c
                        }
                    }

                    lock.lock()
                    categoryResults[cat.id] = (catBytes, catFiles)
                    lock.unlock()
                    group.leave()
                }
            }

            group.wait()

            var grandTotal: Int64 = 0
            var updatedCategories: [JunkCategoryItem] = []

            for cat in categoriesToScan {
                var updated = cat
                if let res = categoryResults[cat.id] {
                    updated.sizeBytes = res.bytes
                    updated.fileCount = res.files
                }
                grandTotal += updated.sizeBytes
                updatedCategories.append(updated)
            }

            DispatchQueue.main.async {
                guard let self else { return }
                // Preserve user toggle choices made while scanning
                let currentSelection = Dictionary(uniqueKeysWithValues: self.junkCategories.map { ($0.id, $0.isSelected) })
                self.junkCategories = updatedCategories.map { item in
                    var copy = item
                    if let sel = currentSelection[item.id] { copy.isSelected = sel }
                    return copy
                }
                self.totalJunkBytes = grandTotal
                self.isScanningJunk = false
                appLog("🧹 SystemCleaner: Scanned \(Self.formatBytes(grandTotal)) of system junk.")
            }
        }
    }

    public func cleanSelectedJunk() {
        guard !isCleaningJunk else { return }
        let selected = self.junkCategories.filter { $0.isSelected && $0.sizeBytes > 0 }
        guard !selected.isEmpty else {
            showCleanedToast(tr("Hãy chọn ít nhất một mục có dung lượng để dọn.", "Select at least one non-empty category to clean."))
            return
        }

        isCleaningJunk = true
        cleanedMessage = nil
        let runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            var actualFreedBytes: Int64 = 0

            for cat in selected {
                if cat.id == "trash" {
                    actualFreedBytes += Self.emptyTrashSafely()
                } else {
                    for dir in cat.directoryURLs {
                        guard fm.fileExists(atPath: dir.path) else { continue }
                        if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                            for item in items {
                                if cat.id == "caches" && !Self.isSafeToCleanCacheItem(item.lastPathComponent, runningBundleIDs: runningBundleIDs) {
                                    continue
                                }
                                if cat.id == "logs" && item.lastPathComponent == "HyperMac" {
                                    continue
                                }
                                let (itemBytes, _) = Self.calculateSize(at: item)
                                do {
                                    try fm.removeItem(at: item)
                                    actualFreedBytes += itemBytes
                                } catch {
                                    // In-use or system protected files are gracefully skipped
                                }
                            }
                        }
                    }
                }
            }

            NSSound(named: "Glass")?.play()

            DispatchQueue.main.async {
                guard let self else { return }
                self.isCleaningJunk = false
                self.lastCleanedTimestamp = Date()
                if actualFreedBytes > 0 {
                    let freedStr = Self.formatBytes(actualFreedBytes)
                    self.showCleanedToast(tr("Đã giải phóng \(freedStr) dung lượng!", "Successfully freed \(freedStr)!"))
                    appLog("✨ SystemCleaner: Actually freed \(freedStr)")
                } else {
                    self.showCleanedToast(tr("Các mục đang được hệ thống sử dụng, không thể xóa ngay.", "Items are currently in use by macOS and were safely skipped."))
                }
                // Re-scan while keeping our feedback toast visible!
                self.scanJunk(preserveMessage: true)
            }
        }
    }

    private func showCleanedToast(_ message: String) {
        toastToken &+= 1
        let token = toastToken
        cleanedMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            guard let self, self.toastToken == token else { return }
            self.cleanedMessage = nil
        }
    }

    // MARK: - SECTION 2: APP UNINSTALLER (AppCleaner Style)

    public func scanInstalledApps() {
        guard !isScanningApps else { return }
        isScanningApps = true
        uninstallMessage = nil
        uninstallDidWarn = false

        let ownBundleID = Bundle.main.bundleIdentifier ?? "com.opensource.hypermac"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            let appsDirs = [
                URL(fileURLWithPath: "/Applications"),
                fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
            ]

            var list: [InstalledAppItem] = []

            for dir in appsDirs {
                guard let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
                for url in contents where url.pathExtension == "app" {
                    let path = url.path
                    if path.hasPrefix("/System/") { continue }

                    let bundle = Bundle(url: url)
                    let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                        ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
                        ?? url.deletingPathExtension().lastPathComponent

                    let bid = bundle?.bundleIdentifier ?? ""

                    // Skip Apple core utilities and HyperMac itself
                    if bid == "com.apple.finder" || bid == "com.apple.Safari" || bid == "com.apple.SystemPreferences" || bid == ownBundleID {
                        continue
                    }

                    let (appSize, _) = Self.calculateSize(at: url)

                    let item = InstalledAppItem(
                        id: path, // Unique per bundle path (never collides across /Applications vs ~/Applications)
                        name: name,
                        bundleID: bid.isEmpty ? "unknown.\(url.deletingPathExtension().lastPathComponent)" : bid,
                        appURL: url,
                        appSizeBytes: appSize
                    )
                    list.append(item)
                }
            }

            list.sort { $0.appSizeBytes > $1.appSizeBytes }

            DispatchQueue.main.async {
                guard let self else { return }
                self.installedApps = list
                self.isScanningApps = false
                appLog("📦 AppUninstaller: Found \(list.count) user applications.")
            }
        }
    }

    public func inspectAppLeftovers(for app: InstalledAppItem) {
        inspectGeneration &+= 1
        let gen = inspectGeneration
        var targetApp = app
        targetApp.isInspectingLeftovers = true
        // Immediately publish `isInspectingLeftovers = true` so the spinner shows!
        self.selectedApp = targetApp

        let hasRealBundleID = !app.bundleID.hasPrefix("unknown.") && app.bundleID.contains(".")
        let bid = app.bundleID.lowercased()
        let appName = app.name.lowercased()
        let genericWords = Self.genericAppSubnames

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser

            let searchDirs: [(name: String, dir: URL)] = [
                ("Application Support", home.appendingPathComponent("Library/Application Support")),
                ("Bộ nhớ đệm (Caches)", home.appendingPathComponent("Library/Caches")),
                ("Cài đặt (Preferences)", home.appendingPathComponent("Library/Preferences")),
                ("Trạng thái lưu (Saved State)", home.appendingPathComponent("Library/Saved Application State")),
                ("Containers", home.appendingPathComponent("Library/Containers")),
                ("Group Containers", home.appendingPathComponent("Library/Group Containers")),
                ("Nhật ký (Logs)", home.appendingPathComponent("Library/Logs")),
                ("WebKit Data", home.appendingPathComponent("Library/WebKit")),
                ("HTTPStorages", home.appendingPathComponent("Library/HTTPStorages"))
            ]

            var leftovers: [LeftoverFileItem] = []

            func checkMatch(name: String) -> Bool {
                let lower = name.lowercased()
                if hasRealBundleID {
                    // Exact match or strict separator suffix (.plist, .savedState, etc.) — never match sibling apps!
                    if lower == bid || lower == "\(bid).plist" || lower == "\(bid).savedstate" || lower.hasSuffix(".\(bid)") {
                        return true
                    }
                }
                if appName.count >= 5 && !genericWords.contains(appName) {
                    if lower == appName || lower == "\(appName).plist" {
                        return true
                    }
                }
                return false
            }

            for target in searchDirs {
                guard let contents = try? fm.contentsOfDirectory(at: target.dir, includingPropertiesForKeys: nil) else { continue }
                for url in contents {
                    let last = url.lastPathComponent
                    if checkMatch(name: last) {
                        let (size, _) = Self.calculateSize(at: url)
                        leftovers.append(LeftoverFileItem(
                            categoryName: target.name,
                            url: url,
                            sizeBytes: size,
                            isSelected: true
                        ))
                    } else if target.name == "Application Support" || target.name == "Bộ nhớ đệm (Caches)" {
                        var isDir: ObjCBool = false
                        if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue,
                           let subcontents = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                            for subUrl in subcontents where checkMatch(name: subUrl.lastPathComponent) {
                                let (subSize, _) = Self.calculateSize(at: subUrl)
                                leftovers.append(LeftoverFileItem(
                                    categoryName: "\(target.name)/\(last)",
                                    url: subUrl,
                                    sizeBytes: subSize,
                                    isSelected: true
                                ))
                            }
                        }
                    }
                }
            }

            DispatchQueue.main.async {
                guard let self, self.inspectGeneration == gen, self.selectedApp?.id == app.id else { return }
                targetApp.leftovers = leftovers
                targetApp.isInspectingLeftovers = false
                self.selectedApp = targetApp
                if let idx = self.installedApps.firstIndex(where: { $0.id == app.id }) {
                    self.installedApps[idx] = targetApp
                }
                appLog("🔍 Leftovers for \(app.name): \(leftovers.count) item(s) found.")
            }
        }
    }

    public func uninstallSelectedApp() {
        guard let app = selectedApp, !isUninstalling else { return }
        isUninstalling = true
        uninstallMessage = nil
        uninstallDidWarn = false

        // Gracefully quit the app if it is currently running before trashing its bundle/plists
        if !app.bundleID.hasPrefix("unknown.") {
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID) {
                running.terminate()
            }
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            var leftoversFreed: Int64 = 0

            // 1. Move .app bundle to Trash FIRST (if admin permissions block .app, never destroy user's data!)
            var appDeleted = false
            do {
                try fm.trashItem(at: app.appURL, resultingItemURL: nil)
                appDeleted = true
            } catch {
                // Safe Finder Trash fallback (properly escaped against AppleScript injection; never permanent removeItem!)
                let escaped = Self.escapeAppleScriptString(app.appURL.path)
                let script = "tell application \"Finder\" to delete (POSIX file \"\(escaped)\" as alias)"
                _ = runProcess("/usr/bin/osascript", arguments: ["-e", script], timeout: 30.0)
                appDeleted = !fm.fileExists(atPath: app.appURL.path)
                if !appDeleted {
                    appLog("⚠️ Could not trash app bundle even via Finder: \(app.appURL.path)")
                }
            }

            // 2. Only move leftovers to Trash if the .app bundle itself succeeded!
            if appDeleted {
                for leftover in app.leftovers where leftover.isSelected {
                    do {
                        try fm.trashItem(at: leftover.url, resultingItemURL: nil)
                        leftoversFreed += leftover.sizeBytes
                    } catch {
                        let escaped = Self.escapeAppleScriptString(leftover.url.path)
                        let script = "tell application \"Finder\" to delete (POSIX file \"\(escaped)\" as alias)"
                        _ = runProcess("/usr/bin/osascript", arguments: ["-e", script], timeout: 15.0)
                        if !fm.fileExists(atPath: leftover.url.path) {
                            leftoversFreed += leftover.sizeBytes
                        }
                    }
                }
                NSSound(named: "Trash")?.play()
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.isUninstalling = false
                if appDeleted {
                    let totalFreed = leftoversFreed + app.appSizeBytes
                    let freedStr = Self.formatBytes(totalFreed)
                    self.uninstallDidWarn = false
                    self.uninstallMessage = tr("Đã chuyển \(app.name) vào Thùng rác (giải phóng \(freedStr)).",
                                               "Moved \(app.name) to Trash (freed \(freedStr)).")
                    self.installedApps.removeAll { $0.id == app.id }
                    self.selectedApp = nil
                } else {
                    self.uninstallDidWarn = true
                    self.uninstallMessage = tr("Không thể chuyển .app vào Thùng rác (cần quyền quản trị). Dữ liệu người dùng vẫn được giữ nguyên.",
                                               "Could not move .app to Trash (admin privileges required). User data was kept intact.")
                }
                appLog("✨ AppUninstaller: Uninstalled \(app.name), appDeleted=\(appDeleted)")
            }
        }
    }

    // MARK: - SECTION 3: LARGE & OLD FILES

    public func scanLargeFiles() {
        largeFilesGeneration &+= 1
        let gen = largeFilesGeneration
        isScanningLargeFiles = true
        largeFileMessage = nil

        let thresholdMB = largeFileThresholdMB
        let thresholdBytes = Int64(thresholdMB) * 1024 * 1024

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser
            let scanDirs = [
                home.appendingPathComponent("Downloads"),
                home.appendingPathComponent("Movies"),
                home.appendingPathComponent("Documents")
            ]

            var found: [LargeFileItem] = []

            for dir in scanDirs {
                // `.skipsPackageDescendants` protects .fcpbundle, .imovielibrary, .utm, .pvm, .app bundles!
                guard let enumerator = fm.enumerator(
                    at: dir,
                    includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey, .isPackageKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else { continue }

                for case let fileURL as URL in enumerator {
                    if let res = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]),
                       res.isRegularFile == true, let size = res.fileSize, Int64(size) >= thresholdBytes {

                        let ext = fileURL.pathExtension.uppercased()
                        let kind = ext.isEmpty ? tr("Tệp tin", "File") : "\(ext)"

                        found.append(LargeFileItem(
                            name: fileURL.lastPathComponent,
                            url: fileURL,
                            sizeBytes: Int64(size),
                            modificationDate: res.contentModificationDate ?? Date(),
                            kind: kind
                        ))
                    }
                }
            }

            found.sort { $0.sizeBytes > $1.sizeBytes }

            DispatchQueue.main.async {
                guard let self, self.largeFilesGeneration == gen else { return }
                self.largeFiles = found
                self.isScanningLargeFiles = false
                appLog("📂 LargeFiles: Found \(found.count) large files >= \(thresholdMB)MB.")
            }
        }
    }

    public func trashLargeFile(_ item: LargeFileItem) {
        let url = item.url
        let id = item.id
        let name = item.name
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.largeFiles.removeAll { $0.id == id }
                    self.largeFileMessage = tr("Đã chuyển “\(name)” vào Thùng rác.", "Moved “\(name)” to Trash.")
                    NSSound(named: "Pop")?.play()
                    appLog("🗑️ LargeFiles: Trashed \(name)")
                }
            } catch {
                DispatchQueue.main.async {
                    self?.largeFileMessage = tr("Không thể xóa “\(name)”: \(error.localizedDescription)",
                                                "Could not trash “\(name)”: \(error.localizedDescription)")
                }
                appLog("⚠️ LargeFiles: Failed to trash \(name): \(error.localizedDescription)")
            }
        }
    }

    public func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
