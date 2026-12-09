import Foundation
import AppKit
import ImageIO
import CoreGraphics
import Quartz
import QuickLookThumbnailing
import UniformTypeIdentifiers

// MARK: - Lightweight File Metadata for Clipboard Preview

public struct ClipboardFileMetadata: Sendable, Equatable {
    public let path: String
    public let exists: Bool
    public let isDirectory: Bool
    public let kindDescription: String
    public let sizeText: String?
    public let extraDetail: String? // e.g., "1024 × 1024 px" or "12 trang" or "8 mục"
    public let isImageLike: Bool
    public let isVideoOrAudio: Bool
    public let isPDF: Bool
    public let textSnippet: String?

    public static func inspect(path: String) -> ClipboardFileMetadata {
        let fm = FileManager.default
        var isDirObj: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDirObj) else {
            return ClipboardFileMetadata(
                path: path,
                exists: false,
                isDirectory: false,
                kindDescription: tr("Không tìm thấy tệp", "File missing"),
                sizeText: nil,
                extraDetail: nil,
                isImageLike: false,
                isVideoOrAudio: false,
                isPDF: false,
                textSnippet: nil
            )
        }

        let isDir = isDirObj.boolValue
        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()
        let utType: UTType? = isDir ? .folder : (UTType(filenameExtension: ext) ?? (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType))

        let kindDesc: String = {
            if isDir { return tr("Thư mục", "Folder") }
            if let desc = utType?.localizedDescription, !desc.isEmpty {
                return desc.prefix(1).uppercased() + desc.dropFirst()
            }
            return ext.isEmpty ? tr("Tệp tin", "File") : ext.uppercased()
        }()

        let isImage = !isDir && (utType?.conforms(to: .image) ?? ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "tif", "bmp", "ico", "svg", "icns", "psd", "raw", "cr2", "nef", "arw", "dng"].contains(ext))
        let isPDF = !isDir && (utType?.conforms(to: .pdf) ?? (ext == "pdf"))
        let isMedia = !isDir && ((utType?.conforms(to: .audiovisualContent) ?? false) || (utType?.conforms(to: .audio) ?? false) || ["mp4", "mov", "m4v", "mkv", "avi", "webm", "mp3", "m4a", "wav", "flac", "aac", "ogg"].contains(ext))
        let isPlainText = !isDir && !isImage && !isPDF && !isMedia && (
            (utType?.conforms(to: .text) ?? false) ||
            (utType?.conforms(to: .sourceCode) ?? false) ||
            (utType?.conforms(to: .json) ?? false) ||
            (utType?.conforms(to: .xml) ?? false) ||
            ["txt", "md", "markdown", "json", "yaml", "yml", "toml", "csv", "log", "swift", "py", "js", "ts", "tsx", "jsx", "html", "css", "sh", "zsh", "c", "cpp", "h", "m", "rs", "go", "java", "kt", "sql", "ini", "env", "plist"].contains(ext)
        )

        var sizeText: String? = nil
        var extraDetail: String? = nil
        var textSnippet: String? = nil

        if isDir {
            if let items = try? fm.contentsOfDirectory(atPath: path) {
                let visibleCount = items.filter { !$0.hasPrefix(".") }.count
                extraDetail = tr("\(visibleCount) mục", "\(visibleCount) items")
            }
        } else {
            let attrs = try? fm.attributesOfItem(atPath: path)
            let byteSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            if byteSize > 0 {
                sizeText = ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
            }

            if isImage {
                if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                   let pw = props[kCGImagePropertyPixelWidth] as? Int,
                   let ph = props[kCGImagePropertyPixelHeight] as? Int,
                   pw > 0 && ph > 0 {
                    extraDetail = "\(pw) × \(ph) px"
                }
            } else if isPDF {
                if let pdf = CGPDFDocument(url as CFURL), pdf.numberOfPages > 0 {
                    extraDetail = tr("\(pdf.numberOfPages) trang", "\(pdf.numberOfPages) pages")
                }
            } else if isPlainText && byteSize > 0 && byteSize <= 512_000 {
                if let fh = try? FileHandle(forReadingFrom: url) {
                    defer { try? fh.close() }
                    if let chunk = try? fh.read(upToCount: 4096), !chunk.isEmpty {
                        if let str = String(data: chunk, encoding: .utf8) ?? String(data: chunk, encoding: .isoLatin1) {
                            let cleaned = str.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !cleaned.isEmpty {
                                textSnippet = cleaned
                            }
                        }
                    }
                }
            }
        }

        return ClipboardFileMetadata(
            path: path,
            exists: true,
            isDirectory: isDir,
            kindDescription: kindDesc,
            sizeText: sizeText,
            extraDetail: extraDetail,
            isImageLike: isImage,
            isVideoOrAudio: isMedia,
            isPDF: isPDF,
            textSnippet: textSnippet
        )
    }
}

// MARK: - Bounded QuickLook Thumbnail & Metadata Cache (Purged 100% on HUD Close)

