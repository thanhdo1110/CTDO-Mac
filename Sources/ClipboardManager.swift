import Foundation
import AppKit
import ImageIO
import SwiftUI
import Combine
import CryptoKit

// MARK: - Clipboard Item Model

public enum ClipType: String, Codable, CaseIterable, Sendable {
    case all = "all"
    case pinned = "pinned"
    case text = "text"
    case rtf = "rtf"
    case image = "image"
    case file = "file"
    case color = "color"
    case url = "url"

    /// Filter chips shown in the Clipboard HUD bar (compact, single-row, zero clipping).
    public static let filterTabs: [ClipType] = [.all, .pinned, .text, .image, .url, .file, .color]

    public var title: String {
        switch self {
        case .all: return tr("Tất cả", "All")
        case .pinned: return tr("Ghim", "Pinned")
        case .text: return tr("Văn bản", "Text")
        case .rtf: return tr("Định dạng", "Rich")
        case .image: return tr("Ảnh", "Images")
        case .file: return tr("Tệp", "Files")
        case .color: return tr("Màu", "Colors")
        case .url: return tr("Link", "Links")
        }
    }

    public var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .pinned: return "pin.fill"
        case .text: return "text.alignleft"
        case .rtf: return "doc.richtext"
        case .image: return "photo"
        case .file: return "doc"
        case .color: return "paintpalette"
        case .url: return "link"
        }
    }
}

public struct ClipItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let type: ClipType
    public var title: String
    public var detail: String
    public var plainText: String?
    public var rtfData: Data?
    public var imageData: Data?
    public var imageFileName: String?
    public var imageHash: String?
    public var imagePixelWidth: Int?
    public var imagePixelHeight: Int?
    public var imageByteSize: Int?
    public var fileURLs: [String]?
    public var colorHex: String?
    public var sourceAppName: String?
    public var sourceBundleID: String?
    public var timestamp: Date
    public var isPinned: Bool

    public init(
        id: UUID = UUID(),
        type: ClipType,
        title: String,
        detail: String,
        plainText: String? = nil,
        rtfData: Data? = nil,
        imageData: Data? = nil,
        imageFileName: String? = nil,
        imageHash: String? = nil,
        imagePixelWidth: Int? = nil,
        imagePixelHeight: Int? = nil,
        imageByteSize: Int? = nil,
        fileURLs: [String]? = nil,
        colorHex: String? = nil,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        timestamp: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.detail = detail
        self.plainText = plainText
        self.rtfData = rtfData
        self.imageData = imageData
        self.imageFileName = imageFileName
        self.imageHash = imageHash
        self.imagePixelWidth = imagePixelWidth
        self.imagePixelHeight = imagePixelHeight
        self.imageByteSize = imageByteSize
        self.fileURLs = fileURLs
        self.colorHex = colorHex
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.timestamp = timestamp
        self.isPinned = isPinned
    }

    public static func == (lhs: ClipItem, rhs: ClipItem) -> Bool {
        lhs.id == rhs.id && lhs.isPinned == rhs.isPinned && lhs.title == rhs.title && lhs.timestamp == rhs.timestamp
    }

    public var relativeTimeText: String {
        let elapsed = max(0, Date().timeIntervalSince(timestamp))
        if elapsed < 45 {
            return tr("Vừa xong", "Now")
        } else if elapsed < 3600 {
            let m = max(1, Int(elapsed / 60))
            return tr("\(m)p", "\(m)m")
        } else if elapsed < 86400 {
            let h = Int(elapsed / 3600)
            return tr("\(h)h", "\(h)h")
        } else {
            let days = Int(elapsed / 86400)
            return tr("\(days)ng", "\(days)d")
        }
    }

    public var fullTimestampText: String {
        ClipItem.fullDateFormatter.string(from: timestamp)
    }

    private static let fullDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm · dd/MM/yyyy"
        return f
    }()

    public var wordCount: Int {
        guard let text = plainText, !text.isEmpty else { return 0 }
        return text.split { $0.isWhitespace || $0.isNewline }.count
    }

    public var lineCount: Int {
        guard let text = plainText, !text.isEmpty else { return 0 }
        return text.components(separatedBy: .newlines).count
    }
}

// MARK: - Clipboard HUD Position Mode

public enum ClipboardHUDPositionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case atCursor = "at_cursor"
    case center = "center"
    case rememberLast = "remember_last"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .atCursor: return tr("Tại con trỏ chuột", "At Mouse Cursor")
        case .center: return tr("Giữa màn hình", "Screen Center")
        case .rememberLast: return tr("Nhớ vị trí kéo", "Remember Position")
        }
    }

    public var shortTitle: String {
        switch self {
        case .atCursor: return tr("Theo chuột", "At Cursor")
        case .center: return tr("Giữa màn", "Center")
        case .rememberLast: return tr("Nhớ vị trí", "Last Spot")
        }
    }

    public var icon: String {
        switch self {
        case .atCursor: return "cursorarrow.click.2"
        case .center: return "macwindow"
        case .rememberLast: return "arrow.up.and.down.and.arrow.left.and.right"
        }
    }

    public var subtitle: String {
        switch self {
        case .atCursor: return tr("Hiện ngay chỗ chuột đang đứng để bấm chọn nhanh", "Opens right next to your pointer for instant picking")
        case .center: return tr("Luôn hiện cố định giữa màn hình đang dùng", "Always opens centered on the active display")
        case .rememberLast: return tr("Ghi nhớ chính xác vị trí bạn kéo bảng tới", "Remembers the exact spot you dragged the panel to")
        }
    }
}

// MARK: - Clipboard HUD Shortcut Selection

public enum ClipboardHUDShortcut: String, CaseIterable, Codable, Sendable {
    case cmdShiftC = "cmd_shift_c"
    case cmdShiftV = "cmd_shift_v"

    public var displayShort: String {
        switch self {
        case .cmdShiftC: return "⌘⇧C"
        case .cmdShiftV: return "⌘⇧V"
        }
    }

    public var displayTitle: String {
        switch self {
        case .cmdShiftC: return "⌘ + ⇧ + C"
        case .cmdShiftV: return "⌘ + ⇧ + V"
        }
    }

    public var keyCode: Int64 {
        switch self {
        case .cmdShiftC: return 8  // kVK_ANSI_C
        case .cmdShiftV: return 9  // kVK_ANSI_V
        }
    }
}

// MARK: - Clipboard Manager (Fast, Instant-Sync, MRU Clipboard Engine)

@MainActor
public class ClipboardManager: ObservableObject {
    public static let shared = ClipboardManager()

    public static let hudWidthExpanded: CGFloat = 680
    public static let hudWidthCompact: CGFloat = 410
    public static let hudHeight: CGFloat = 470
    public static var hudWidth: CGFloat { hudWidthExpanded }

    public var activeHUDWidth: CGFloat {
        showPreviewPane ? Self.hudWidthExpanded : Self.hudWidthCompact
    }

    // Published State
    @Published public var items: [ClipItem] = [] {
        didSet { recomputeFilteredItems() }
    }
    /// Cached filtered list (recomputed ONLY when items/search/filter change — zero per-render filtering!)
    @Published public private(set) var filteredItems: [ClipItem] = []
    /// Pinned items list for the quick-access Pinned strip & badge count.
    @Published public private(set) var pinnedItems: [ClipItem] = []

