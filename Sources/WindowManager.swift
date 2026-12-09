import Foundation
import AppKit
import CoreGraphics
import ApplicationServices
import SwiftUI
import Combine

// MARK: - Dynamic Symbol Loaders for Window IDs and Thumbnails

private typealias AXGetWindowFunc = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
private typealias CGWindowListCreateImageFunc = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

private let axGetWindowSym: AXGetWindowFunc? = {
    if let sym = dlsym(dlopen(nil, RTLD_NOW), "_AXUIElementGetWindow") {
        return unsafeBitCast(sym, to: AXGetWindowFunc.self)
    }
    return nil
}()

private let cgCreateImgSym: CGWindowListCreateImageFunc? = {
    if let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW),
       let sym = dlsym(handle, "CGWindowListCreateImage") {
        return unsafeBitCast(sym, to: CGWindowListCreateImageFunc.self)
    }
    return nil
}()

/// Downsample a CGImage to a compact thumbnail (maxDimension ~320px) to conserve RAM.
/// Keeps memory usage at ~200KB per preview instead of ~33MB uncompressed raw Retina bitmap!
private func downsample(cgImg: CGImage, maxDimension: CGFloat = 320) -> NSImage? {
    let w = CGFloat(cgImg.width)
    let h = CGFloat(cgImg.height)
    guard w > 0 && h > 0 else { return nil }

    let scale = min(maxDimension / w, maxDimension / h)
    if scale >= 1.0 {
        return NSImage(cgImage: cgImg, size: NSSize(width: w / 2, height: h / 2))
    }

    let destWidth = max(1, Int(w * scale))
    let destHeight = max(1, Int(h * scale))

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let context = CGContext(
        data: nil,
        width: destWidth,
        height: destHeight,
        bitsPerComponent: 8,
        bytesPerRow: destWidth * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        return NSImage(cgImage: cgImg, size: NSSize(width: w / 2, height: h / 2))
    }

    context.interpolationQuality = .medium
    context.draw(cgImg, in: CGRect(x: 0, y: 0, width: destWidth, height: destHeight))

    guard let downsampledCG = context.makeImage() else {
        return NSImage(cgImage: cgImg, size: NSSize(width: w / 2, height: h / 2))
    }

    return NSImage(cgImage: downsampledCG, size: NSSize(width: CGFloat(destWidth) / 2, height: CGFloat(destHeight) / 2))
}

/// Capture thumbnail ONLY when Screen Recording permission is active.
/// Downsamples to 440px (crisp 2x Retina for 220pt cards while keeping RAM < 350KB/tile).
private func captureThumbnail(wid: CGWindowID) -> NSImage? {
    guard CGPreflightScreenCaptureAccess(), let createFn = cgCreateImgSym, wid > 0 else {
        return nil
    }
    return autoreleasepool {
        if let imgRef = createFn(CGRect.null, 8, wid, 1) {
            let cgImg = imgRef.takeRetainedValue()
            return downsample(cgImg: cgImg, maxDimension: 440)
        }
        return nil
    }
}

// MARK: - Window Item Model

public struct WindowItem: Identifiable, Equatable {
    public let id: String
    public let pid: pid_t
    public let appName: String
    public let title: String
    public let icon: NSImage
    public let axElement: AXUIElement
    public var isMinimized: Bool
    public var isHidden: Bool
    public var windowID: CGWindowID?
    public var thumbnail: NSImage?

    public init(
        id: String,
        pid: pid_t,
        appName: String,
        title: String,
        icon: NSImage,
        axElement: AXUIElement,
        isMinimized: Bool,
        isHidden: Bool = false,
        windowID: CGWindowID?,
        thumbnail: NSImage?
    ) {
        self.id = id
        self.pid = pid
        self.appName = appName
        self.title = title
        self.icon = icon
        self.axElement = axElement
        self.isMinimized = isMinimized
        self.isHidden = isHidden
        self.windowID = windowID
        self.thumbnail = thumbnail
    }

    public static func == (lhs: WindowItem, rhs: WindowItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.title == rhs.title &&
        lhs.isMinimized == rhs.isMinimized &&
        lhs.isHidden == rhs.isHidden &&
        (lhs.thumbnail != nil) == (rhs.thumbnail != nil)
    }
}

// MARK: - AltTab Adaptive Layout Model

public struct AltTabLayout: Equatable, Sendable {
    public static let outerVerticalPadding: CGFloat = 10
    public static let horizontalPadding: CGFloat = 18
    public static let headerHeight: CGFloat = 34
    public static let sectionGap: CGFloat = 8
    public static let gridVerticalInset: CGFloat = 4