@MainActor
public final class ClipboardQuickLookCache {
    public struct CachedThumb {
        public let image: NSImage
        public let isRichThumbnail: Bool // true = real QuickLook visual preview; false = file icon
    }

    private final class ThumbBox: NSObject {
        let value: CachedThumb
        init(_ value: CachedThumb) { self.value = value }
    }
    private final class MetaBox: NSObject {
        let value: ClipboardFileMetadata
        init(_ value: ClipboardFileMetadata) { self.value = value }
    }

    private let previewCache: NSCache<NSString, ThumbBox> = {
        let c = NSCache<NSString, ThumbBox>()
        c.countLimit = 24
        c.totalCostLimit = 8 * 1024 * 1024 // <= 8 MB peak while HUD is open
        return c
    }()
    private let rowThumbCache: NSCache<NSString, ThumbBox> = {
        let c = NSCache<NSString, ThumbBox>()
        c.countLimit = 48
        c.totalCostLimit = 2 * 1024 * 1024
        return c
    }()
    private let fileIconCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 48
        return c
    }()
    private let metadataCache: NSCache<NSString, MetaBox> = {
        let c = NSCache<NSString, MetaBox>()
        c.countLimit = 48
        return c
    }()

    private var inflightPreview: Set<String> = []
    private var inflightRow: Set<String> = []
    private var inflightMeta: Set<String> = []
    private let ioQueue = DispatchQueue(label: "com.opensource.hypermac.clipboard.quicklook", qos: .userInitiated)

    public func fileIcon(for path: String) -> NSImage {
        let key = path as NSString
        if let cached = fileIconCache.object(forKey: key) {
            return cached
        }
        let icon: NSImage
        if FileManager.default.fileExists(atPath: path) {
            icon = NSWorkspace.shared.icon(forFile: path)
        } else {
            let ext = (path as NSString).pathExtension
            if !ext.isEmpty, let ut = UTType(filenameExtension: ext) {
                icon = NSWorkspace.shared.icon(for: ut)
            } else {
                icon = NSImage(systemSymbolName: "doc.fill", accessibilityDescription: nil) ?? NSImage(size: NSSize(width: 32, height: 32))
            }
        }
        icon.size = NSSize(width: 32, height: 32)
        fileIconCache.setObject(icon, forKey: key)
        return icon
    }

    public func metadata(for path: String, onReady: @escaping @MainActor () -> Void) -> ClipboardFileMetadata? {
        let key = path as NSString
        if let cached = metadataCache.object(forKey: key) {
            return cached.value
        }
        if inflightMeta.contains(path) { return nil }
        inflightMeta.insert(path)
        ioQueue.async { [weak self] in
            let inspected = ClipboardFileMetadata.inspect(path: path)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inflightMeta.remove(path)
                self.metadataCache.setObject(MetaBox(inspected), forKey: path as NSString)
                onReady()
            }
        }
        return nil
    }

    /// Small thumbnail for left list rows (real visual thumbnail via QuickLookThumbnailing or fast CGImageSource).
    public func rowThumbnail(for path: String, onReady: @escaping @MainActor () -> Void) -> CachedThumb? {
        let key = path as NSString
        if let cached = rowThumbCache.object(forKey: key) {
            return cached.value
        }
        if inflightRow.contains(path) { return nil }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        inflightRow.insert(path)

        let url = URL(fileURLWithPath: path)
        let req = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 56, height: 48),
            scale: 2.0,
            representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            let resultImage = rep?.nsImage
            let isRich = (rep?.type == .thumbnail || rep?.type == .lowQualityThumbnail)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inflightRow.remove(path)
                if let img = resultImage {
                    let box = ThumbBox(CachedThumb(image: img, isRichThumbnail: isRich))
                    self.rowThumbCache.setObject(box, forKey: path as NSString, cost: 16_384)
                }
                onReady()
            }
        }
        return nil
    }

    /// Large crisp QuickLook visual preview for the right Preview Pane (supports ALL native macOS formats!).
    public func previewThumbnail(for path: String, onReady: @escaping @MainActor () -> Void) -> CachedThumb? {
        let key = path as NSString
        if let cached = previewCache.object(forKey: key) {
            return cached.value
        }
        if inflightPreview.contains(path) { return nil }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        inflightPreview.insert(path)

        let url = URL(fileURLWithPath: path)
        // Fast direct ImageIO path for standard raster images (sub-15ms, ultra-sharp orientation-aware decode)
        let ext = url.pathExtension.lowercased()
        let fastImageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "tif", "bmp", "icns", "ico"]
        if fastImageExts.contains(ext) {
            ioQueue.async { [weak self] in
                let decoded: NSImage? = autoreleasepool {
                    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                              kCGImageSourceCreateThumbnailFromImageAlways: true,
                              kCGImageSourceCreateThumbnailWithTransform: true,
                              kCGImageSourceThumbnailMaxPixelSize: 760,
                          ] as CFDictionary) else {
                        return nil
                    }
                    return NSImage(cgImage: cg, size: NSSize(width: CGFloat(cg.width) / 2, height: CGFloat(cg.height) / 2))
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    if let img = decoded {
                        self.inflightPreview.remove(path)
                        let cost = Int(img.size.width * img.size.height * 4)
                        self.previewCache.setObject(ThumbBox(CachedThumb(image: img, isRichThumbnail: true)), forKey: path as NSString, cost: max(cost, 32_768))
                        onReady()
                    } else {
                        // Fall back to QuickLook daemon if ImageIO couldn't decode (e.g., unusual codec)
                        self.requestQLPreview(url: url, path: path, onReady: onReady)
                    }
                }
            }
            return nil
        }

        requestQLPreview(url: url, path: path, onReady: onReady)
        return nil
    }

    private func requestQLPreview(url: URL, path: String, onReady: @escaping @MainActor () -> Void) {
        let req = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 560, height: 420),
            scale: 2.0,
            representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            let resultImage = rep?.nsImage
            let isRich = (rep?.type == .thumbnail || rep?.type == .lowQualityThumbnail)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inflightPreview.remove(path)
                if let img = resultImage {
                    let cost = Int(img.size.width * img.size.height * 4)
                    self.previewCache.setObject(ThumbBox(CachedThumb(image: img, isRichThumbnail: isRich)), forKey: path as NSString, cost: max(cost, 32_768))
                }
                onReady()
            }
        }
    }

    public func isPreviewLoading(for path: String) -> Bool {
        inflightPreview.contains(path)
    }

    public func clearAll() {
        previewCache.removeAllObjects()
        rowThumbCache.removeAllObjects()
        fileIconCache.removeAllObjects()
        metadataCache.removeAllObjects()
        inflightPreview.removeAll()
        inflightRow.removeAll()
        inflightMeta.removeAll()
    }
}