    @Published public var isMonitoringEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(isMonitoringEnabled, forKey: "clipboard_monitoring_enabled")
            gIsClipboardEnabled = isMonitoringEnabled
            if isMonitoringEnabled {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
    }
    @Published public var isDetailsExpanded: Bool = false {
        didSet {
            UserDefaults.standard.set(isDetailsExpanded, forKey: "clipboard_details_expanded")
        }
    }
    @Published public var maxItemsCount: Int = 200 {
        didSet {
            UserDefaults.standard.set(maxItemsCount, forKey: "clipboard_max_items")
            if trimItems() {
                saveItemsToDisk()
            }
        }
    }
    /// Auto-delete non-pinned clips older than this many days. 0 = never.
    @Published public var autoCleanupDays: Int = 0 {
        didSet {
            UserDefaults.standard.set(autoCleanupDays, forKey: "clipboard_auto_cleanup_days")
            applyRetentionPolicy()
            if trimItems() {
                saveItemsToDisk()
            }
        }
    }
    public var hasUnlimitedHistory: Bool { maxItemsCount <= 0 }
    @Published public var ignoreConcealedTypes: Bool = true {
        didSet { UserDefaults.standard.set(ignoreConcealedTypes, forKey: "clipboard_ignore_concealed") }
    }
    /// Vị trí hiển thị Clipboard HUD (mặc định: ngay tại vị trí con trỏ chuột).
    @Published public var hudPositionMode: ClipboardHUDPositionMode = .atCursor {
        didSet { UserDefaults.standard.set(hudPositionMode.rawValue, forKey: "clipboard_hud_position_mode") }
    }
    /// Hiển thị khung xem trước chi tiết bên phải (tắt để gọn thành 1 cột nhỏ theo chuột).
    @Published public var showPreviewPane: Bool = true {
        didSet {
            UserDefaults.standard.set(showPreviewPane, forKey: "clipboard_show_preview_pane")
            if isHUDVisible {
                resizeVisibleHUDPanel()
            }
        }
    }
    /// Tự đẩy mục vừa dán lên vị trí #1 (MRU).
    @Published public var promoteOnPaste: Bool = true {
        didSet { UserDefaults.standard.set(promoteOnPaste, forKey: "clipboard_promote_on_paste") }
    }
    /// Bấm chuột 1 lần sẽ dán ngay vào ứng dụng trước (tắt = chỉ sao chép vào clipboard).
    @Published public var pasteOnClick: Bool = true {
        didSet { UserDefaults.standard.set(pasteOnClick, forKey: "clipboard_paste_on_click") }
    }
    /// Mặc định dán dạng chữ thuần không định dạng (⇧↵ sẽ dán kèm định dạng gốc).
    @Published public var defaultPastePlainText: Bool = false {
        didSet { UserDefaults.standard.set(defaultPastePlainText, forKey: "clipboard_default_plain_text") }
    }
    /// Phát âm thanh nhẹ khi sao chép / dán từ Clipboard HUD.
    @Published public var playSoundFeedback: Bool = false {
        didSet { UserDefaults.standard.set(playSoundFeedback, forKey: "clipboard_sound_feedback") }
    }
    /// Đang mở trang cài đặt riêng bên trong Clipboard HUD.
    @Published public var isShowingHUDSettings: Bool = false
    /// Đang mở cửa sổ Quick Look gốc của macOS cho mục hiện tại.
    @Published public private(set) var isQuickLookVisible: Bool = false
    @Published public var isHUDVisible: Bool = false
    @Published public var selectedIndex: Int = 0 {
        didSet {
            syncQuickLookSelectionState()
        }
    }
    /// Incremented ONLY on keyboard navigation / filter reset so mouse hover NEVER fights trackpad scrolling!
    @Published public private(set) var keyboardScrollToken: UInt64 = 0
    @Published public var searchText: String = "" {
        didSet {
            gIsClipboardSearchEmpty = searchText.isEmpty
            recomputeFilteredItems()
            selectedIndex = 0
            keyboardScrollToken &+= 1
        }
    }
    @Published public var selectedFilter: ClipType = .all {
        didSet {
            recomputeFilteredItems()
            selectedIndex = 0
            keyboardScrollToken &+= 1
        }
    }
    /// Bumped when an async image thumbnail finishes decoding so visible rows refresh smoothly.
    @Published public private(set) var thumbnailRevision: UInt64 = 0
    /// Bumped on every showHUD() so the search field auto-focuses reliably.
    @Published public private(set) var hudOpenToken: UInt64 = 0
    /// Brief inline toast inside the HUD (e.g., "Đã sao chép", "Đã ghim").
    @Published public private(set) var hudToast: String? = nil

    // Internal State
    nonisolated private static let maxStoredTextLength = 200_000
    nonisolated private static let maxStoredRTFBytes = 512_000
    private var lastChangeCount: Int = -1
    private var suppressChangeCount: Int = -1
    private var pollTimer: Timer?
    private var appActivateObserver: NSObjectProtocol?
    private var quickCheckGeneration: Int = 0
    private var historyResetGeneration: Int = 0
    private var hudToastToken: UInt64 = 0
    private let imageProcessingQueue = DispatchQueue(label: "com.opensource.hypermac.clipboard.image", qos: .userInitiated)
    private let persistenceQueue = DispatchQueue(label: "com.opensource.hypermac.clipboard.io", qos: .utility)