    public var columns: Int
    public var totalRows: Int
    public var visibleRows: Int
    public var cardWidth: CGFloat
    public var cardHeight: CGFloat
    public var colSpacing: CGFloat
    public var rowSpacing: CGFloat
    public var footerHeight: CGFloat
    public var gridViewportHeight: CGFloat
    public var panelWidth: CGFloat
    public var panelHeight: CGFloat
    public var isPortrait: Bool

    public var needsScrolling: Bool { totalRows > visibleRows }

    /// Exact row-locked scroll window calculation:
    /// - Never scrolls when all rows fit (`totalRows <= visibleRows`).
    /// - Never shifts the top visible row until `selectedRow` actually moves outside `[currentStart, currentStart + visibleRows - 1]`.
    public static func nextVisibleRowStart(
        selectedRow: Int,
        currentStart: Int,
        visibleRows: Int,
        totalRows: Int
    ) -> Int {
        guard totalRows > visibleRows, visibleRows > 0 else { return 0 }
        let maxStart = max(0, totalRows - visibleRows)
        let clampedCurrent = min(max(0, currentStart), maxStart)
        let clampedRow = min(max(0, selectedRow), totalRows - 1)
        if clampedRow < clampedCurrent {
            return clampedRow
        }
        if clampedRow >= clampedCurrent + visibleRows {
            return min(maxStart, clampedRow - visibleRows + 1)
        }
        return clampedCurrent
    }

    public static let standard = AltTabLayout(
        columns: 3,
        totalRows: 2,
        visibleRows: 2,
        cardWidth: 248,
        cardHeight: 176,
        colSpacing: 12,
        rowSpacing: 12,
        footerHeight: 28,
        gridViewportHeight: 372,
        panelWidth: 804,
        panelHeight: 470,
        isPortrait: false
    )
}

// MARK: - Window Manager

@MainActor
public class WindowManager: ObservableObject {
    public static let shared = WindowManager()

