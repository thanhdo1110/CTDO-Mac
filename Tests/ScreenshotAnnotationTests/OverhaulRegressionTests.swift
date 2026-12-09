import Testing
import Foundation
import CoreGraphics
@testable import HyperMac

struct OverhaulRegressionTests {
    @Test func smcDecodeNumberHandlesAppleSiliconAndIntelTypes() {
        // Apple Silicon little-endian float (`flt `)
        let temp: Float = 42.5
        let floatBytes = withUnsafeBytes(of: temp.bitPattern) { Array($0) }
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("flt "), bytes: floatBytes) == 42.5)

        // NaN float must be rejected
        let nanBytes = withUnsafeBytes(of: Float.nan.bitPattern) { Array($0) }
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("flt "), bytes: nanBytes) == nil)

        // Intel signed fixed-point 7.8 (`sp78`): 27.5°C = 0x1B80, -4.25°C = 0xFBC0
        let posTemp = AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("sp78"), bytes: [0x1B, 0x80])
        #expect(posTemp == 27.5)
        let negTemp = AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("sp78"), bytes: [0xFB, 0xC0])
        #expect(negTemp == -4.25)

        // Intel unsigned fixed-point 14.2 (`fpe2`): 2400 RPM = 9600 = 0x2580
        let rpm = AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("fpe2"), bytes: [0x25, 0x80])
        #expect(rpm == 2400.0)

        // Unsigned integers (`ui8 `, `ui16`, `ui32`)
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("ui8 "), bytes: [0x02]) == 2.0)
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("ui16"), bytes: [0x01, 0x2C]) == 300.0)
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("ui32"), bytes: [0x00, 0x00, 0x01, 0x00]) == 256.0)

        // Short buffers fail safely
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("flt "), bytes: [0x00, 0x01]) == nil)
        #expect(AppleSMCClient.decodeNumber(type: AppleSMCClient.fourCC("sp78"), bytes: [0x1B]) == nil)
    }

    @Test @MainActor func updateVersionComparisonHandlesPrereleasesAndPrefixes() {
        #expect(UpdateManager.isVersion("v2.0.0", greaterThan: "1.9.8"))
        #expect(UpdateManager.isVersion("1.9.9", greaterThan: "1.9.8"))
        #expect(UpdateManager.isVersion("1.10.0", greaterThan: "1.9.9"))
        #expect(!UpdateManager.isVersion("1.9.8", greaterThan: "1.9.8"))
        #expect(!UpdateManager.isVersion("1.9.7", greaterThan: "1.9.8"))
        // Stable beats prerelease of identical core version
        #expect(UpdateManager.isVersion("1.9.8", greaterThan: "1.9.8-beta.1"))
        #expect(!UpdateManager.isVersion("1.9.8-beta.1", greaterThan: "1.9.8"))
        #expect(UpdateManager.isVersion("1.9.8-rc.2", greaterThan: "1.9.8-rc.1"))
    }

    @Test func displayRefreshTitleNeverUsesLocaleComma() {
        let res = DisplayResolution(width: 1920, height: 1080, pixelWidth: 3840, pixelHeight: 2160)
        #expect(DisplayModeOption(id: 1, resolution: res, milliHertz: 60000).refreshTitle == "60 Hz")
        #expect(DisplayModeOption(id: 2, resolution: res, milliHertz: 59940).refreshTitle == "59.94 Hz")
        #expect(DisplayModeOption(id: 3, resolution: res, milliHertz: 120000).refreshTitle == "120 Hz")
        #expect(!DisplayModeOption(id: 4, resolution: res, milliHertz: 60000).refreshTitle.contains(","))
    }

    @Test @MainActor func shortcutFastIndexStaysConsistentAcrossMutations() {
        let suiteName = "com.opensource.hypermac.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = ShortcutManager(defaults: defaults, publishRuntime: false)
        #expect(manager.configuration.usesDefaultArrowChords)

        let defaultClip = manager.configuration.bindings[.clipboard]?.first
        #expect(defaultClip != nil)
        if let clip = defaultClip {
            #expect(manager.configuration.match(clip.keyCode, flags: clip.flags)?.action == .clipboard)
        }

        // Disable action -> O(1) lookup must return nil
        manager.disable(.clipboard)
        if let clip = defaultClip {
            #expect(manager.configuration.match(clip.keyCode, flags: clip.flags) == nil)
        }

        // Custom bind -> fast index resolves immediately
        let custom = ShortcutBinding(8, [.maskCommand, .maskAlternate]) // ⌥⌘C
        #expect(manager.set(custom, action: .clipboard, index: nil) == nil)
        #expect(manager.configuration.match(custom.keyCode, flags: custom.flags)?.action == .clipboard)

        // Remove binding -> lookup returns nil again
        manager.remove(.clipboard, index: 0)
        #expect(manager.configuration.match(custom.keyCode, flags: custom.flags) == nil)

        // Restore defaults -> original lookup works again
        _ = manager.restore(.clipboard)
        if let clip = defaultClip {
            #expect(manager.configuration.match(clip.keyCode, flags: clip.flags)?.action == .clipboard)
        }
    }

    @Test func runProcessReadsLargeOutputWithoutPipeDeadlock() {
        // Generate > 180 KB of stdout (well above 64 KB macOS pipe buffer)
        let res = runProcess("/usr/bin/python3", arguments: ["-c", "print('X' * 190000)"], timeout: 5.0)
        #expect(res.exitCode == 0)
        #expect(res.output.count == 190000)
    }

    @Test func runProcessEnforcesTimeout() {
        let res = runProcess("/bin/sleep", arguments: ["10"], timeout: 0.4)
        #expect(res.exitCode == -2)
    }

    @Test @MainActor func fileTransferSpeedFormatting() {
        #expect(FileTransferSpeedCard.speedText(0) == "0 MB/s")
        #expect(FileTransferSpeedCard.speedText(0.05) == "51 KB/s")
        #expect(FileTransferSpeedCard.speedText(2.5) == "2.5 MB/s")
        #expect(FileTransferSpeedCard.speedText(450.2) == "450 MB/s")
        #expect(FileTransferSpeedCard.speedText(2048.0) == "2.0 GB/s")
    }

    @Test @MainActor func nativePowerUIClientDoesNotCrashOnQuery() {
        let client = NativePowerUIClient.shared
        // Repeat calls verify ObjC ARC lifetime of clientInstance stays valid across accesses
        _ = client.isSupported
        _ = client.isCurrentlyEnabled()
        let limit = client.currentLimit()
        #expect(limit >= 50 && limit <= 100)
    }

    @Test @MainActor func clipboardHexParserValidatesStrictly() {
        let cm = ClipboardManager.shared
        #expect(cm.parseHexColor("#FF00AA") == "#FF00AA")
        #expect(cm.parseHexColor("#0F8") == "#0F8")
        #expect(cm.parseHexColor("#11223380") == "#11223380")
        #expect(cm.parseHexColor("#123xyz") == nil)
        #expect(cm.parseHexColor("FF00AA") == nil)
        #expect(cm.parseHexColor("#12345") == nil)
        #expect(ClipType.filterTabs.contains(.pinned))
        #expect(ClipType.filterTabs.count == 7)
    }

    @Test func clipboardHUDPositioningClampsAllEdgesAndModes() {
        let screen = NSRect(x: 0, y: 25, width: 1440, height: 875)
        let size = NSSize(width: 680, height: 470)
        let margin: CGFloat = 10

        // 1. At cursor (middle of screen): panel is positioned near cursor and stays inside visibleFrame
        let midMouse = NSPoint(x: 720, y: 500)
        let midFrame = ClipboardManager.computeHUDFrame(
            visibleFrame: screen,
            mouseLocation: midMouse,
            panelSize: size,
            mode: .atCursor,
            savedOrigin: nil,
            margin: margin
        )
        #expect(midFrame.width == size.width)
        #expect(midFrame.height == size.height)
        #expect(midFrame.minX >= screen.minX + margin)
        #expect(midFrame.maxX <= screen.maxX - margin)
        #expect(midFrame.minY >= screen.minY + margin)
        #expect(midFrame.maxY <= screen.maxY - margin)
        // Pointer should lie horizontally inside the left pane so user has near-zero mouse travel
        #expect(midMouse.x >= midFrame.minX && midMouse.x <= midFrame.minX + 260)

        // 2. All 4 extreme screen corners must never overflow visibleFrame
        let corners = [
            NSPoint(x: 0, y: 25),
            NSPoint(x: 1440, y: 25),
            NSPoint(x: 0, y: 900),
            NSPoint(x: 1440, y: 900),
        ]
        for corner in corners {
            let f = ClipboardManager.computeHUDFrame(
                visibleFrame: screen,
                mouseLocation: corner,
                panelSize: size,
                mode: .atCursor,
                savedOrigin: nil,
                margin: margin
            )
            #expect(f.minX >= screen.minX + margin)
            #expect(f.maxX <= screen.maxX - margin)
            #expect(f.minY >= screen.minY + margin)
            #expect(f.maxY <= screen.maxY - margin)
        }

        // 3. Negative-origin secondary monitor (left of main display)
        let leftMonitor = NSRect(x: -1920, y: 0, width: 1920, height: 1055)
        let leftMouse = NSPoint(x: -1910, y: 1045)
        let leftFrame = ClipboardManager.computeHUDFrame(
            visibleFrame: leftMonitor,
            mouseLocation: leftMouse,
            panelSize: NSSize(width: 410, height: 470),
            mode: .atCursor,
            savedOrigin: nil,
            margin: margin
        )
        #expect(leftFrame.minX >= leftMonitor.minX + margin)
        #expect(leftFrame.maxX <= leftMonitor.maxX - margin)
        #expect(leftFrame.minY >= leftMonitor.minY + margin)
        #expect(leftFrame.maxY <= leftMonitor.maxY - margin)

        // 4. Center mode centers horizontally inside visibleFrame
        let centerFrame = ClipboardManager.computeHUDFrame(
            visibleFrame: screen,
            mouseLocation: NSPoint(x: 50, y: 50),
            panelSize: size,
            mode: .center,
            savedOrigin: nil,
            margin: margin
        )
        #expect(abs(centerFrame.midX - screen.midX) <= 1.0)

        // 5. Remember-last mode preserves valid saved origin AND clamps stale off-screen origin
        let saved = NSPoint(x: 200, y: 180)
        let remembered = ClipboardManager.computeHUDFrame(
            visibleFrame: screen,
            mouseLocation: midMouse,
            panelSize: size,
            mode: .rememberLast,
            savedOrigin: saved,
            margin: margin
        )
        #expect(remembered.origin.x == 200)
        #expect(remembered.origin.y == 180)

        let unpluggedOrigin = NSPoint(x: 3500, y: -600)
        let clampedRemembered = ClipboardManager.computeHUDFrame(
            visibleFrame: screen,
            mouseLocation: midMouse,
            panelSize: size,
            mode: .rememberLast,
            savedOrigin: unpluggedOrigin,
            margin: margin
        )
        #expect(clampedRemembered.minX >= screen.minX + margin)
        #expect(clampedRemembered.maxX <= screen.maxX - margin)
        #expect(clampedRemembered.minY >= screen.minY + margin)
        #expect(clampedRemembered.maxY <= screen.maxY - margin)
    }

    @Test func altTabLayoutNeverOverflowsChromeOrScreen() {
        let screens = [
            NSRect(x: 0, y: 0, width: 1682, height: 1084), // MBP 16"
            NSRect(x: 0, y: 0, width: 1440, height: 830),  // MBA 13"
            NSRect(x: 0, y: 0, width: 1280, height: 740),  // Scaled laptop
            NSRect(x: 0, y: 0, width: 1080, height: 1860), // Portrait display
        ]
        for screen in screens {
            for count in [1, 2, 3, 4, 5, 6, 8, 10, 12, 16, 24, 26, 36] {
                let layout = WindowManager.computeLayout(windowCount: count, screenRect: screen)
                #expect(layout.panelWidth <= screen.width - 20)
                #expect(layout.panelHeight <= screen.height - 24)
                #expect(layout.columns >= 1)
                #expect(layout.visibleRows >= 1 && layout.visibleRows <= layout.totalRows)

                // Exact chrome + gridViewportHeight must fit inside panelHeight with ZERO vertical overflow!
                let chrome = (AltTabLayout.outerVerticalPadding * 2)
                    + AltTabLayout.headerHeight
                    + (AltTabLayout.sectionGap * 2)
                    + layout.footerHeight
                #expect(layout.gridViewportHeight + chrome <= layout.panelHeight + 0.5)

                let requiredGridH = CGFloat(layout.visibleRows) * layout.cardHeight
                    + CGFloat(max(0, layout.visibleRows - 1)) * layout.rowSpacing
                    + (AltTabLayout.gridVerticalInset * 2)
                #expect(requiredGridH <= layout.gridViewportHeight + 1.0)
            }
        }

        // On landscape 1682x1084: 3, 4, 5 windows all fit on 1 clean single row (NO wrapping at 3rd/4th/5th!)
        for count in 3...5 {
            let layout = WindowManager.computeLayout(windowCount: count, screenRect: NSRect(x: 0, y: 0, width: 1682, height: 1084))
            #expect(layout.totalRows == 1)
            #expect(!layout.needsScrolling)
        }

        // On landscape 1682x1084: 24 windows fit in 6x4 with ZERO scrolling!
        let layout24 = WindowManager.computeLayout(windowCount: 24, screenRect: NSRect(x: 0, y: 0, width: 1682, height: 1084))
        #expect(layout24.columns == 6)
        #expect(layout24.totalRows == 4)
        #expect(layout24.visibleRows == 4)
        #expect(!layout24.needsScrolling)
    }

    @Test func altTabRowLockedScrollNeverHidesTopRowPrematurely() {
        // When all rows fit, visibleRowStart is ALWAYS 0
        for row in 0..<4 {
            #expect(AltTabLayout.nextVisibleRowStart(selectedRow: row, currentStart: 0, visibleRows: 4, totalRows: 4) == 0)
        }

        // With 6 total rows and 4 visible rows:
        // Moving across rows 0, 1, 2, 3 must keep top row pinned at 0 (NEVER scroll Row 0 out of sight!)
        var start = 0
        for row in 0...3 {
            start = AltTabLayout.nextVisibleRowStart(selectedRow: row, currentStart: start, visibleRows: 4, totalRows: 6)
            #expect(start == 0)
        }
        // Moving to row 4 shifts minimally by 1 row (start = 1 -> rows 1..4 visible)
        start = AltTabLayout.nextVisibleRowStart(selectedRow: 4, currentStart: start, visibleRows: 4, totalRows: 6)
        #expect(start == 1)
        // Moving to row 5 shifts to start = 2 (rows 2..5 visible)
        start = AltTabLayout.nextVisibleRowStart(selectedRow: 5, currentStart: start, visibleRows: 4, totalRows: 6)
        #expect(start == 2)
        // Moving back up to row 3 keeps start = 2 (already visible)
        start = AltTabLayout.nextVisibleRowStart(selectedRow: 3, currentStart: start, visibleRows: 4, totalRows: 6)
        #expect(start == 2)
        // Wrapping back to row 0 immediately restores top row (start = 0)
        start = AltTabLayout.nextVisibleRowStart(selectedRow: 0, currentStart: start, visibleRows: 4, totalRows: 6)
        #expect(start == 0)
    }

    @Test func clipboardFileMetadataInspectsImageCodeFolderAndMissing() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ctdo-meta-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // 1. Source code / text file -> extracts UTF-8 snippet & size
        let swiftFile = tmp.appendingPathComponent("hello.swift")
        try "let brand = \"CTDO\"\nprint(brand)\n".write(to: swiftFile, atomically: true, encoding: .utf8)
        let codeMeta = ClipboardFileMetadata.inspect(path: swiftFile.path)
        #expect(codeMeta.exists)
        #expect(!codeMeta.isDirectory)
        #expect(codeMeta.sizeText != nil)
        #expect(codeMeta.textSnippet?.contains("CTDO") == true)

        // 2. Folder -> detects directory & item count
        let folderMeta = ClipboardFileMetadata.inspect(path: tmp.path)
        #expect(folderMeta.exists)
        #expect(folderMeta.isDirectory)
        #expect(folderMeta.extraDetail?.contains("1") == true)

        // 3. Missing file -> fails gracefully with exists == false
        let missingMeta = ClipboardFileMetadata.inspect(path: tmp.appendingPathComponent("nope.png").path)
        #expect(!missingMeta.exists)
        #expect(missingMeta.textSnippet == nil)
    }

    @Test @MainActor func trilingualLocalizationCoversVietnameseEnglishAndChinese() {
        let lm = LanguageManager.shared
        let original = lm.currentLanguage
        defer { lm.currentLanguage = original }

        lm.currentLanguage = .vi
        #expect(lm.currentLanguage.shortLabel == "VI")
        #expect(tr("Màn hình", "Displays") == "Màn hình")
        #expect(lm.nextLanguage == .en)

        lm.currentLanguage = .en
        #expect(lm.currentLanguage.shortLabel == "EN")
        #expect(tr("Màn hình", "Displays") == "Displays")
        #expect(lm.nextLanguage == .zh)

        lm.currentLanguage = .zh
        #expect(lm.currentLanguage.shortLabel == "中文")
        #expect(tr("Màn hình", "Displays") != "Displays")
        #expect(tr("12 mục", "12 items") == "12 项")
        #expect(tr("Hàng 1–4/5", "Rows 1–4/5") == "第 1–4/5 行")
        #expect(tr("Ngưỡng khóa: 80%", "Charge limit: 80%") == "充电上限：80%")
        #expect(lm.nextLanguage == .vi)
    }
}