    private let thumbnailCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 28
        cache.totalCostLimit = 8 * 1024 * 1024 // <= 8 MB peak while HUD is open
        return cache
    }()
    private let appIconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 32
        return cache
    }()
    private var inflightThumbnails: Set<UUID> = []
    private var missingThumbnails: Set<UUID> = []
    private let quickLookCache = ClipboardQuickLookCache()
    private let quickLookController = ClipboardQuickLookController()
    private var previousApp: NSRunningApplication?
    private var hudPanel: NSPanel?
    private var hudDelegate: ClipboardHUDPanelDelegate?
    private var isProgrammaticHUDFrameUpdate: Bool = false
    private var pendingDraggedHUDOrigin: NSPoint?
    private let storageURL: URL
    public let imagesDirURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let hypermacDir = appSupport.appendingPathComponent("HyperMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: hypermacDir, withIntermediateDirectories: true)
        self.storageURL = hypermacDir.appendingPathComponent("clipboard.json")
        self.imagesDirURL = hypermacDir.appendingPathComponent("ClipboardImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.imagesDirURL, withIntermediateDirectories: true)

        if UserDefaults.standard.object(forKey: "clipboard_monitoring_enabled") != nil {
            self.isMonitoringEnabled = UserDefaults.standard.bool(forKey: "clipboard_monitoring_enabled")
        }
        let savedMax = UserDefaults.standard.integer(forKey: "clipboard_max_items")
        if UserDefaults.standard.object(forKey: "clipboard_max_items") != nil,
           savedMax == 0 || (savedMax >= 20 && savedMax <= 5000) {
            self.maxItemsCount = savedMax
        }
        let savedCleanup = UserDefaults.standard.integer(forKey: "clipboard_auto_cleanup_days")
        if UserDefaults.standard.object(forKey: "clipboard_auto_cleanup_days") != nil,
           [0, 7, 30, 90].contains(savedCleanup) {
            self.autoCleanupDays = savedCleanup
        }
        if UserDefaults.standard.object(forKey: "clipboard_ignore_concealed") != nil {
            self.ignoreConcealedTypes = UserDefaults.standard.bool(forKey: "clipboard_ignore_concealed")
        }
        if let rawPos = UserDefaults.standard.string(forKey: "clipboard_hud_position_mode"),
           let mode = ClipboardHUDPositionMode(rawValue: rawPos) {
            self.hudPositionMode = mode
        }
        if UserDefaults.standard.object(forKey: "clipboard_show_preview_pane") != nil {
            self.showPreviewPane = UserDefaults.standard.bool(forKey: "clipboard_show_preview_pane")
        }
        if UserDefaults.standard.object(forKey: "clipboard_promote_on_paste") != nil {
            self.promoteOnPaste = UserDefaults.standard.bool(forKey: "clipboard_promote_on_paste")
        }
        if UserDefaults.standard.object(forKey: "clipboard_paste_on_click") != nil {
            self.pasteOnClick = UserDefaults.standard.bool(forKey: "clipboard_paste_on_click")
        }
        if UserDefaults.standard.object(forKey: "clipboard_default_plain_text") != nil {
            self.defaultPastePlainText = UserDefaults.standard.bool(forKey: "clipboard_default_plain_text")
        }
        if UserDefaults.standard.object(forKey: "clipboard_sound_feedback") != nil {
            self.playSoundFeedback = UserDefaults.standard.bool(forKey: "clipboard_sound_feedback")
        }
        self.isDetailsExpanded = UserDefaults.standard.bool(forKey: "clipboard_details_expanded")

        // Load disk history asynchronously (skipped in privacy-safe DEMO preview mode!)
        if ProcessInfo.processInfo.environment["HYPERMAC_PREVIEW_DEMO"] != "1" {
            loadItemsFromDiskAsync()
            startMonitoring()
        }
        gIsClipboardEnabled = isMonitoringEnabled
    }

    // MARK: - App Icon Lookup (Cached, Zero Disk Thrash, Cleared on HUD Close)

    public func sourceAppIcon(for item: ClipItem) -> NSImage? {
        guard let bundleID = item.sourceBundleID, !bundleID.isEmpty else { return nil }
        let key = bundleID as NSString
        if let cached = appIconCache.object(forKey: key) {
            return cached
        }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.size = NSSize(width: 24, height: 24)
        appIconCache.setObject(icon, forKey: key)
        return icon
    }

    // MARK: - Async Bounded Thumbnail Cache (0 Main-Thread Disk I/O, 0 Idle RAM)

    public func cachedThumbnail(for item: ClipItem, maxPixelSize: Int = 800) -> NSImage? {
        guard item.type == .image else { return nil }
        let key = item.id.uuidString as NSString
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        if missingThumbnails.contains(item.id) || inflightThumbnails.contains(item.id) {
            return nil
        }
        inflightThumbnails.insert(item.id)
        let id = item.id
        let fileURL = item.imageFileName.map { imagesDirURL.appendingPathComponent($0) }
            ?? imagesDirURL.appendingPathComponent("\(id.uuidString).png")
        let fallbackData = item.imageData
        let isPreviewHarness = ProcessInfo.processInfo.environment["HYPERMAC_PREVIEW_CLIPBOARD"] == "1"

        imageProcessingQueue.async { [weak self] in
            let decoded: NSImage? = autoreleasepool {
                if let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
                   let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                       kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                   ] as CFDictionary) {
                    return NSImage(cgImage: cg, size: NSSize(width: CGFloat(cg.width) / 2, height: CGFloat(cg.height) / 2))
                }
                if let data = fallbackData,
                   let source = CGImageSourceCreateWithData(data as CFData, nil),
                   let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                       kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                   ] as CFDictionary) {
                    return NSImage(cgImage: cg, size: NSSize(width: CGFloat(cg.width) / 2, height: CGFloat(cg.height) / 2))
                }
                return nil
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inflightThumbnails.remove(id)
                guard self.isHUDVisible || isPreviewHarness else { return }
                if let img = decoded {
                    let cost = Int(img.size.width * img.size.height * 4)
                    self.thumbnailCache.setObject(img, forKey: id.uuidString as NSString, cost: max(cost, 16_384))
                } else {
                    self.missingThumbnails.insert(id)
                }
                self.thumbnailRevision &+= 1
            }
        }
        return nil
    }

    public func isThumbnailMissing(for item: ClipItem) -> Bool {
        missingThumbnails.contains(item.id)
    }

    // MARK: - Native macOS Quick Look Preview & Multi-Format File Support

    public func fileIcon(for path: String) -> NSImage {
        quickLookCache.fileIcon(for: path)
    }

    public func fileRowThumbnail(for item: ClipItem) -> ClipboardQuickLookCache.CachedThumb? {
        guard item.type == .file, let path = item.fileURLs?.first, !path.isEmpty else { return nil }
        return quickLookCache.rowThumbnail(for: path) { [weak self] in
            self?.thumbnailRevision &+= 1
        }
    }

    public func filePreviewThumbnail(for path: String) -> ClipboardQuickLookCache.CachedThumb? {
        guard !path.isEmpty else { return nil }
        return quickLookCache.previewThumbnail(for: path) { [weak self] in
            self?.thumbnailRevision &+= 1
        }
    }

    public func fileMetadata(for path: String) -> ClipboardFileMetadata? {
        guard !path.isEmpty else { return nil }
        return quickLookCache.metadata(for: path) { [weak self] in
            self?.thumbnailRevision &+= 1
        }
    }

    public func isFilePreviewLoading(for path: String) -> Bool {
        quickLookCache.isPreviewLoading(for: path)
    }

    public func quickLookURL(for item: ClipItem, specificPath: String? = nil) -> URL? {
        switch item.type {
        case .file:
            let path = specificPath ?? item.fileURLs?.first ?? item.detail
            guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
            return URL(fileURLWithPath: path)
        case .image:
            let fileURL = item.imageFileName.map { imagesDirURL.appendingPathComponent($0) }
                ?? imagesDirURL.appendingPathComponent("\(item.id.uuidString).png")
            if FileManager.default.fileExists(atPath: fileURL.path) {
                return fileURL
            }
            if let data = item.imageData {
                try? data.write(to: fileURL, options: .atomic)
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    return fileURL
                }
            }
            return nil
        default:
            return nil
        }
    }

    public func openQuickLook(for item: ClipItem, specificPath: String? = nil) {
        guard let url = quickLookURL(for: item, specificPath: specificPath) else {
            showHUDToast(tr("Tệp không còn tồn tại để xem nhanh", "File unavailable for Quick Look"))
            return
        }
        quickLookController.onClose = { [weak self] in
            guard let self else { return }
            self.isQuickLookVisible = false
            gIsClipboardQuickLookOpen = false
            if self.isHUDVisible {
                self.hudPanel?.makeKeyAndOrderFront(nil)
            }
        }
        isQuickLookVisible = true
        gIsClipboardQuickLookOpen = true
        quickLookController.show(url: url, relativeTo: hudPanel?.frame)
    }

    public func toggleQuickLookForSelected() {
        if isQuickLookVisible {
            closeQuickLook()
            return
        }
        guard !filteredItems.isEmpty, selectedIndex >= 0, selectedIndex < filteredItems.count else { return }
        let item = filteredItems[selectedIndex]
        openQuickLook(for: item)
    }

    public func closeQuickLook() {
        guard isQuickLookVisible else { return }
        quickLookController.close()
        isQuickLookVisible = false
        gIsClipboardQuickLookOpen = false
        if isHUDVisible {
            hudPanel?.makeKeyAndOrderFront(nil)
        }
    }

    public func openFileDirectly(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            showHUDToast(tr("Không tìm thấy tệp gốc", "File no longer exists"))
            return
        }
        hideHUD(restorePreviousApp: false)
        NSWorkspace.shared.open(url)
    }

    public func revealFileInFinder(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            showHUDToast(tr("Không tìm thấy tệp gốc", "File no longer exists"))
            return
        }
        hideHUD(restorePreviousApp: false)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func syncQuickLookSelectionState() {
        guard !filteredItems.isEmpty, selectedIndex >= 0, selectedIndex < filteredItems.count else {
            gCanQuickLookSelectedItem = false
            if isQuickLookVisible { closeQuickLook() }
            return
        }
        let item = filteredItems[selectedIndex]
        let previewURL = quickLookURL(for: item)
        gCanQuickLookSelectedItem = (previewURL != nil)
        if isQuickLookVisible {
            quickLookController.updateIfVisible(url: previewURL)
        }
    }

    // MARK: - Cached Filtering (Zero Per-Render Re-Filtering)

    private func recomputeFilteredItems() {
        pinnedItems = items.filter(\.isPinned)

        var result = items
        switch selectedFilter {
        case .all:
            break
        case .pinned:
            result = pinnedItems
        case .text:
            result = result.filter { $0.type == .text || $0.type == .rtf }
        default:
            result = result.filter { $0.type == selectedFilter }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            result = result.filter { item in
                item.title.localizedCaseInsensitiveContains(query) ||
                item.detail.localizedCaseInsensitiveContains(query) ||
                (item.plainText?.localizedCaseInsensitiveContains(query) ?? false) ||
                (item.sourceAppName?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }

        filteredItems = result
        clampSelection()
        syncQuickLookSelectionState()
    }

    public func cycleFilter(reverse: Bool = false) {
        let tabs = ClipType.filterTabs
        guard let idx = tabs.firstIndex(of: selectedFilter) else {
            selectedFilter = .all
            return
        }
        let nextIdx = reverse ? (idx - 1 + tabs.count) % tabs.count : (idx + 1) % tabs.count
        selectedFilter = tabs[nextIdx]
    }

    // MARK: - Monitoring Engine (Ultra-Low Overhead + Instant Capture)

    public func startMonitoring() {
        pollTimer?.invalidate()
        if let obs = appActivateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            appActivateObserver = nil
        }
        guard isMonitoringEnabled else {
            pollTimer = nil
            return
        }
        // Lightweight integer-only changeCount check every 0.55s (<0.01% CPU, catches right-click/web/button copies swiftly)
        let t = Timer(timeInterval: 0.55, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkPasteboard()
            }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t

        // Also check immediately whenever user switches apps (catches right-click Copy before pasting into another app)
        appActivateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPasteboard()
            }
        }
    }

    public func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        if let obs = appActivateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            appActivateObserver = nil
        }
    }

    /// Kích hoạt kiểm tra pasteboard cực nhanh (30ms -> 110ms -> 260ms) ngay sau phím ⌘C / ⌘X.
    public func scheduleQuickCheck() {
        guard isMonitoringEnabled else { return }
        quickCheckGeneration &+= 1
        let gen = quickCheckGeneration
        let baseline = lastChangeCount
        for delay in [0.03, 0.11, 0.26] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.isMonitoringEnabled, self.quickCheckGeneration == gen else { return }
                guard self.lastChangeCount == baseline else { return }
                self.checkPasteboard()
            }
        }
    }

    /// Kiểm tra ngay `NSPasteboard.general` (được gọi đồng bộ trước khi mở HUD để mục vừa copy LUÔN nằm ở #1).
    public func checkPasteboardNow() {
        checkPasteboard()
    }

    private func checkPasteboard() {
        guard isMonitoringEnabled else { return }

        let pb = NSPasteboard.general
        let currentCount = pb.changeCount
        guard currentCount != lastChangeCount else { return }

        // If suppressed by our own paste/copy write, sync changeCount and skip duplicate record
        if currentCount == suppressChangeCount {
            lastChangeCount = currentCount
            return
        }
        lastChangeCount = currentCount

        // 1. Check Concealed / Transient / Password Manager flags
        if ignoreConcealedTypes {
            let concealedTypes: Set<String> = [
                "org.nspasteboard.ConcealedType",
                "org.nspasteboard.TransientType",
                "org.nspasteboard.AutoGeneratedType",
                "com.agilebits.onepassword",
                "de.sorcerer.KeepassX",
                "com.lastpass.LastPass",
            ]
            if let types = pb.types, types.contains(where: { concealedTypes.contains($0.rawValue) }) {
                return
            }
        }

        // 2. Capture source application metadata
        let frontApp = NSWorkspace.shared.frontmostApplication
        let appName = frontApp?.localizedName
        let bundleID = frontApp?.bundleIdentifier

        // 3. Inspect Pasteboard Types
        // A. File URLs (Finder / CleanShot / desktop file copies)
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            let filePaths = urls.filter(\.isFileURL).map(\.path)
            if let firstPath = filePaths.first {
                let count = filePaths.count
                let firstFilename = (firstPath as NSString).lastPathComponent
                let title = count == 1 ? firstFilename : tr("\(firstFilename) (+ \(count - 1) tệp)", "\(firstFilename) (+ \(count - 1) files)")
                let detail = count == 1 ? firstPath : tr("\(count) tệp tin", "\(count) files")

                appendClip(ClipItem(
                    id: UUID(),
                    type: .file,
                    title: title,
                    detail: detail,
                    plainText: filePaths.joined(separator: "\n"),
                    fileURLs: filePaths,
                    sourceAppName: appName,
                    sourceBundleID: bundleID,
                    timestamp: Date(),
                    isPinned: false
                ))
                return
            }
        }

        // B. Raster Images:
        // Distinguish real image copies (Screenshot, CleanShot, Preview, browser "Copy Image") from styled text copies
        // that attach an auxiliary TIFF preview alongside RTF/HTML + plain string.
        let types = Set(pb.types ?? [])
        let hasTextAndRich = types.contains(.string) && (types.contains(.rtf) || types.contains(.html))
        let hasExplicitPNG = types.contains(.png)
        let hasExplicitTIFF = types.contains(.tiff)
        let shouldTreatAsImage = (hasExplicitPNG && !types.contains(.rtf)) || (hasExplicitTIFF && !hasTextAndRich && !types.contains(.string))

        if shouldTreatAsImage, let rawImageData = (hasExplicitPNG ? pb.data(forType: .png) : nil) ?? pb.data(forType: .tiff) {
            let clipID = UUID()
            let fileName = "\(clipID.uuidString).png"
            let fileURL = self.imagesDirURL.appendingPathComponent(fileName)
            let capturedResetGen = self.historyResetGeneration
            let isPNG = hasExplicitPNG && pb.data(forType: .png) != nil
            let queue = self.imageProcessingQueue

            // Compute quick fingerprint + dimensions synchronously via lightweight header inspect so the item appears at #1 INSTANTLY!
            let imgHash = Self.fastImageHash(rawImageData)
            var pixelW = 0
            var pixelH = 0
            if let source = CGImageSourceCreateWithData(rawImageData as CFData, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                pixelW = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
                pixelH = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
            }

            if pixelW > 2 && pixelH > 2 {
                // Fast pre-decoded thumbnail cached immediately if HUD is open or opened right after copy
                let dimTitle = tr("Ảnh \(pixelW) × \(pixelH) px", "Image \(pixelW) × \(pixelH) px")
                let sizeDetail = ByteCountFormatter.string(fromByteCount: Int64(rawImageData.count), countStyle: .file)

                // Deduplicate existing identical image right away!
                if let existingIdx = items.firstIndex(where: { $0.type == .image && $0.imageHash == imgHash }) {
                    var existing = items.remove(at: existingIdx)
                    existing.timestamp = Date()
                    existing.sourceAppName = appName ?? existing.sourceAppName
                    existing.sourceBundleID = bundleID ?? existing.sourceBundleID
                    insertAtTop(existing)
                    saveItemsToDisk()
                    return
                }

                // Append immediately so opening HUD right after screenshot shows it at #1 with 0ms lag!
                let newItem = ClipItem(
                    id: clipID,
                    type: .image,
                    title: dimTitle,
                    detail: sizeDetail,
                    imageData: nil,
                    imageFileName: fileName,
                    imageHash: imgHash,
                    imagePixelWidth: pixelW,
                    imagePixelHeight: pixelH,
                    imageByteSize: rawImageData.count,
                    sourceAppName: appName,
                    sourceBundleID: bundleID,
                    timestamp: Date(),
                    isPinned: false
                )
                self.appendClip(newItem)

                // Persist PNG to disk & pre-warm thumbnail off main thread
                queue.async { [weak self] in
                    let result: (saved: Bool, thumb: NSImage?, byteSize: Int) = autoreleasepool {
                        var pngBytes: Data? = isPNG ? rawImageData : nil
                        if pngBytes == nil, let rep = NSBitmapImageRep(data: rawImageData) {
                            pngBytes = rep.representation(using: .png, properties: [:])
                        }
                        guard let dataToWrite = pngBytes ?? (isPNG ? rawImageData : nil) else {
                            return (false, nil, 0)
                        }
                        do {
                            try dataToWrite.write(to: fileURL, options: .atomic)
                            var thumbImg: NSImage? = nil
                            if let src = CGImageSourceCreateWithData(dataToWrite as CFData, nil),
                               let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                                   kCGImageSourceCreateThumbnailFromImageAlways: true,
                                   kCGImageSourceCreateThumbnailWithTransform: true,
                                   kCGImageSourceThumbnailMaxPixelSize: 560,
                               ] as CFDictionary) {
                                thumbImg = NSImage(cgImage: cg, size: NSSize(width: CGFloat(cg.width) / 2, height: CGFloat(cg.height) / 2))
                            }
                            return (true, thumbImg, dataToWrite.count)
                        } catch {
                            return (false, nil, 0)
                        }
                    }
                    DispatchQueue.main.async { [weak self] in
                        guard let self else {
                            queue.async { try? FileManager.default.removeItem(at: fileURL) }
                            return
                        }
                        if !result.saved || self.historyResetGeneration != capturedResetGen {
                            queue.async { try? FileManager.default.removeItem(at: fileURL) }
                            return
                        }
                        if let idx = self.items.firstIndex(where: { $0.id == clipID }) {
                            self.items[idx].imageByteSize = result.byteSize
                            self.items[idx].detail = ByteCountFormatter.string(fromByteCount: Int64(result.byteSize), countStyle: .file)
                        }
                        if self.isHUDVisible, let thumb = result.thumb {
                            let cost = Int(thumb.size.width * thumb.size.height * 4)
                            self.thumbnailCache.setObject(thumb, forKey: clipID.uuidString as NSString, cost: max(cost, 16_384))
                            self.missingThumbnails.remove(clipID)
                            self.thumbnailRevision &+= 1
                        }
                    }
                }
                return
            }
        }

        // C. Colors (#RGB, #RRGGBB, #RRGGBBAA)
        if let string = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           string.count <= 25,
           let hexColor = parseHexColor(string) {
            appendClip(ClipItem(
                id: UUID(),
                type: .color,
                title: hexColor.uppercased(),
                detail: tr("Mã màu Hex", "Hex color"),
                plainText: hexColor,
                colorHex: hexColor,
                sourceAppName: appName,
                sourceBundleID: bundleID,
                timestamp: Date(),
                isPinned: false
            ))
            return
        }

        // D. URLs
        if let string = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !string.contains("\n"),
           (string.lowercased().hasPrefix("http://") || string.lowercased().hasPrefix("https://")),
           let url = URL(string: string), url.host != nil {
            appendClip(ClipItem(
                id: UUID(),
                type: .url,
                title: string,
                detail: url.host ?? tr("Liên kết web", "Web link"),
                plainText: string,
                sourceAppName: appName,
                sourceBundleID: bundleID,
                timestamp: Date(),
                isPinned: false
            ))
            return
        }

        // E. Plain & Rich Text
        if let rawString = pb.string(forType: .string), !rawString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let string = rawString.count > Self.maxStoredTextLength
                ? String(rawString.prefix(Self.maxStoredTextLength))
                : rawString
            let nonEmptyLines = string.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let title = nonEmptyLines.first ?? tr("Văn bản", "Text")
            let charCount = rawString.count
            let lineCount = nonEmptyLines.count
            let detail = lineCount > 1
                ? tr("\(lineCount) dòng · \(charCount) ký tự", "\(lineCount) lines · \(charCount) chars")
                : tr("\(charCount) ký tự", "\(charCount) chars")

            let rawRTF = pb.data(forType: .rtf)
            let boundedRTF = (rawRTF != nil && rawRTF!.count <= Self.maxStoredRTFBytes) ? rawRTF : nil

            appendClip(ClipItem(
                id: UUID(),
                type: boundedRTF != nil ? .rtf : .text,
                title: title,
                detail: detail,
                plainText: string,
                rtfData: boundedRTF,
                sourceAppName: appName,
                sourceBundleID: bundleID,
                timestamp: Date(),
                isPinned: false
            ))
            return
        }
    }

    private static func fastImageHash(_ data: Data) -> String {
        let digest = SHA256.hash(data: data.prefix(262_144)) // Hash up to 256 KB + total size for O(1) instant dedup
        let hex = digest.prefix(12).map { String(format: "%02x", $0) }.joined()
        return "\(data.count)-\(hex)"
    }

    // MARK: - Strict Latest-First Ordering (Newest Copy ALWAYS at #1!)

    /// Đẩy mục vừa copy/vừa dùng lên ĐỈNH danh sách (index 0) để mục mới nhất LUÔN nằm ở #1!
    /// Các mục đã ghim vẫn giữ cờ `isPinned = true`, hiện ở thanh Ghim nhanh & tab Ghim, và không bị xóa khi dọn lịch sử.
    private func appendClip(_ item: ClipItem) {
        applyRetentionPolicy()

        if let index = items.firstIndex(where: { existing in
            if existing.type == .file || item.type == .file {
                return existing.type == item.type && existing.fileURLs == item.fileURLs
            }
            if existing.type == .image && item.type == .image {
                if let h1 = existing.imageHash, let h2 = item.imageHash, h1 == h2 { return true }
                if let f1 = existing.imageFileName, let f2 = item.imageFileName, f1 == f2 { return true }
                return false
            }
            if existing.type == item.type || ((existing.type == .text || existing.type == .rtf) && (item.type == .text || item.type == .rtf)) {
                if let p1 = existing.plainText, let p2 = item.plainText {
                    return p1 == p2
                }
            }
            return false
        }) {
            let existing = items.remove(at: index)
            if let oldFile = existing.imageFileName, oldFile != item.imageFileName {
                deleteFileNamed(oldFile)
            }
            var updated = item
            updated.isPinned = existing.isPinned
            insertAtTop(updated)
        } else {
            insertAtTop(item)
        }

        _ = trimItems()
        saveItemsToDisk()
    }

    private func insertAtTop(_ item: ClipItem) {
        items.insert(item, at: 0)
        if isHUDVisible && searchText.isEmpty && (selectedFilter == .all || selectedFilter == item.type) {
            selectedIndex = 0
        }
    }

    /// Đẩy một mục có sẵn (ví dụ vừa dán từ HUD) lên vị trí #1 theo thứ tự MRU (Most Recently Used).
    private func promoteToTop(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items.remove(at: idx)
        item.timestamp = Date()
        items.insert(item, at: 0)
        saveItemsToDisk()
    }

    @discardableResult
    private func trimItems() -> Bool {
        guard maxItemsCount > 0 else { return false }
        let unpinnedCount = items.reduce(0) { $0 + ($1.isPinned ? 0 : 1) }
        let pinnedCount = items.count - unpinnedCount
        let allowedUnpinned = max(0, maxItemsCount - pinnedCount)
        guard unpinnedCount > allowedUnpinned else { return false }

        var kept: [ClipItem] = []
        kept.reserveCapacity(maxItemsCount)
        var seenUnpinned = 0
        for item in items {
            if item.isPinned {
                kept.append(item)
            } else if seenUnpinned < allowedUnpinned {
                kept.append(item)
                seenUnpinned += 1
            } else {
                deleteAssociatedImage(for: item)
            }
        }
        self.items = kept
        return true
    }

    // MARK: - Clip Actions

    public func togglePin(_ item: ClipItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isPinned.toggle()
        let nowPinned = items[index].isPinned
        saveItemsToDisk()
        showHUDToast(nowPinned ? tr("Đã ghim mục này", "Pinned item") : tr("Đã bỏ ghim", "Unpinned item"))
    }

    public func deleteItem(_ item: ClipItem) {
        deleteAssociatedImage(for: item)
        thumbnailCache.removeObject(forKey: item.id.uuidString as NSString)
        items.removeAll(where: { $0.id == item.id })
        saveItemsToDisk()
        showHUDToast(tr("Đã xóa mục", "Deleted item"))
    }

    public func clearAllHistory() {
        historyResetGeneration &+= 1
        let unpinned = items.filter { !$0.isPinned }
        for item in unpinned {
            deleteAssociatedImage(for: item)
            thumbnailCache.removeObject(forKey: item.id.uuidString as NSString)
        }
        items = items.filter { $0.isPinned }
        saveItemsToDisk()
        selectedIndex = 0
    }

    // MARK: - Reorder Pinned Items

    public enum MoveDirection {
        case up
        case down
    }

    public func canMoveUp(id: UUID) -> Bool {
        guard let pIdx = pinnedItems.firstIndex(where: { $0.id == id }) else { return false }
        return pIdx > 0
    }

    public func canMoveDown(id: UUID) -> Bool {
        guard let pIdx = pinnedItems.firstIndex(where: { $0.id == id }) else { return false }
        return pIdx < pinnedItems.count - 1
    }

    public func movePinnedItem(id: UUID, direction: MoveDirection) {
        guard let pIdx = pinnedItems.firstIndex(where: { $0.id == id }) else { return }
        let neighborIdx = direction == .up ? pIdx - 1 : pIdx + 1
        guard neighborIdx >= 0 && neighborIdx < pinnedItems.count else { return }
        let neighborID = pinnedItems[neighborIdx].id
        guard let i1 = items.firstIndex(where: { $0.id == id }),
              let i2 = items.firstIndex(where: { $0.id == neighborID }) else { return }
        items.swapAt(i1, i2)
        saveItemsToDisk()
        if let newFilteredIdx = filteredItems.firstIndex(where: { $0.id == id }) {
            selectedIndex = newFilteredIdx
            keyboardScrollToken &+= 1
        }
    }

    public func moveSelectedPinned(direction: MoveDirection) {
        guard let item = selectedItem, item.isPinned else { return }
        movePinnedItem(id: item.id, direction: direction)
    }

    // MARK: - Selection & Keyboard Navigation

    public var selectedItem: ClipItem? {
        guard !filteredItems.isEmpty else { return nil }
        let index = min(max(0, selectedIndex), filteredItems.count - 1)
        return filteredItems[index]
    }

    public func clampSelection() {
        let count = filteredItems.count
        let clamped = count == 0 ? 0 : min(max(0, selectedIndex), count - 1)
        if selectedIndex != clamped {
            selectedIndex = clamped
        }
    }

    public func selectNext() {
        let count = filteredItems.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex + 1) % count
        keyboardScrollToken &+= 1
    }

    public func selectPrevious() {
        let count = filteredItems.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex - 1 + count) % count
        keyboardScrollToken &+= 1
    }

    public func pasteSelectedItem(plainTextOnly: Bool? = nil) {
        guard let item = selectedItem else { return }
        let usePlain = plainTextOnly ?? defaultPastePlainText
        if pasteOnClick || plainTextOnly != nil {
            pasteItem(item, plainTextOnly: usePlain)
        } else {
            copyItemOnly(item, plainTextOnly: usePlain)
        }
    }

    public func copySelectedItemOnly() {
        guard let item = selectedItem else { return }
        copyItemOnly(item, plainTextOnly: defaultPastePlainText)
    }

    public func pasteItemAt(index: Int, plainTextOnly: Bool? = nil) {
        guard index >= 0 && index < filteredItems.count else { return }
        let usePlain = plainTextOnly ?? defaultPastePlainText
        pasteItem(filteredItems[index], plainTextOnly: usePlain)
    }

    /// Hành động mặc định khi người dùng click vào 1 mục trong HUD (tôn trọng cài đặt `pasteOnClick` & `defaultPastePlainText`).
    public func handlePrimaryItemAction(_ item: ClipItem) {
        if pasteOnClick {
            pasteItem(item, plainTextOnly: defaultPastePlainText)
        } else {
            copyItemOnly(item, plainTextOnly: defaultPastePlainText)
        }
    }

    public func toggleHUDSettings() {
        isShowingHUDSettings.toggle()
    }

    public func togglePinSelected() {
        guard let item = selectedItem else { return }
        togglePin(item)
    }

    public func deleteSelectedItem() {
        guard let item = selectedItem else { return }
        deleteItem(item)
    }

    private func showHUDToast(_ text: String) {
        hudToastToken &+= 1
        let token = hudToastToken
        hudToast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self, self.hudToastToken == token else { return }
            self.hudToast = nil
        }
    }

    // MARK: - Storage Retention & Cleanup

    @Published public var cleanupMessage: String? = nil
    private var cleanupMessageToken: Int = 0
    @Published public var pendingClearAllConfirm: Bool = false
    private var pendingClearAllToken: Int = 0

    private func showCleanupMessage(_ text: String) {
        cleanupMessageToken &+= 1
        let token = cleanupMessageToken
        cleanupMessage = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
            guard let self, self.cleanupMessageToken == token else { return }
            self.cleanupMessage = nil
        }
    }

    public func cleanupNow() {
        let days = autoCleanupDays > 0 ? autoCleanupDays : 30
        let removed = removeItems(olderThan: days)
        let pinnedCount = pinnedItems.count

        if removed > 0 {
            saveItemsToDisk()
            showCleanupMessage(tr("Đã xoá \(removed) mục cũ hơn \(days) ngày.", "Cleaned \(removed) items older than \(days) days."))
        } else if items.isEmpty {
            showCleanupMessage(tr("Lịch sử đang trống, không có gì để dọn.", "Clipboard history is empty, nothing to clean."))
        } else if items.count == pinnedCount {
            showCleanupMessage(tr("Chỉ còn \(pinnedCount) mục đã ghim — luôn được giữ lại.", "Only \(pinnedCount) pinned items left — protected from cleanup."))
        } else {
            showCleanupMessage(tr("Không có mục nào cũ hơn \(days) ngày. Dùng \"Xoá tất cả\" để dọn ngay.", "No items older than \(days) days. Use \"Clear All\" to clean immediately."))
        }
    }

    public func requestClearAllUnpinned() {
        guard !pendingClearAllConfirm else {
            pendingClearAllConfirm = false
            pendingClearAllToken &+= 1
            historyResetGeneration &+= 1
            let unpinned = items.filter { !$0.isPinned }
            for item in unpinned {
                deleteAssociatedImage(for: item)
                thumbnailCache.removeObject(forKey: item.id.uuidString as NSString)
            }
            let removed = unpinned.count
            items = items.filter { $0.isPinned }
            saveItemsToDisk()
            let msg = removed > 0
                ? tr("Đã xoá \(removed) mục (giữ mục đã ghim).", "Cleared \(removed) items (kept pinned).")
                : tr("Không có mục nào để xoá.", "Nothing to delete.")
            showCleanupMessage(msg)
            showHUDToast(msg)
            return
        }

        let unpinned = items.filter { !$0.isPinned }.count
        guard unpinned > 0 else {
            let msg = tr("Chỉ còn mục đã ghim.", "Only pinned items remain.")
            showCleanupMessage(msg)
            showHUDToast(msg)
            return
        }

        pendingClearAllConfirm = true
        pendingClearAllToken &+= 1
        let token = pendingClearAllToken
        showCleanupMessage(tr("Bấm lần nữa để xoá \(unpinned) mục chưa ghim.", "Press again to delete \(unpinned) unpinned items."))
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.pendingClearAllToken == token else { return }
            self.pendingClearAllConfirm = false
        }
    }

    public func applyRetentionPolicy() {
        guard autoCleanupDays > 0 else { return }
        let removed = removeItems(olderThan: autoCleanupDays)
        if removed > 0 {
            saveItemsToDisk()
        }
    }

    @discardableResult
    private func removeItems(olderThan days: Int) -> Int {
        guard days > 0 else { return 0 }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let expired = items.filter { !$0.isPinned && $0.timestamp < cutoff }
        for item in expired {
            deleteAssociatedImage(for: item)
        }
        let before = items.count
        items.removeAll { !$0.isPinned && $0.timestamp < cutoff }
        return before - items.count
    }

    // MARK: - Paste & Copy Actions

    private func writeItemToPasteboard(_ item: ClipItem, plainTextOnly: Bool) {
        let pb = NSPasteboard.general
        pb.clearContents()

        if plainTextOnly, let text = item.plainText {
            pb.setString(text, forType: .string)
        } else {
            switch item.type {
            case .file:
                if let paths = item.fileURLs, !paths.isEmpty {
                    let urls = paths.map { NSURL(fileURLWithPath: $0) }
                    pb.writeObjects(urls)
                } else if let text = item.plainText {
                    pb.setString(text, forType: .string)
                }
            case .image:
                var pngData: Data?
                if let fileName = item.imageFileName {
                    let fileURL = imagesDirURL.appendingPathComponent(fileName)
                    if FileManager.default.fileExists(atPath: fileURL.path) {
                        pngData = try? Data(contentsOf: fileURL)
                    }
                }
                if pngData == nil { pngData = item.imageData }
                if let data = pngData {
                    pb.setData(data, forType: .png)
                }
            case .rtf:
                if let rtf = item.rtfData { pb.setData(rtf, forType: .rtf) }
                if let text = item.plainText { pb.setString(text, forType: .string) }
            case .text, .url, .color, .all, .pinned:
                if let text = item.plainText { pb.setString(text, forType: .string) }
            }
        }

        self.suppressChangeCount = pb.changeCount
        self.lastChangeCount = pb.changeCount
    }

    /// Sao chép vào clipboard (không tự bấm ⌘V), đẩy lên #1 nếu bật MRU.
    public func copyItemOnly(_ item: ClipItem, plainTextOnly: Bool = false) {
        writeItemToPasteboard(item, plainTextOnly: plainTextOnly)
        if promoteOnPaste {
            promoteToTop(id: item.id)
        }
        if playSoundFeedback { NSSound(named: "Tink")?.play() }
        showHUDToast(plainTextOnly ? tr("Đã chép dạng chữ thuần", "Copied as plain text") : tr("Đã sao chép vào Clipboard", "Copied to Clipboard"))
    }

    /// Sao chép một chuỗi phụ trợ (ví dụ mã RGB/HSL) vào clipboard.
    public func copyRawString(_ text: String, label: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        self.suppressChangeCount = pb.changeCount
        self.lastChangeCount = pb.changeCount
        showHUDToast(tr("Đã chép \(label)", "Copied \(label)"))
    }

    public func openItemExternally(_ item: ClipItem) {
        if item.type == .url, let raw = item.plainText, let url = URL(string: raw) {
            hideHUD(restorePreviousApp: false)
            NSWorkspace.shared.open(url)
        } else if item.type == .file, let first = item.fileURLs?.first {
            hideHUD(restorePreviousApp: false)
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: first)])
        }
    }

    /// Dán trực tiếp vào ứng dụng trước đó VÀ đẩy mục vừa dùng lên vị trí #1 nếu bật MRU.
    public func pasteItem(_ item: ClipItem, plainTextOnly: Bool = false) {
        writeItemToPasteboard(item, plainTextOnly: plainTextOnly)
        if promoteOnPaste {
            promoteToTop(id: item.id)
        }
        if playSoundFeedback { NSSound(named: "Pop")?.play() }

        let targetApp = previousApp ?? NSWorkspace.shared.runningApplications.first(where: { $0.isActive && $0.bundleIdentifier != Bundle.main.bundleIdentifier })
        hideHUD(restorePreviousApp: false)

        if let app = targetApp {
            if #available(macOS 14.0, *) {
                app.activate()
            } else {
                app.activate(options: [.activateIgnoringOtherApps])
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            let src = CGEventSource(stateID: .combinedSessionState)
            if let down = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: true) {
                down.flags = .maskCommand
                down.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
                down.post(tap: .cgSessionEventTap)
            }
            if let up = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: false) {
                up.flags = .maskCommand
                up.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
                up.post(tap: .cgSessionEventTap)
            }
        }
    }

    // MARK: - Image File Management

    public func imageURL(for item: ClipItem) -> URL? {
        guard item.type == .image else { return nil }
        if let fileName = item.imageFileName {
            let url = imagesDirURL.appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        let fallback = imagesDirURL.appendingPathComponent("\(item.id.uuidString).png")
        if FileManager.default.fileExists(atPath: fallback.path) { return fallback }
        return nil
    }

    public func deleteAssociatedImage(for item: ClipItem) {
        guard item.type == .image else { return }
        if let fileName = item.imageFileName {
            deleteFileNamed(fileName)
        }
        deleteFileNamed("\(item.id.uuidString).png")
    }

    private func deleteFileNamed(_ fileName: String) {
        let fileURL = imagesDirURL.appendingPathComponent(fileName)
        persistenceQueue.async {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
    }

    // MARK: - Floating HUD Window Management

    public func toggleHUD() {
        if isHUDVisible {
            hideHUD()
        } else {
            showHUD()
        }
    }

    // MARK: - Smart HUD Frame Calculation (Testable, Multi-Monitor & Edge-Safe)

    public nonisolated static func computeHUDFrame(
        visibleFrame: NSRect,
        mouseLocation: NSPoint,
        panelSize: NSSize,
        mode: ClipboardHUDPositionMode,
        savedOrigin: NSPoint?,
        margin: CGFloat = 10
    ) -> NSRect {
        let clampedW = min(panelSize.width, max(320, visibleFrame.width - margin * 2))
        let clampedH = min(panelSize.height, max(320, visibleFrame.height - margin * 2))

        let rawX: CGFloat
        let rawY: CGFloat

        switch mode {
        case .atCursor:
            // Đặt vùng danh sách (#1/#2) sát ngay vị trí chuột để di chuyển ngắn nhất
            rawX = mouseLocation.x - min(140, clampedW * 0.28)
            rawY = mouseLocation.y - clampedH + 110
        case .center:
            rawX = visibleFrame.midX - (clampedW / 2)
            rawY = visibleFrame.midY - (clampedH / 2) + 32
        case .rememberLast:
            if let saved = savedOrigin {
                rawX = saved.x
                rawY = saved.y
            } else {
                rawX = visibleFrame.midX - (clampedW / 2)
                rawY = visibleFrame.midY - (clampedH / 2) + 32
            }
        }

        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - clampedW - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - clampedH - margin)

        let finalX = min(max(rawX, minX), maxX).rounded()
        let finalY = min(max(rawY, minY), maxY).rounded()
        return NSRect(x: finalX, y: finalY, width: clampedW, height: clampedH)
    }

    private var savedHUDOrigin: NSPoint? {
        get {
            guard UserDefaults.standard.object(forKey: "clipboard_hud_saved_x") != nil,
                  UserDefaults.standard.object(forKey: "clipboard_hud_saved_y") != nil else {
                return nil
            }
            return NSPoint(
                x: UserDefaults.standard.double(forKey: "clipboard_hud_saved_x"),
                y: UserDefaults.standard.double(forKey: "clipboard_hud_saved_y")
            )
        }
        set {
            if let pt = newValue {
                UserDefaults.standard.set(Double(pt.x), forKey: "clipboard_hud_saved_x")
                UserDefaults.standard.set(Double(pt.y), forKey: "clipboard_hud_saved_y")
            } else {
                UserDefaults.standard.removeObject(forKey: "clipboard_hud_saved_x")
                UserDefaults.standard.removeObject(forKey: "clipboard_hud_saved_y")
            }
        }
    }

    private func resizeVisibleHUDPanel() {
        guard isHUDVisible, let panel = hudPanel else { return }
        let newSize = NSSize(width: activeHUDWidth, height: Self.hudHeight)
        let currentFrame = panel.frame
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let margin: CGFloat = 10
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - newSize.width - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - newSize.height - margin)
        let clampedX = min(max(currentFrame.origin.x, minX), maxX).rounded()
        let clampedY = min(max(currentFrame.origin.y, minY), maxY).rounded()
        isProgrammaticHUDFrameUpdate = true
        panel.setFrame(NSRect(x: clampedX, y: clampedY, width: newSize.width, height: newSize.height), display: true, animate: true)
        isProgrammaticHUDFrameUpdate = false
    }

    public func showHUD() {
        guard !isHUDVisible else { return }

        // 1. Sync pasteboard SYNCHRONOUSLY before displaying so anything just copied is ALWAYS #1!
        checkPasteboard()

        // 2. Remember target app to paste back into
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            self.previousApp = front
        }

        // 3. Reset transient UI state & select #1 (latest copied item)
        self.searchText = ""
        self.selectedFilter = .all
        self.selectedIndex = 0
        self.isShowingHUDSettings = false
        self.hudToast = nil
        self.pendingClearAllConfirm = false
        gIsClipboardSearchEmpty = true
        self.isHUDVisible = true
        gIsClipboardHUDVisible = true
        self.hudOpenToken &+= 1
        self.keyboardScrollToken &+= 1

        if hudPanel == nil {
            createHUDPanel()
        }

        if let panel = hudPanel {
            if panel.contentView == nil {
                panel.contentView = NSHostingView(rootView: ClipboardOverlayView(manager: self))
            }

            let mouseLoc = NSEvent.mouseLocation
            let screen: NSScreen?
            if hudPositionMode == .rememberLast, let saved = savedHUDOrigin {
                screen = NSScreen.screens.first(where: { NSPointInRect(saved, $0.frame) })
                    ?? NSScreen.screens.first(where: { NSPointInRect(mouseLoc, $0.frame) })
                    ?? NSScreen.main
                    ?? NSScreen.screens.first
            } else {
                screen = NSScreen.screens.first(where: { NSPointInRect(mouseLoc, $0.frame) })
                    ?? NSScreen.main
                    ?? NSScreen.screens.first
            }
            guard let screen else {
                hideHUD(restorePreviousApp: false)
                return
            }

            let targetFrame = Self.computeHUDFrame(
                visibleFrame: screen.visibleFrame,
                mouseLocation: mouseLoc,
                panelSize: NSSize(width: activeHUDWidth, height: Self.hudHeight),
                mode: hudPositionMode,
                savedOrigin: savedHUDOrigin
            )

            pendingDraggedHUDOrigin = nil
            isProgrammaticHUDFrameUpdate = true
            panel.setFrame(targetFrame, display: true)
            isProgrammaticHUDFrameUpdate = false
            panel.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    public func hideHUD(restorePreviousApp: Bool = true) {
        guard isHUDVisible || gIsClipboardHUDVisible else { return }
        if let dragged = pendingDraggedHUDOrigin {
            savedHUDOrigin = dragged
            pendingDraggedHUDOrigin = nil
        } else if hudPositionMode == .rememberLast, let frame = hudPanel?.frame {
            savedHUDOrigin = frame.origin
        }
        quickLookController.close()
        self.isQuickLookVisible = false
        gIsClipboardQuickLookOpen = false
        gCanQuickLookSelectedItem = false
        self.isHUDVisible = false
        self.isShowingHUDSettings = false
        gIsClipboardHUDVisible = false
        self.hudToast = nil
        self.pendingClearAllConfirm = false
        hudPanel?.orderOut(nil)
        // Release SwiftUI hosting view & caches immediately so idle RAM stays ~17 MB!
        hudPanel?.contentView = nil
        thumbnailCache.removeAllObjects()
        appIconCache.removeAllObjects()
        inflightThumbnails.removeAll()
        missingThumbnails.removeAll()
        quickLookCache.clearAll()

        if restorePreviousApp, let app = previousApp {
            if #available(macOS 14.0, *) {
                app.activate()
            } else {
                app.activate(options: [.activateIgnoringOtherApps])
            }
        }
    }

    private func createHUDPanel() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: activeHUDWidth, height: Self.hudHeight),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isOpaque = false
        panel.hidesOnDeactivate = false

        let delegate = ClipboardHUDPanelDelegate(
            onResign: { [weak self] in
                guard let self else { return }
                // Keep HUD open when focus moves into our own native Quick Look panel
                if self.isQuickLookVisible { return }
                self.hideHUD(restorePreviousApp: false)
            },
            onMove: { [weak self] origin in
                guard let self, self.isHUDVisible, !self.isProgrammaticHUDFrameUpdate else { return }
                self.pendingDraggedHUDOrigin = origin
            }
        )
        panel.delegate = delegate
        self.hudDelegate = delegate
        self.hudPanel = panel
    }

    // MARK: - Disk Persistence (Serialized Queue — Zero Concurrent Write Races)

    private func saveItemsToDisk() {
        let itemsToSave = self.items
        let url = self.storageURL
        persistenceQueue.async {
            do {
                let data = try JSONEncoder().encode(itemsToSave)
                try data.write(to: url, options: .atomic)
            } catch {
                appLog("Failed to save clipboard items: \(error.localizedDescription)")
            }
        }
    }

    private func loadItemsFromDiskAsync() {
        let storageURL = self.storageURL
        let imagesDirURL = self.imagesDirURL
        persistenceQueue.async { [weak self] in
            var loaded: [ClipItem] = []
            var modified = false

            if FileManager.default.fileExists(atPath: storageURL.path) {
                do {
                    let data = try Data(contentsOf: storageURL)
                    loaded = try JSONDecoder().decode([ClipItem].self, from: data)

                    for i in 0..<loaded.count {
                        if loaded[i].type == .image {
                            let fileName = loaded[i].imageFileName ?? "\(loaded[i].id.uuidString).png"
                            let fileURL = imagesDirURL.appendingPathComponent(fileName)

                            if !FileManager.default.fileExists(atPath: fileURL.path), let imgData = loaded[i].imageData {
                                try? imgData.write(to: fileURL, options: .atomic)
                            }
                            if loaded[i].imageFileName == nil {
                                loaded[i].imageFileName = fileName
                                modified = true
                            }
                            if loaded[i].imageData != nil && FileManager.default.fileExists(atPath: fileURL.path) {
                                loaded[i].imageData = nil
                                modified = true
                            }
                        }
                        if let rtf = loaded[i].rtfData, rtf.count > Self.maxStoredRTFBytes {
                            loaded[i].rtfData = nil
                            modified = true
                        }
                    }

                    // Ensure latest-copied items are strictly sorted newest-first on load
                    loaded.sort { $0.timestamp > $1.timestamp }
                } catch {
                    appLog("Failed to load clipboard items: \(error.localizedDescription)")
                }
            }

            let finalItems = loaded
            let needsSave = modified
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.items.isEmpty {
                    self.items = finalItems
                } else {
                    let existingIDs = Set(self.items.map(\.id))
                    self.items.append(contentsOf: finalItems.filter { !existingIDs.contains($0.id) })
                    self.items.sort { $0.timestamp > $1.timestamp }
                }
                self.applyRetentionPolicy()
                let trimmed = self.trimItems()
                if needsSave || trimmed {
                    self.saveItemsToDisk()
                }
                self.cleanupOrphanImages(validItems: self.items)
                // Capture whatever is currently on NSPasteboard.general if not already top item
                self.checkPasteboard()
            }
        }
    }

    private func cleanupOrphanImages(validItems: [ClipItem]) {
        let imagesDir = self.imagesDirURL
        persistenceQueue.async {
            guard let files = try? FileManager.default.contentsOfDirectory(atPath: imagesDir.path) else { return }
            var validFileNames = Set<String>()
            for item in validItems where item.type == .image {
                if let f = item.imageFileName { validFileNames.insert(f) }
                validFileNames.insert("\(item.id.uuidString).png")
            }
            for file in files {
                if !validFileNames.contains(file) && (file.hasSuffix(".png") || file.hasSuffix(".jpg") || file.hasSuffix(".tiff")) {
                    let fileURL = imagesDir.appendingPathComponent(file)
                    try? FileManager.default.removeItem(at: fileURL)
                }
            }
        }
    }

    // Helper: Strict Hex Color Parser
    public func parseHexColor(_ str: String) -> String? {
        let cleaned = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.hasPrefix("#") else { return nil }
        let hex = String(cleaned.dropFirst())
        guard hex.count == 3 || hex.count == 6 || hex.count == 8 else { return nil }
        let scanner = Scanner(string: hex)
        var hexNumber: UInt64 = 0
        if scanner.scanHexInt64(&hexNumber), scanner.isAtEnd {
            return cleaned
        }
        return nil
    }
}

@MainActor
private final class ClipboardHUDPanelDelegate: NSObject, NSWindowDelegate {
    private let onResign: @MainActor () -> Void
    private let onMove: @MainActor (NSPoint) -> Void
    init(onResign: @escaping @MainActor () -> Void, onMove: @escaping @MainActor (NSPoint) -> Void) {
        self.onResign = onResign
        self.onMove = onMove
    }
    func windowDidResignKey(_ notification: Notification) {
        onResign()
    }
    func windowDidMove(_ notification: Notification) {
        if let win = notification.object as? NSWindow {
            onMove(win.frame.origin)
        }
    }
}

// MARK: - Thumbnail

extension ClipboardManager {
    nonisolated static func thumbnailPNG(from data: Data, maxPixelSize: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
              ] as CFDictionary)
        else { return nil }
        let output = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, thumb, nil)
        return CGImageDestinationFinalize(dest) ? output as Data : nil
    }
}