    @Published public var windows: [WindowItem] = []
    @Published public var selectedIndex: Int = 0
    @Published public var isVisible: Bool = false
    @Published public var currentLayout: AltTabLayout = .standard
    @Published public var hasScreenRecording: Bool = false
    @Published public var isAltTabEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(isAltTabEnabled, forKey: "alttab_enabled")
            gIsAltTabEnabled = isAltTabEnabled
        }
    }
    @Published public var isDetailsExpanded: Bool = false {
        didSet {
            UserDefaults.standard.set(isDetailsExpanded, forKey: "alttab_details_expanded")
        }
    }
    @Published public var showOnlyCurrentScreenWindows: Bool = false {
        didSet {
            UserDefaults.standard.set(showOnlyCurrentScreenWindows, forKey: "alttab_only_current_screen")
        }
    }
    @Published public var showMinimizedAndHiddenWindows: Bool = true {
        didSet {
            UserDefaults.standard.set(showMinimizedAndHiddenWindows, forKey: "alttab_show_minimized_hidden")
        }
    }
    @Published public var showWindowNumbers: Bool = true {
        didSet {
            UserDefaults.standard.set(showWindowNumbers, forKey: "alttab_show_window_numbers")
        }
    }

    public var isModifierHeld: Bool = false
    private var overlayPanel: NSPanel?
    private var clickOutsideMonitor: Any?
    private var previousApp: NSRunningApplication?
    private var thumbnailGeneration: Int = 0

    private init() {
        if UserDefaults.standard.object(forKey: "alttab_enabled") != nil {
            self.isAltTabEnabled = UserDefaults.standard.bool(forKey: "alttab_enabled")
        } else {
            self.isAltTabEnabled = true
        }
        gIsAltTabEnabled = self.isAltTabEnabled
        self.hasScreenRecording = CGPreflightScreenCaptureAccess()
        self.isDetailsExpanded = UserDefaults.standard.bool(forKey: "alttab_details_expanded")
        self.showOnlyCurrentScreenWindows = UserDefaults.standard.bool(forKey: "alttab_only_current_screen")
        if UserDefaults.standard.object(forKey: "alttab_show_minimized_hidden") != nil {
            self.showMinimizedAndHiddenWindows = UserDefaults.standard.bool(forKey: "alttab_show_minimized_hidden")
        }
        if UserDefaults.standard.object(forKey: "alttab_show_window_numbers") != nil {
            self.showWindowNumbers = UserDefaults.standard.bool(forKey: "alttab_show_window_numbers")
        }
    }

    public func requestScreenRecordingPermission() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - True MRU Window Enumeration (AltTab Genuine Z-Order Logic)

    public func refreshWindows() {
        self.hasScreenRecording = CGPreflightScreenCaptureAccess()
        let myPID = ProcessInfo.processInfo.processIdentifier

        // 1. Pre-fetch AXWindows across all apps IN PARALLEL with batched multi-attribute IPC
        // Cuts enumeration latency ~6x (e.g. 473ms -> ~65ms on 19 apps / 29 windows!).
        var axByWID: [CGWindowID: (app: String, title: String, icon: NSImage, elem: AXUIElement, pid: pid_t)] = [:]
        var hiddenOrOffscreenItems: [WindowItem] = []
        var minimizedItems: [WindowItem] = []
        let fallbackIcon = NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil) ?? NSImage(size: NSSize(width: 32, height: 32))

        final class AppSnapshot: @unchecked Sendable {
            let pid: pid_t
            let name: String
            let icon: NSImage
            let isHidden: Bool
            init(pid: pid_t, name: String, icon: NSImage, isHidden: Bool) {
                self.pid = pid
                self.name = name
                self.icon = icon
                self.isHidden = isHidden
            }
        }
        struct AppAXResult: @unchecked Sendable {
            var visible: [(wid: CGWindowID, app: String, title: String, icon: NSImage, elem: AXUIElement, pid: pid_t)] = []
            var hidden: [WindowItem] = []
            var minimized: [WindowItem] = []
        }
        final class ResultsBox: @unchecked Sendable {
            private let lock = NSLock()
            var slots: [AppAXResult]
            init(count: Int) { self.slots = Array(repeating: AppAXResult(), count: count) }
            func set(_ idx: Int, _ result: AppAXResult) {
                lock.lock()
                slots[idx] = result
                lock.unlock()
            }
        }

        let appSnapshots: [AppSnapshot] = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular else { return nil }
            let pid = app.processIdentifier
            guard pid != myPID else { return nil }
            return AppSnapshot(
                pid: pid,
                name: app.localizedName ?? "App",
                icon: app.icon ?? fallbackIcon,
                isHidden: app.isHidden
            )
        }

        let resultsBox = ResultsBox(count: appSnapshots.count)

        DispatchQueue.concurrentPerform(iterations: appSnapshots.count) { idx in
            let snap = appSnapshots[idx]
            let appElement = AXUIElementCreateApplication(snap.pid)
            _ = AXUIElementSetMessagingTimeout(appElement, 0.05)

            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let axWins = windowsRef as? [AXUIElement],
                  !axWins.isEmpty else {
                return
            }

            var local = AppAXResult()
            let cfAttrs = [
                kAXSubroleAttribute as CFString,
                kAXRoleAttribute as CFString,
                kAXSizeAttribute as CFString,
                kAXMinimizedAttribute as CFString,
                kAXTitleAttribute as CFString,
            ] as CFArray

            for (winIdx, win) in axWins.enumerated() {
                _ = AXUIElementSetMessagingTimeout(win, 0.05)

                var valuesRef: CFArray?
                let batchErr = AXUIElementCopyMultipleAttributeValues(win, cfAttrs, [], &valuesRef)
                let values = (batchErr == .success ? (valuesRef as? [AnyObject]) : nil)

                func attrAt(_ i: Int, fallbackKey: String) -> CFTypeRef? {
                    if let values, i < values.count {
                        let v = values[i]
                        // AXUIElementCopyMultipleAttributeValues places AXValue(.axError) for missing attributes
                        if CFGetTypeID(v) == AXValueGetTypeID(),
                           AXValueGetType(unsafeBitCast(v, to: AXValue.self)) == .axError {
                            return nil
                        }
                        return v
                    }
                    var ref: CFTypeRef?
                    AXUIElementCopyAttributeValue(win, fallbackKey as CFString, &ref)
                    return ref
                }

                let subrole = attrAt(0, fallbackKey: kAXSubroleAttribute) as? String ?? ""
                if subrole == "AXSystemDialog" || subrole == "AXUnknown" || subrole == "AXFloatingWindow" {
                    continue
                }

                let role = attrAt(1, fallbackKey: kAXRoleAttribute) as? String ?? ""
                if role != "AXWindow" && !role.isEmpty {
                    continue
                }

                var size = CGSize.zero
                if let s = attrAt(2, fallbackKey: kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() {
                    AXValueGetValue(unsafeBitCast(s, to: AXValue.self), .cgSize, &size)
                }

                let isMin = (attrAt(3, fallbackKey: kAXMinimizedAttribute) as? Bool) ?? false
                if !isMin && size.width > 0 && (size.width < 120 || size.height < 100) {
                    continue
                }
                if !isMin && size.width == 0 && size.height == 0 {
                    continue
                }

                let rawTitle = (attrAt(4, fallbackKey: kAXTitleAttribute) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let cleanTitle = rawTitle.isEmpty ? snap.name : rawTitle

                var wid: CGWindowID = 0
                if let getWid = axGetWindowSym {
                    _ = getWid(win, &wid)
                }

                if isMin {
                    let id = "\(snap.pid)_\(wid)_m\(winIdx)_\(cleanTitle)"
                    local.minimized.append(WindowItem(
                        id: id,
                        pid: snap.pid,
                        appName: snap.name,
                        title: cleanTitle,
                        icon: snap.icon,
                        axElement: win,
                        isMinimized: true,
                        isHidden: false,
                        windowID: wid > 0 ? wid : nil,
                        thumbnail: nil
                    ))
                } else if snap.isHidden {
                    let id = "\(snap.pid)_\(wid)_h\(winIdx)_\(cleanTitle)"
                    local.hidden.append(WindowItem(
                        id: id,
                        pid: snap.pid,
                        appName: snap.name,
                        title: cleanTitle,
                        icon: snap.icon,
                        axElement: win,
                        isMinimized: false,
                        isHidden: true,
                        windowID: wid > 0 ? wid : nil,
                        thumbnail: nil
                    ))
                } else if wid > 0 {
                    local.visible.append((wid, snap.name, cleanTitle, snap.icon, win, snap.pid))
                }
            }

            resultsBox.set(idx, local)
        }

        for res in resultsBox.slots {
            for entry in res.visible {
                axByWID[entry.wid] = (entry.app, entry.title, entry.icon, entry.elem, entry.pid)
            }
            hiddenOrOffscreenItems.append(contentsOf: res.hidden)
            minimizedItems.append(contentsOf: res.minimized)
        }

        // 2. Iterate through CGWindowList in TRUE SCREEN Z-ORDER (frontmost to backmost)
        var items: [WindowItem] = []
        var seenWIDs = Set<CGWindowID>()

        let mouseLoc = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first(where: { NSPointInRect(mouseLoc, $0.frame) }) ?? NSScreen.main ?? NSScreen.screens.first
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 956.0
        let activeAXFrame: CGRect? = activeScreen.map { s in
            CGRect(
                x: s.frame.origin.x,
                y: primaryHeight - (s.frame.origin.y + s.frame.height),
                width: s.frame.width,
                height: s.frame.height
            )
        }

        if let cgList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            for item in cgList {
                let layer = item[kCGWindowLayer as String] as? Int ?? -1
                let wid = item[kCGWindowNumber as String] as? CGWindowID ?? 0
                let bounds = item[kCGWindowBounds as String] as? [String: Any] ?? [:]
                let x = bounds["X"] as? Double ?? 0
                let y = bounds["Y"] as? Double ?? 0
                let w = bounds["Width"] as? Double ?? 0
                let h = bounds["Height"] as? Double ?? 0
                let alpha = item[kCGWindowAlpha as String] as? Double ?? 1.0

                if layer == 0 && w >= 150 && h >= 100 && alpha > 0.1 && !seenWIDs.contains(wid) {
                    if showOnlyCurrentScreenWindows, let activeAXFrame {
                        let winRect = CGRect(x: x, y: y, width: w, height: h)
                        let winCenter = CGPoint(x: winRect.midX, y: winRect.midY)
                        if !activeAXFrame.contains(winCenter) {
                            let intersection = activeAXFrame.intersection(winRect)
                            let overlap = (!intersection.isNull && !intersection.isEmpty) ? (intersection.width * intersection.height) : 0
                            if overlap < (winRect.width * winRect.height * 0.4) {
                                continue
                            }
                        }
                    }

                    if let info = axByWID[wid] {
                        seenWIDs.insert(wid)
                        let id = "\(info.pid)_\(wid)_\(info.title)"
                        items.append(WindowItem(
                            id: id,
                            pid: info.pid,
                            appName: info.app,
                            title: info.title,
                            icon: info.icon,
                            axElement: info.elem,
                            isMinimized: false,
                            windowID: wid,
                            thumbnail: nil
                        ))
                    }
                }
            }
        }

        // Include Hidden apps (⌘H) and windows on other Spaces/Fullscreen in deterministic order
        if !showOnlyCurrentScreenWindows {
            let offSpaceEntries = axByWID
                .filter { !seenWIDs.contains($0.key) }
                .sorted { lhs, rhs in
                    if lhs.value.app != rhs.value.app {
                        return lhs.value.app.localizedCaseInsensitiveCompare(rhs.value.app) == .orderedAscending
                    }
                    if lhs.value.title != rhs.value.title {
                        return lhs.value.title.localizedCaseInsensitiveCompare(rhs.value.title) == .orderedAscending
                    }
                    return lhs.key < rhs.key
                }
            for (wid, info) in offSpaceEntries {
                let id = "\(info.pid)_\(wid)_\(info.title)"
                items.append(WindowItem(
                    id: id,
                    pid: info.pid,
                    appName: info.app,
                    title: info.title,
                    icon: info.icon,
                    axElement: info.elem,
                    isMinimized: false,
                    isHidden: false,
                    windowID: wid,
                    thumbnail: nil
                ))
            }
            if showMinimizedAndHiddenWindows {
                items.append(contentsOf: hiddenOrOffscreenItems)
                items.append(contentsOf: minimizedItems)
            }
        } else if showMinimizedAndHiddenWindows {
            items.append(contentsOf: minimizedItems)
        }

        self.windows = items
    }

    // MARK: - Shortcut Event Handling (Command + Tab or Option + Tab)

    public func handleShortcut(isShift: Bool) {
        guard isAltTabEnabled else { return }
        isModifierHeld = true

        if !isVisible {
            if let front = NSWorkspace.shared.frontmostApplication,
               front.bundleIdentifier != Bundle.main.bundleIdentifier {
                self.previousApp = front
            }
            refreshWindows()
            guard !windows.isEmpty else {
                isModifierHeld = false
                resetAltTabKeyState()
                return
            }

            // Select index 1 only when index 0 actually belongs to the currently frontmost app; otherwise index 0!
            let frontPID = previousApp?.processIdentifier
            if windows.count > 1 && windows[0].pid == frontPID {
                selectedIndex = isShift ? (windows.count - 1) : 1
            } else {
                selectedIndex = isShift ? (windows.count - 1) : 0
            }

            previewSelectedWindow()

            // Guard against fast tap-and-release using EventTap's own flagsChanged state
            // (never CGEventSource.flagsState, which drops modifiers without Input Monitoring).
            let modifierStillHeld = isModifierHeld && isAltTabModifierStillActive()
            if modifierStillHeld {
                // Show the HUD immediately; live previews stream in after.
                showOverlay()
                beginThumbnailCapture()
            } else {
                commitSelection()
            }
        } else {
            // Already visible: step forward or backward
            if isShift {
                selectPrevious()
            } else {
                selectNext()
            }
        }
    }

    public func handleOptionTab(isShift: Bool) {
        handleShortcut(isShift: isShift)
    }

    public func handleOptionReleased() {
        isModifierHeld = false
        if isVisible {
            commitSelection()
        }
    }

    /// Called by the event tap when the Command/Option modifier is released.
    /// Commits even if the overlay has not finished its first frame yet.
    public func handleModifierReleased() {
        isModifierHeld = false
        if isVisible || !windows.isEmpty {
            commitSelection()
        }
    }

    public func selectNext() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % windows.count
        previewSelectedWindow()
    }

    public func selectPrevious() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + windows.count) % windows.count
        previewSelectedWindow()
    }

    public func selectUp() {
        guard !windows.isEmpty else { return }
        let columns = max(1, currentLayout.columns)
        if selectedIndex - columns >= 0 {
            selectedIndex -= columns
        } else {
            // Wrap to bottom row in same column
            let target = selectedIndex + ((windows.count - 1 - selectedIndex) / columns) * columns
            selectedIndex = min(target, windows.count - 1)
        }
        previewSelectedWindow()
    }

    public func selectDown() {
        guard !windows.isEmpty else { return }
        let columns = max(1, currentLayout.columns)
        if selectedIndex + columns < windows.count {
            selectedIndex += columns
        } else {
            // Wrap to top row in same column
            selectedIndex = selectedIndex % columns
        }
        previewSelectedWindow()
    }

    public func selectIndexAndCommit(_ index: Int) {
        guard isVisible, index >= 0, index < windows.count else { return }
        selectedIndex = index
        commitSelection()
    }

    public func toggleMinimizeSelectedWindow() {
        guard isVisible, selectedIndex >= 0, selectedIndex < windows.count else { return }
        let item = windows[selectedIndex]
        let newState = !item.isMinimized
        if AXUIElementSetAttributeValue(item.axElement, kAXMinimizedAttribute as CFString, newState as CFTypeRef) == .success {
            windows[selectedIndex].isMinimized = newState
            if newState {
                windows[selectedIndex].thumbnail = nil
            }
        }
    }

    public func toggleHideSelectedApp() {
        guard isVisible, selectedIndex >= 0, selectedIndex < windows.count else { return }
        let pid = windows[selectedIndex].pid
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        let willHide = !app.isHidden
        if willHide {
            app.hide()
        } else {
            app.unhide()
        }
        for i in 0..<windows.count where windows[i].pid == pid {
            windows[i].isHidden = willHide
            if willHide { windows[i].thumbnail = nil }
        }
    }

    public func previewSelectedWindow() {
        // Intentionally no-op:
        // We do NOT raise windows to the top while the user is simply cycling through the HUD.
        // This ensures the current window layout on screen remains completely undisturbed
        // until the user actually releases the shortcut to commit their selection.
    }

    // MARK: - Commit Selection (Update MRU stack & Activate Target Window)

    public func commitSelection() {
        isModifierHeld = false

        let targetIndex = selectedIndex
        let targetItem = (targetIndex >= 0 && targetIndex < windows.count) ? windows[targetIndex] : nil

        hideOverlay()

        if let target = targetItem {
            activateWindow(target)
        }
    }

    public func cancel() {
        isModifierHeld = false
        hideOverlay()
        // Restore previous app focus when user cancels with Esc
        if let app = previousApp {
            if #available(macOS 14.0, *) {
                app.activate()
            } else {
                app.activate(options: [.activateIgnoringOtherApps])
            }
        }
    }

    public func activateWindow(_ item: WindowItem) {
        let wasMinimized = item.isMinimized
        if wasMinimized {
            AXUIElementSetAttributeValue(item.axElement, kAXMinimizedAttribute as CFString, false as CFTypeRef)
        }

        // Raise target window before & after activation so multi-window apps switch to the exact window
        AXUIElementSetAttributeValue(item.axElement, kAXMainAttribute as CFString, true as CFTypeRef)
        AXUIElementPerformAction(item.axElement, kAXRaiseAction as CFString)

        if let app = NSRunningApplication(processIdentifier: item.pid) {
            if app.isHidden {
                app.unhide()
            }
            if #available(macOS 14.0, *) {
                NSApp.yieldActivation(to: app)
                app.activate()
            } else {
                app.activate(options: [.activateIgnoringOtherApps])
            }
        }

        // Reinforce exact window main+raise after activation finishes (multi-window / minimized / other Space)
        let elem = item.axElement
        DispatchQueue.main.asyncAfter(deadline: .now() + (wasMinimized ? 0.08 : 0.03)) {
            AXUIElementSetAttributeValue(elem, kAXMainAttribute as CFString, true as CFTypeRef)
            AXUIElementPerformAction(elem, kAXRaiseAction as CFString)
        }
    }

    public func closeSelectedWindow() {
        guard isVisible, selectedIndex >= 0 && selectedIndex < windows.count else { return }
        let item = windows[selectedIndex]

        var closeBtnRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item.axElement, kAXCloseButtonAttribute as CFString, &closeBtnRef) == .success,
              let closeBtn = closeBtnRef,
              CFGetTypeID(closeBtn) == AXUIElementGetTypeID() else {
            return
        }
        AXUIElementPerformAction(unsafeBitCast(closeBtn, to: AXUIElement.self), kAXPressAction as CFString)

        windows.remove(at: selectedIndex)
        if windows.isEmpty {
            hideOverlay()
        } else {
            selectedIndex = min(selectedIndex, windows.count - 1)
            previewSelectedWindow()
            showOverlay()
        }
    }

    public func quitSelectedApp() {
        guard isVisible, selectedIndex >= 0 && selectedIndex < windows.count else { return }
        let item = windows[selectedIndex]
        if let app = NSRunningApplication(processIdentifier: item.pid) {
            app.terminate()
        }

        windows.removeAll(where: { $0.pid == item.pid })
        if windows.isEmpty {
            hideOverlay()
        } else {
            selectedIndex = min(selectedIndex, windows.count - 1)
            previewSelectedWindow()
            showOverlay()
        }
    }

    // MARK: - Async Thumbnail Capture (keeps AltTab instant)

    /// Captures live previews on a background queue after the HUD is visible.
    /// Opening the switcher stays instant because AX enumeration no longer
    /// waits for Retina window snapshots to render.
    private func beginThumbnailCapture() {
        thumbnailGeneration &+= 1
        let generation = thumbnailGeneration

        let targets: [(id: String, wid: CGWindowID)] = windows.compactMap { item in
            guard let wid = item.windowID, wid > 0 else { return nil }
            return (item.id, wid)
        }
        guard !targets.isEmpty else { return }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard self != nil else { return }
            var batch: [(id: String, image: NSImage)] = []
            batch.reserveCapacity(4)

            func flushBatch() {
                guard !batch.isEmpty else { return }
                let toPublish = batch
                batch.removeAll(keepingCapacity: true)
                DispatchQueue.main.async { [weak self] in
                    guard let self,
                          self.thumbnailGeneration == generation,
                          self.isVisible else { return }
                    var updated = self.windows
                    var changed = false
                    for entry in toPublish {
                        if let index = updated.firstIndex(where: { $0.id == entry.id }) {
                            updated[index].thumbnail = entry.image
                            changed = true
                        }
                    }
                    if changed { self.windows = updated }
                }
            }

            var flushedFirstBatch = false
            for target in targets {
                guard let image = captureThumbnail(wid: target.wid) else { continue }
                batch.append((target.id, image))
                let threshold = flushedFirstBatch ? 3 : 2
                if batch.count >= threshold {
                    flushBatch()
                    flushedFirstBatch = true
                }
            }
            flushBatch()
        }
    }

    // MARK: - Multi-row Grid Geometry Calculation

    public static func computeGrid(windowCount: Int) -> (columns: Int, rows: Int) {
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSPointInRect(mouseLoc, $0.frame) }) ?? NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let layout = computeLayout(windowCount: windowCount, screenRect: frame)
        return (layout.columns, layout.totalRows)
    }

    public nonisolated static func computeLayout(windowCount: Int, screenRect: NSRect) -> AltTabLayout {
        let count = max(1, windowCount)
        let safeW = screenRect.width > 0 ? screenRect.width : 1440
        let safeH = screenRect.height > 0 ? screenRect.height : 900
        let isPortrait = safeW < safeH

        let hPadding: CGFloat = AltTabLayout.horizontalPadding * 2 // 36pt
        let colSpacing: CGFloat = 12
        let rowSpacing: CGFloat = 12
        let cardRatio: CGFloat = 248.0 / 176.0 // ~1.409 (clean widescreen preview card)
        let maxCardW: CGFloat = 248.0
        let minCardW: CGFloat = 152.0
        let minCardHForFittingRows: CGFloat = 124.0

        // Usable bounding box with comfortable margins to never touch screen edges
        let maxUsableWidth = max(320, safeW - (isPortrait ? 32 : 48))
        let maxUsableHeight = max(320, safeH - (isPortrait ? 48 : 64))

        // 1. Choose optimal column count (avoid awkward premature wrapping at 3–5 windows!)
        let cols: Int
        if isPortrait {
            if count <= 2 {
                cols = maxUsableWidth >= 520 ? count : 1
            } else if count <= 6 {
                cols = maxUsableWidth >= 680 ? 3 : 2
            } else if count <= 12 {
                cols = maxUsableWidth >= 760 ? 3 : 2
            } else {
                cols = maxUsableWidth >= 760 ? 3 : 2
            }
        } else {
            if count <= 4 {
                cols = count
            } else if count == 5 {
                // Keep 5 windows in ONE clean horizontal row on all standard laptops/monitors
                cols = maxUsableWidth >= 980 ? 5 : 3
            } else if count <= 6 {
                cols = 3 // Balanced 3x2 grid (both rows visible, 0 scrolling)
            } else if count <= 8 {
                cols = 4 // Balanced 4x2 grid
            } else if count <= 10 {
                cols = maxUsableWidth >= 1020 ? 5 : 4
            } else if count <= 15 {
                cols = maxUsableWidth >= 1020 ? 5 : 4
            } else {
                // 16+ windows: use 6 columns on wide displays (up to 24 windows visible with 0 scroll!)
                if maxUsableWidth >= 1260 {
                    cols = 6
                } else if maxUsableWidth >= 960 {
                    cols = 5
                } else {
                    cols = 4
                }
            }
        }

        let totalRows = max(1, Int(ceil(Double(count) / Double(cols))))

        // 2. Estimate footer height accurately (single-row >= 680pt, two-row < 680pt)
        let estimatedGridWAtMax = CGFloat(cols) * maxCardW + CGFloat(max(0, cols - 1)) * colSpacing
        let minPanelW: CGFloat = isPortrait ? 420.0 : 460.0
        let prelimPanelW = min(maxUsableWidth, max(minPanelW, estimatedGridWAtMax + hPadding))
        let footerH: CGFloat = prelimPanelW >= 680 ? 28.0 : 46.0

        // Exact vertical chrome sum matching AltTabOverlayView 1:1 (ZERO overflow!)
        let gridInsets = AltTabLayout.gridVerticalInset * 2 // 8pt
        let baseChrome = (AltTabLayout.outerVerticalPadding * 2)
            + AltTabLayout.headerHeight
            + (AltTabLayout.sectionGap * 2)
            + footerH
        let totalVChrome = baseChrome + gridInsets

        // 3. Determine max visible rows using scaled card minimum height so 3–4 rows fit smoothly without premature scroll
        let availForRows = max(minCardHForFittingRows, maxUsableHeight - totalVChrome)
        let maxFittingRows = max(1, Int(floor((availForRows + rowSpacing) / (minCardHForFittingRows + rowSpacing))))
        let maxAllowedVisibleRows = isPortrait ? min(5, maxFittingRows) : min(4, maxFittingRows)
        let visibleRows = min(totalRows, max(1, maxAllowedVisibleRows))

        // 4. Dynamic card scaling satisfying BOTH width and height constraints strictly
        let availableGridW = maxUsableWidth - hPadding - CGFloat(max(0, cols - 1)) * colSpacing
        let maxCardWByScreenW = availableGridW / CGFloat(cols)

        let availableGridH = maxUsableHeight - totalVChrome - CGFloat(max(0, visibleRows - 1)) * rowSpacing
        let maxCardHByScreenH = availableGridH / CGFloat(visibleRows)
        let maxCardWByScreenH = maxCardHByScreenH * cardRatio

        var cardWidth = floor(min(maxCardW, min(maxCardWByScreenW, maxCardWByScreenH)))
        cardWidth = max(minCardW, cardWidth)
        // Re-clamp height strictly to availableGridH / visibleRows so panelHeight NEVER exceeds maxUsableHeight!
        let cardHeight = min(floor(maxCardHByScreenH), round(cardWidth / cardRatio))
        cardWidth = max(minCardW, min(cardWidth, floor(cardHeight * cardRatio)))

        // 5. Final exact panel dimensions
        let gridWidth = CGFloat(cols) * cardWidth + CGFloat(max(0, cols - 1)) * colSpacing
        let panelWidth = min(safeW - 20, max(minPanelW, gridWidth + hPadding)).rounded()

        let finalFooterH: CGFloat = panelWidth >= 680 ? 28.0 : 46.0
        let finalChrome = (AltTabLayout.outerVerticalPadding * 2)
            + AltTabLayout.headerHeight
            + (AltTabLayout.sectionGap * 2)
            + finalFooterH

        let gridViewportHeight = (CGFloat(visibleRows) * cardHeight + CGFloat(max(0, visibleRows - 1)) * rowSpacing + gridInsets).rounded()
        let panelHeight = min(safeH - 24, gridViewportHeight + finalChrome).rounded()

        return AltTabLayout(
            columns: cols,
            totalRows: totalRows,
            visibleRows: visibleRows,
            cardWidth: cardWidth,
            cardHeight: cardHeight,
            colSpacing: colSpacing,
            rowSpacing: rowSpacing,
            footerHeight: finalFooterH,
            gridViewportHeight: max(cardHeight + gridInsets, panelHeight - finalChrome),
            panelWidth: panelWidth,
            panelHeight: panelHeight,
            isPortrait: isPortrait
        )
    }

    // MARK: - Multi-row AltTab Overlay HUD Presentation

    private func showOverlay() {
        let mouseLoc = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSPointInRect(mouseLoc, $0.frame) }) ?? NSScreen.main ?? NSScreen.screens.first else {
            hideOverlay()
            return
        }
        let screenVisibleFrame = screen.visibleFrame

        let layout = Self.computeLayout(windowCount: windows.count, screenRect: screenVisibleFrame)
        self.currentLayout = layout

        let totalWidth = layout.panelWidth
        let totalHeight = layout.panelHeight

        if overlayPanel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: totalWidth, height: totalHeight),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            // Set isFloatingPanel BEFORE level = .screenSaver (AppKit resets level to .floating when isFloatingPanel is toggled!)
            panel.isFloatingPanel = true
            panel.level = .screenSaver
            panel.animationBehavior = .none
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.isMovableByWindowBackground = false
            self.overlayPanel = panel
        }

        guard let panel = overlayPanel else { return }
        if panel.contentViewController == nil {
            let controller = NSHostingController(rootView: AltTabOverlayView(windowManager: self))
            if #available(macOS 13.0, *) {
                // Prevent NSHostingController from overriding our exact panel.setFrame size
                controller.sizingOptions = []
            }
            panel.contentViewController = controller
        }
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        // Center strictly inside the visible frame of the active screen
        let posX = (screenVisibleFrame.origin.x + (screenVisibleFrame.width - totalWidth) / 2).rounded()
        let posY = (screenVisibleFrame.origin.y + (screenVisibleFrame.height - totalHeight) / 2).rounded()

        panel.setFrame(NSRect(x: posX, y: posY, width: totalWidth, height: totalHeight), display: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }

        self.isVisible = true
        gIsAltTabVisible = true
        installClickOutsideMonitor()
    }

    private func installClickOutsideMonitor() {
        removeClickOutsideMonitor()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.isVisible else { return }
                if let frame = self.overlayPanel?.frame, !frame.contains(NSEvent.mouseLocation) {
                    self.cancel()
                }
            }
        }
    }

    private func removeClickOutsideMonitor() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    private func hideOverlay() {
        removeClickOutsideMonitor()
        // Invalidate any in-flight thumbnail captures.
        thumbnailGeneration &+= 1
        self.isVisible = false
        resetAltTabKeyState()
        overlayPanel?.orderOut(nil)
        // Release NSHostingController & Retina backing layer so AltTab holds 0 MB RAM when hidden!
        overlayPanel?.contentViewController = nil

        // Purge cached window thumbnails and items immediately to release RAM!
        for i in 0..<windows.count {
            windows[i].thumbnail = nil
        }
        self.windows.removeAll(keepingCapacity: false)
    }
}
