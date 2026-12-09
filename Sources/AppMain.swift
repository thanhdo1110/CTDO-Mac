// SPDX-License-Identifier: GPL-3.0-only
// HyperMac — Copyright (C) 2026 Nguyễn Khắc Đại
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, version 3 of the License.
// See the LICENSE file in the repository root for the full text.

import SwiftUI
import AppKit

@MainActor
private var pendingDisplayReconfigWork: DispatchWorkItem?

private func displayReconfigCallback(
    display: CGDirectDisplayID,
    flags: CGDisplayChangeSummaryFlags,
    userInfo: UnsafeMutableRawPointer?
) {
    // Bỏ qua pha begin — macOS sẽ bắn callback hoàn tất ngay sau đó
    if flags.contains(.beginConfigurationFlag) { return }
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            pendingDisplayReconfigWork?.cancel()
            let work = DispatchWorkItem {
                MainActor.assumeIsolated {
                    DisplayManager.shared.refreshDisplays()
                }
            }
            pendingDisplayReconfigWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }
}

// MARK: - App Delegate

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    var mainMenuBarButton: NSStatusBarButton? { statusItem?.button }
    private var popover: NSPopover!
    private var previewWindow: NSWindow?
    private var lastMenuBarTitle: String = ""
    private var lastMenuBarHasText: Bool = false

    static let popoverWidth: CGFloat = 400
    static let popoverHeight: CGFloat = 590

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar only app (no Dock icon)
        NSApp.setActivationPolicy(.accessory)

        // UI preview window (chỉ dùng khi kiểm thử giao diện, không ảnh hưởng người dùng)
        if ProcessInfo.processInfo.environment["HYPERMAC_PREVIEW"] == "1" {
            showPreviewWindow()
            return
        }

        // Khởi tạo Popover ở trạng thái rỗng — chỉ dựng SwiftUI NSHostingController khi mở
        // và giải phóng khi đóng để tiết kiệm ~25-35 MB RAM ở chế độ nền.
        let pop = NSPopover()
        pop.contentSize = NSSize(width: Self.popoverWidth, height: Self.popoverHeight)
        pop.behavior = .transient
        pop.delegate = self
        self.popover = pop

        // Initialize Status Item with crisp CTDO monochrome template logo
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let icon = BrandAssets.menuBarIcon
            icon.accessibilityDescription = BrandAssets.appName
            button.image = icon
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.action = #selector(togglePopover)
            button.target = self
        }

        // Menu Bar Live Telemetry (chỉ gắn callback; manager tự dừng poll khi tắt hiển thị + popover đóng)
        ThermalManager.shared.onMenuBarUpdate = { [weak self] _ in
            self?.refreshMenuBarStatusItem()
        }
        SystemMonitorManager.shared.onStatsUpdate = { [weak self] in
            self?.refreshMenuBarStatusItem()
        }
        refreshMenuBarStatusItem()

        // Tự khôi phục quyền Accessibility nếu vừa update làm mất quyền
        AccessibilityRecovery.handleLaunch()

        // Start Global Key Interceptor (F1/F2, AltTab, Snapping, Clipboard)
        KeyInterceptor.shared.start()

        // Chỉ khởi tạo các manager thực sự cần chạy nền (các manager UI-only khởi tạo lười khi mở popover)
        _ = ClipboardManager.shared
        _ = FinderCutPasteManager.shared
        _ = WindowSnapManager.shared
        _ = BatteryManager.shared
        _ = FanManager.shared
        _ = MenuBarHiderManager.shared
        _ = UpdateManager.shared

        // Tự động mở bảng kích hoạt nếu bản thương mại chưa kích hoạt
        if !ActivationManager.shared.isActivated {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self = self else { return }
                if !self.popover.isShown {
                    self.openPopover()
                }
            }
        }

        // Register for display reconfiguration
        CGDisplayRegisterReconfigurationCallback(displayReconfigCallback, nil)

        // Hook kiểm thử: giả lập popover mở/đóng mà không cần bấm menu bar.
        let env = ProcessInfo.processInfo.environment
        if env["HYPERMAC_DISKSPEED_AUTOSTART"] == "1" {
            DiskSpeedManager.shared.setPopoverVisible(true)
            if let seconds = Double(env["HYPERMAC_DISKSPEED_AUTOCLOSE"] ?? ""), seconds > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                    DiskSpeedManager.shared.setPopoverVisible(false)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pendingDisplayReconfigWork?.cancel()
        CGDisplayRemoveReconfigurationCallback(displayReconfigCallback, nil)
        KeyInterceptor.shared.stop()
        ProcessEnergyManager.shared.resumeAllFrozenSync()
        CaffeinateManager.shared.disable()
        MenuBarHiderManager.shared.removeStatusItem()
        VirtualDisplayManager.shared.destroyVirtualDisplay()
        FanManager.shared.restoreSystemSync()
        // Phục hồi đồng bộ công tắc sạc SMC khi thoát app (nhả CHTE/CH0B nhưng giữ trần CHLT nếu đang bật bảo vệ)
        BatteryManager.shared.restoreOnTerminateSync()
        // Chỉ trả bảng gamma màn ngoài về ColorSync nếu HyperMac thực sự đã điều chỉnh gamma trước đó
        DisplayManager.shared.restoreHardwareGammaIfNeeded()
    }

    /// Cửa sổ xem trước UI khi đặt `HYPERMAC_PREVIEW=1` (dùng để chụp/kiểm tra layout).
    /// `HYPERMAC_PREVIEW_TAB=0|1|2|3` chọn tab, mặc định 1 (Pin & Phần cứng).
    /// `HYPERMAC_PREVIEW_APPEARANCE=light|dark` ép chế độ Sáng/Tối.
    /// `HYPERMAC_PREVIEW_OUT=/path.png` render thẳng ra PNG (không cần quyền chụp màn hình).
    private func showPreviewWindow() {
        let env = ProcessInfo.processInfo.environment
        let tab = Int(env["HYPERMAC_PREVIEW_TAB"] ?? "") ?? 1
        DisplayManager.shared.selectedMainTab = tab

        let savedLang = LanguageManager.shared.currentLanguage
        if let langStr = env["HYPERMAC_PREVIEW_LANG"]?.lowercased() {
            switch langStr {
            case "en": LanguageManager.shared.currentLanguage = .en
            case "zh", "zh-cn", "zh-hans": LanguageManager.shared.currentLanguage = .zh
            default: LanguageManager.shared.currentLanguage = .vi
            }
        }
        let restoreLang = {
            if LanguageManager.shared.currentLanguage != savedLang {
                LanguageManager.shared.currentLanguage = savedLang
            }
        }

        let forcedAppearance: NSAppearance? = {
            switch env["HYPERMAC_PREVIEW_APPEARANCE"]?.lowercased() {
            case "light": return NSAppearance(named: .aqua)
            case "dark": return NSAppearance(named: .darkAqua)
            default: return nil
            }
        }()
        if let appearance = forcedAppearance {
            NSApp.appearance = appearance
        }

        if let subTabStr = env["HYPERMAC_PREVIEW_SUBTAB"], let subTab = Int(subTabStr) {
            SystemCleanerManager.shared.selectedSection = subTab
            if subTab == 0 {
                SystemCleanerManager.shared.scanJunk()
            } else if subTab == 1 {
                SystemCleanerManager.shared.scanInstalledApps()
                if env["HYPERMAC_PREVIEW_INSPECT_APP"] == "1" {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
                    if let app = SystemCleanerManager.shared.installedApps.first(where: { $0.bundleID == "com.google.Chrome" }) ?? SystemCleanerManager.shared.installedApps.first {
                        SystemCleanerManager.shared.inspectAppLeftovers(for: app)
                    }
                }
            } else if subTab == 2 {
                SystemCleanerManager.shared.scanLargeFiles()
            }
        } else if tab == 3 {
            SystemCleanerManager.shared.scanJunk()
        }

        if env["HYPERMAC_PREVIEW_EXPAND_PERMS"] == "1" {
            PermissionsManager.shared.isExpanded = true
        }

        if env["HYPERMAC_PREVIEW_DONATE"] == "1" {
            UpdateManager.shared.showDonateModal = true
        }

        if env["HYPERMAC_PREVIEW_ACTIVATION"] == "1" {
            ActivationManager.shared.isActivated = false
        }

        if env["HYPERMAC_PREVIEW_THERMAL"] == "1" {
            _ = FanManager.shared
            _ = SystemMonitorManager.shared
            ThermalManager.shared.setPopoverVisible(true)
            FanManager.shared.setPopoverVisible(true)
            SystemMonitorManager.shared.setPopoverVisible(true)
            ThermalManager.shared.selectedSection = 1
        }

        let waitSec = Double(env["HYPERMAC_PREVIEW_WAIT"] ?? "") ?? 0.35

        if env["HYPERMAC_PREVIEW_CLIPBOARD"] == "1" {
            let cm = ClipboardManager.shared
            let isDemo = env["HYPERMAC_PREVIEW_DEMO"] == "1"
            if isDemo {
                cm.stopMonitoring()
                cm.items = Self.makePrivacySafeDemoClipItems()
                cm.selectedFilter = .all
                cm.selectedIndex = Int(env["HYPERMAC_PREVIEW_CLIPBOARD_SELECTED"] ?? "") ?? 0
            } else {
                RunLoop.main.run(until: Date().addingTimeInterval(max(waitSec, 0.45)))
                cm.checkPasteboardNow()
            }
            let savedPreview = cm.showPreviewPane
            let savedSettings = cm.isShowingHUDSettings
            if env["HYPERMAC_PREVIEW_CLIPBOARD_COMPACT"] == "1" {
                cm.showPreviewPane = false
            }
            if env["HYPERMAC_PREVIEW_CLIPBOARD_SETTINGS"] == "1" {
                cm.isShowingHUDSettings = true
            }
            let w = cm.activeHUDWidth
            let h = ClipboardManager.hudHeight
            let clipView = ClipboardOverlayView(manager: cm)
                .frame(width: w, height: h)
            if let out = env["HYPERMAC_PREVIEW_OUT"], !out.isEmpty {
                let window = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                window.appearance = forcedAppearance
                window.backgroundColor = .clear
                window.isOpaque = false
                let hosting = NSHostingView(rootView: clipView)
                hosting.appearance = forcedAppearance
                hosting.frame = NSRect(x: 0, y: 0, width: w, height: h)
                window.contentView = hosting
                window.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.75))
                window.layoutIfNeeded()
                if let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
                    if let png = bitmap.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: out))
                    }
                }
                cm.showPreviewPane = savedPreview
                cm.isShowingHUDSettings = savedSettings
                restoreLang()
                NSApp.terminate(nil)
                return
            }
        }

        if env["HYPERMAC_PREVIEW_ALTTAB"] == "1" {
            let wm = WindowManager.shared
            if env["HYPERMAC_PREVIEW_DEMO"] == "1" {
                wm.windows = Self.makePrivacySafeDemoAltTabWindows()
            } else {
                wm.refreshWindows()
            }
            if let limitStr = env["HYPERMAC_PREVIEW_ALTTAB_COUNT"], let limit = Int(limitStr), limit > 0 {
                if wm.windows.count > limit {
                    wm.windows = Array(wm.windows.prefix(limit))
                } else if wm.windows.count < limit, let template = wm.windows.first {
                    while wm.windows.count < limit {
                        let idx = wm.windows.count + 1
                        wm.windows.append(WindowItem(
                            id: "preview_\(idx)",
                            pid: template.pid,
                            appName: template.appName,
                            title: "Window #\(idx) — Sample Document",
                            icon: template.icon,
                            axElement: template.axElement,
                            isMinimized: idx % 7 == 0,
                            isHidden: idx % 9 == 0,
                            windowID: nil,
                            thumbnail: nil
                        ))
                    }
                }
            }
            if let selStr = env["HYPERMAC_PREVIEW_ALTTAB_SELECTED"], let sel = Int(selStr), !wm.windows.isEmpty {
                wm.selectedIndex = min(max(0, sel), wm.windows.count - 1)
            } else {
                wm.selectedIndex = min(1, max(0, wm.windows.count - 1))
            }
            let screenRect = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1682, height: 1084)
            let layout = WindowManager.computeLayout(windowCount: wm.windows.count, screenRect: screenRect)
            wm.currentLayout = layout
            let w = layout.panelWidth
            let h = layout.panelHeight
            let altView = AltTabOverlayView(windowManager: wm)
            if let out = env["HYPERMAC_PREVIEW_OUT"], !out.isEmpty {
                let window = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                window.appearance = forcedAppearance
                window.backgroundColor = .clear
                window.isOpaque = false
                let hosting = NSHostingView(rootView: altView)
                hosting.appearance = forcedAppearance
                hosting.frame = NSRect(x: 0, y: 0, width: w, height: h)
                window.contentView = hosting
                window.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.75))
                window.layoutIfNeeded()
                if let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
                    if let png = bitmap.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: out))
                    }
                }
                restoreLang()
                NSApp.terminate(nil)
                return
            }
        }

        let width = Self.popoverWidth
        let height = Self.popoverHeight

        let view = MainView(displayManager: DisplayManager.shared)
            .frame(width: width, height: height)
            .background(Color(nsColor: .windowBackgroundColor))

        if let out = env["HYPERMAC_PREVIEW_OUT"], !out.isEmpty {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.appearance = forcedAppearance
            window.backgroundColor = .windowBackgroundColor
            let hosting = NSHostingView(rootView: view)
            hosting.appearance = forcedAppearance
            hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
            window.contentView = hosting
            window.layoutIfNeeded()

            RunLoop.main.run(until: Date().addingTimeInterval(waitSec))

            if let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
                if let png = bitmap.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: out))
                }
            }
            restoreLang()
            NSApp.terminate(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.appearance = forcedAppearance
        window.backgroundColor = .windowBackgroundColor
        window.title = "CTDO UI Preview"
        window.contentView = NSHostingView(rootView: view)
        window.center()
        window.makeKeyAndOrderFront(nil)
        previewWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    private func refreshMenuBarStatusItem() {
        guard let button = statusItem?.button else { return }
        var parts: [String] = []
        if let tempText = ThermalManager.shared.menuBarDisplayText {
            parts.append(tempText)
        }
        if let statsText = SystemMonitorManager.shared.formattedMenuBarSummary() {
            parts.append(statsText)
        }
        let hasText = !parts.isEmpty
        let title = hasText ? (" " + parts.joined(separator: " · ")) : ""
        guard title != lastMenuBarTitle || hasText != lastMenuBarHasText else { return }
        lastMenuBarTitle = title
        lastMenuBarHasText = hasText
        button.title = title
        button.imagePosition = hasText ? .imageLeading : .imageOnly
    }

    private func openPopover() {
        guard let button = statusItem?.button else { return }
        // Dựng NSHostingController theo nhu cầu mỗi khi mở popover
        if popover.contentViewController == nil {
            let hosting = NSHostingController(
                rootView: MainView(displayManager: DisplayManager.shared)
                    .background(Color(nsColor: .windowBackgroundColor))
            )
            popover.contentViewController = hosting
        }
        DisplayManager.shared.refreshDisplays()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    @objc func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            openPopover()
        }
    }

    // Điều phối toàn bộ manager nhạy năng lượng theo vòng đời mở/đóng popover.
    func popoverDidShow(_ notification: Notification) {
        DiskSpeedManager.shared.setPopoverVisible(true)
        BatteryManager.shared.setPopoverVisible(true)
        PermissionsManager.shared.setPopoverVisible(true)
        ThermalManager.shared.setPopoverVisible(true)
        FanManager.shared.setPopoverVisible(true)
        SystemMonitorManager.shared.setPopoverVisible(true)
        CaffeinateManager.shared.setPopoverVisible(true)
        DisplayManager.shared.checkAccessibility()
    }

    func popoverDidClose(_ notification: Notification) {
        DiskSpeedManager.shared.setPopoverVisible(false)
        BatteryManager.shared.setPopoverVisible(false)
        PermissionsManager.shared.setPopoverVisible(false)
        ThermalManager.shared.setPopoverVisible(false)
        FanManager.shared.setPopoverVisible(false)
        SystemMonitorManager.shared.setPopoverVisible(false)
        CaffeinateManager.shared.setPopoverVisible(false)
        SystemCleanerManager.shared.releaseTransientMemory()
        // Giải phóng cây SwiftUI & backing store CoreAnimation khi đóng popover
        popover.contentViewController = nil
    }

    // MARK: - 100% Privacy-Safe Demo Showcase Data (HYPERMAC_PREVIEW_DEMO=1 Only)

    private static func makePrivacySafeDemoClipItems() -> [ClipItem] {
        let now = Date()
        let demoDir = URL(fileURLWithPath: "/Users/Shared/CTDO-Demo", isDirectory: true)
        try? FileManager.default.createDirectory(at: demoDir, withIntermediateDirectories: true)

        let demoIconURL = demoDir.appendingPathComponent("CTDO-Brand-Icon.png")
        if !FileManager.default.fileExists(atPath: demoIconURL.path) {
            if let logoSrc = Bundle.main.path(forResource: "ctdo_logo", ofType: "png")
                ?? ["/Applications/CTDO.app/Contents/Resources/ctdo_logo.png",
                    FileManager.default.currentDirectoryPath + "/Resources/ctdo_logo.png"].first(where: { FileManager.default.fileExists(atPath: $0) }) {
                try? FileManager.default.copyItem(atPath: logoSrc, toPath: demoIconURL.path)
            }
        }

        let demoCodeURL = demoDir.appendingPathComponent("QuickLookEngine.swift")
        let sampleCode = """
        import QuickLookThumbnailing

        let req = QLThumbnailGenerator.Request(
            fileAt: fileURL,
            size: CGSize(width: 560, height: 420),
            scale: 2.0,
            representationTypes: .all
        )
        """
        try? sampleCode.write(to: demoCodeURL, atomically: true, encoding: .utf8)

        return [
            ClipItem(
                type: .file,
                title: "CTDO-Brand-Icon.png",
                detail: demoIconURL.path,
                plainText: demoIconURL.path,
                fileURLs: [demoIconURL.path],
                sourceAppName: "Finder",
                sourceBundleID: "com.apple.finder",
                timestamp: now.addingTimeInterval(-12),
                isPinned: false
            ),
            ClipItem(
                type: .color,
                title: "#00B4D8",
                detail: "CTDO Brand Cyan",
                plainText: "#00B4D8",
                colorHex: "#00B4D8",
                sourceAppName: "Preview",
                sourceBundleID: "com.apple.Preview",
                timestamp: now.addingTimeInterval(-140),
                isPinned: false
            ),
            ClipItem(
                type: .url,
                title: "https://github.com/thanhdo1110/CTDO-Mac",
                detail: "github.com",
                plainText: "https://github.com/thanhdo1110/CTDO-Mac",
                sourceAppName: "Safari",
                sourceBundleID: "com.apple.Safari",
                timestamp: now.addingTimeInterval(-420),
                isPinned: false
            ),
            ClipItem(
                type: .file,
                title: "QuickLookEngine.swift",
                detail: demoCodeURL.path,
                plainText: demoCodeURL.path,
                fileURLs: [demoCodeURL.path],
                sourceAppName: "Finder",
                sourceBundleID: "com.apple.finder",
                timestamp: now.addingTimeInterval(-980),
                isPinned: false
            ),
            ClipItem(
                type: .text,
                title: "swift build -c release && ./build.sh",
                detail: "36 chars",
                plainText: "swift build -c release && ./build.sh",
                sourceAppName: "Terminal",
                sourceBundleID: "com.apple.Terminal",
                timestamp: now.addingTimeInterval(-1800),
                isPinned: true
            ),
            ClipItem(
                type: .text,
                title: "CTDO — Apple Silicon Native • < 1% CPU • ~17 MB RAM",
                detail: "51 chars",
                plainText: "CTDO — Apple Silicon Native • < 1% CPU • ~17 MB RAM\nZero Electron bloat. Built in pure Swift & AppKit by CTDOTEAM.",
                sourceAppName: "Notes",
                sourceBundleID: "com.apple.Notes",
                timestamp: now.addingTimeInterval(-3600),
                isPinned: false
            ),
        ]
    }

    private static func makePrivacySafeDemoAltTabWindows() -> [WindowItem] {
        let dummyAX = AXUIElementCreateSystemWide()
        let specs: [(bundle: String, app: String, title: String, accent: NSColor, lines: [String])] = [
            ("com.apple.finder", "Finder", "CTDO-Mac — Workspace", NSColor(red: 0.24, green: 0.78, blue: 0.59, alpha: 1), ["Sources/", "Resources/", "README.md", "Package.swift"]),
            ("com.apple.Safari", "Safari", "CTDO — macOS Control Suite", NSColor(red: 0.00, green: 0.71, blue: 0.85, alpha: 1), ["github.com/thanhdo1110/CTDO-Mac", "Display · SMC · AltTab · Clipboard", "Native Swift & AppKit"]),
            ("com.apple.Terminal", "Terminal", "zsh — swift test (56 passed)", NSColor(red: 0.22, green: 0.82, blue: 0.54, alpha: 1), ["$ swift test", "✔ 56 tests in 6 suites passed", "✔ CPU 0.0% · RAM 17 MB"]),
            ("com.apple.Notes", "Notes", "CTDO Architecture Notes", NSColor(red: 0.96, green: 0.75, blue: 0.24, alpha: 1), ["• Zero-scroll adaptive grid", "• Native Quick Look preview", "• EN / VI / 简体中文"]),
            ("com.apple.Preview", "Preview", "CTDO-Brand-Identity.png", NSColor(red: 0.35, green: 0.68, blue: 0.96, alpha: 1), ["1024 × 1024 px · Liquid Glass", "Emerald #3EC897 → Cyan #00B4D8"]),
            ("com.apple.systempreferences", "System Settings", "Displays — 120 Hz ProMotion", NSColor(red: 0.55, green: 0.58, blue: 0.65, alpha: 1), ["Built-in Retina XDR", "CTDO Virtual Display (HiDPI)"]),
        ]

        return specs.enumerated().map { idx, spec in
            let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: spec.bundle)
            let icon = appURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
                ?? (NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil) ?? NSImage(size: NSSize(width: 48, height: 48)))
            let thumb = renderMockWindowThumbnail(title: spec.title, accent: spec.accent, lines: spec.lines)
            return WindowItem(
                id: "demo_win_\(idx)",
                pid: pid_t(1000 + idx),
                appName: spec.app,
                title: spec.title,
                icon: icon,
                axElement: dummyAX,
                isMinimized: false,
                isHidden: false,
                windowID: nil,
                thumbnail: thumb
            )
        }
    }

    private static func renderMockWindowThumbnail(title: String, accent: NSColor, lines: [String]) -> NSImage {
        let size = NSSize(width: 420, height: 260)
        let img = NSImage(size: size)
        img.lockFocus()
        let bounds = NSRect(origin: .zero, size: size)
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12)
        NSColor(calibratedRed: 0.11, green: 0.125, blue: 0.145, alpha: 1.0).setFill()
        bg.fill()

        // Titlebar strip
        let topBar = NSRect(x: 0, y: size.height - 32, width: size.width, height: 32)
        NSColor(calibratedWhite: 1.0, alpha: 0.05).setFill()
        topBar.fill()

        // macOS traffic lights
        let dots: [(CGFloat, NSColor)] = [
            (16, NSColor(calibratedRed: 1.0, green: 0.37, blue: 0.34, alpha: 1)),
            (32, NSColor(calibratedRed: 1.0, green: 0.74, blue: 0.18, alpha: 1)),
            (48, NSColor(calibratedRed: 0.15, green: 0.79, blue: 0.25, alpha: 1)),
        ]
        for (dx, color) in dots {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: dx, y: size.height - 21, width: 10, height: 10)).fill()
        }

        // Accent bar & stylized UI lines
        accent.withAlphaComponent(0.22).setFill()
        NSBezierPath(roundedRect: NSRect(x: 18, y: size.height - 86, width: size.width - 36, height: 36), xRadius: 8, yRadius: 8).fill()
        accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: 28, y: size.height - 74, width: 92, height: 12), xRadius: 6, yRadius: 6).fill()

        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.88, alpha: 0.92),
        ]
        for (i, line) in lines.prefix(4).enumerated() {
            let y = size.height - 122 - CGFloat(i) * 28
            (line as NSString).draw(at: NSPoint(x: 22, y: y), withAttributes: textAttrs)
        }
        img.unlockFocus()
        return img
    }
}

// MARK: - App Main

@main
@MainActor
enum HyperMacMain {
    static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}