// MARK: - Native macOS Quick Look Popup Window (QLPreviewView — Full Interactive Playback, PDF, Zoom, 3D, Office)

@MainActor
public final class ClipboardQuickLookController: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var qlView: QLPreviewView?
    public private(set) var isVisible: Bool = false
    public private(set) var currentURL: URL?
    public var onClose: (@MainActor () -> Void)?

    public func show(url: URL, relativeTo anchorFrame: NSRect?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        currentURL = url

        let targetSize = NSSize(width: 680, height: 520)
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(origin: .zero, size: targetSize),
                styleMask: [.titled, .closable, .resizable, .utilityWindow, .hudWindow],
                backing: .buffered,
                defer: false
            )
            p.isFloatingPanel = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.hidesOnDeactivate = false
            p.minSize = NSSize(width: 420, height: 320)
            p.delegate = self

            if let ql = QLPreviewView(frame: NSRect(origin: .zero, size: targetSize), style: .normal) {
                ql.shouldCloseWithWindow = false
                ql.autostarts = true
                ql.autoresizingMask = [.width, .height]
                p.contentView = ql
                self.qlView = ql
            }
            self.panel = p
        }

        guard let panel else { return }
        panel.title = url.lastPathComponent
        qlView?.previewItem = url as NSURL

        if !isVisible {
            let mouseLoc = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSPointInRect(mouseLoc, $0.frame) }) ?? NSScreen.main ?? NSScreen.screens.first
            let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let w = min(targetSize.width, vf.width - 40)
            let h = min(targetSize.height, vf.height - 40)

            var x = vf.midX - w / 2
            var y = vf.midY - h / 2
            if let anchor = anchorFrame {
                // Place neatly beside the Clipboard HUD if room permits, otherwise centered cleanly
                if anchor.maxX + 14 + w <= vf.maxX - 10 {
                    x = anchor.maxX + 14
                    y = min(max(anchor.midY - h / 2, vf.minY + 12), vf.maxY - h - 12)
                } else if anchor.minX - 14 - w >= vf.minX + 10 {
                    x = anchor.minX - 14 - w
                    y = min(max(anchor.midY - h / 2, vf.minY + 12), vf.maxY - h - 12)
                }
            }
            panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded()), display: true)
            isVisible = true
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    public func updateIfVisible(url: URL?) {
        guard isVisible else { return }
        guard let url, FileManager.default.fileExists(atPath: url.path) else {
            close()
            return
        }
        if currentURL == url { return }
        currentURL = url
        panel?.title = url.lastPathComponent
        qlView?.previewItem = url as NSURL
    }

    public func close() {
        guard isVisible || panel != nil else { return }
        isVisible = false
        currentURL = nil
        qlView?.previewItem = nil
        qlView?.close()
        qlView = nil
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        onClose?()
    }

    public func windowWillClose(_ notification: Notification) {
        isVisible = false
        currentURL = nil
        qlView?.previewItem = nil
        qlView?.close()
        qlView = nil
        panel?.delegate = nil
        panel?.contentView = nil
        panel = nil
        onClose?()
    }
}
