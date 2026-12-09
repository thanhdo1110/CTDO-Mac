import Foundation
import CoreGraphics
import AppKit

// Apple standard definitions from ev_keymap.h:
private let NX_SYSDEFINED: UInt32 = 14
private let NX_KEYTYPE_BRIGHTNESS_UP: Int32 = 2
private let NX_KEYTYPE_BRIGHTNESS_DOWN: Int32 = 3

/// Magic tag placed on `.eventSourceUserData` for all HyperMac-synthesized CGEvents
/// so `eventTapCallback` passes them straight through without race-prone global boolean windows.
public let kHyperMacSyntheticEventUserData: Int64 = 0x4859504D // "HYPM"

// MARK: - Mouse Chord State Tracking (Session-safe)
private var isLeftMouseDown = false
private var isRightMouseDown = false
private var chordTriggered = false
private var leftDownTime: TimeInterval = 0
private var rightDownTime: TimeInterval = 0
private var leftDownLocation: CGPoint = .zero
private var rightDownLocation: CGPoint = .zero
private var chordTriggerTime: TimeInterval = 0

/// Posts a synthetic mouseUp event tagged with `kHyperMacSyntheticEventUserData`
/// so the tap lets it reach the active app cleanly instead of swallowing its own mouseUp.
private func postSyntheticMouseUp(button: CGMouseButton, location: CGPoint) {
    let mouseType: CGEventType = (button == .left) ? .leftMouseUp : .rightMouseUp
    let src = CGEventSource(stateID: .combinedSessionState)
    guard let upEvent = CGEvent(mouseEventSource: src, mouseType: mouseType, mouseCursorPosition: location, mouseButton: button) else {
        return
    }
    upEvent.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
    upEvent.post(tap: .cgSessionEventTap)
}

// Fast lock-free flags for eventTapCallback (all mutated & read on Main RunLoop)
public var gIsMouseChordEnabled: Bool = true
public var gIsAltTabEnabled: Bool = true
public var gIsAltTabVisible: Bool = false
public var gIsClipboardEnabled: Bool = true
public var gIsClipboardHUDVisible: Bool = false
public var gIsClipboardSearchEmpty: Bool = true
public var gIsClipboardQuickLookOpen: Bool = false
public var gCanQuickLookSelectedItem: Bool = false
public var gIsCursorBasedBrightnessEnabled: Bool = true
public var gIsScreenshotEnabled: Bool = true
public var gIsScreenshotActive: Bool = false
public var gIsScreenshotEditingText: Bool = false
public var gIsSpacePressed: Bool = false
private var gActiveModifierMask: CGEventFlags? = nil
private var gCurrentTap: CFMachPort? = nil
private var gLastSnapArrowKey: Int64 = 0
private var gLastSnapArrowTime: TimeInterval = 0

/// Resets transient AltTab modifier/visibility state from WindowManager hide/cancel paths.
public func resetAltTabKeyState() {
    gActiveModifierMask = nil
    gIsAltTabVisible = false
}

/// Returns true while the CGEventTap still tracks an active AltTab hold modifier.
/// Uses the EventTap's own `flagsChanged` state (never calls CGEventSource.flagsState which fails without Input Monitoring).
public func isAltTabModifierStillActive() -> Bool {
    return gActiveModifierMask != nil
}

/// Resets transient Spacebar state when Screenshot mode starts/ends.
public func resetScreenshotSpaceState() {
    gIsSpacePressed = false
}

/// Maps macOS virtual keycodes for 1...9 to their 0-based clipboard row index.
private func clipboardQuickPasteIndex(for keyCode: Int64) -> Int? {
    switch keyCode {
    case 18: return 0 // 1
    case 19: return 1 // 2
    case 20: return 2 // 3
    case 21: return 3 // 4
    case 23: return 4 // 5
    case 22: return 5 // 6
    case 26: return 6 // 7
    case 28: return 7 // 8
    case 25: return 8 // 9
    default: return nil
    }
}

private func triggerMissionControl() {
    DispatchQueue.main.async {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if error != nil {
                // Fallback: Post Control + Up Arrow tagged as synthetic
                let src = CGEventSource(stateID: .combinedSessionState)
                if let down = CGEvent(keyboardEventSource: src, virtualKey: 126, keyDown: true) {
                    down.flags = .maskControl
                    down.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
                    down.post(tap: .cgSessionEventTap)
                }
                if let up = CGEvent(keyboardEventSource: src, virtualKey: 126, keyDown: false) {
                    up.flags = .maskControl
                    up.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
                    up.post(tap: .cgSessionEventTap)
                }
            }
        }
    }
}

// MARK: - Event Tap Callback (Session level, zero main-sync)
//
// The tap only borrows `event` from WindowServer — always hand it back with
// passUnretained. passRetained adds an extra retain that is never balanced, so
// every key/mouse event (plus its HIDEvent) leaks and memory grows forever.

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    // 0. Synthetic event bypass: allow HyperMac-synthesized events to pass straight through with zero race windows.
    if event.getIntegerValueField(.eventSourceUserData) == kHyperMacSyntheticEventUserData || gIsSynthesizingEvent {
        return Unmanaged.passUnretained(event)
    }

    // 1. Safety handler for system tap disable
    if type == .tapDisabledByUserInput {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                appLog("⚠️ EventTap was disabled by user/system in Accessibility settings. Stopping.")
                KeyInterceptor.shared.stop()
            }
        }
        return Unmanaged.passUnretained(event)
    }

    if type == .tapDisabledByTimeout {
        // Clear any transient chord/HUD state missed during timeout before re-enabling tap.
        isLeftMouseDown = false
        isRightMouseDown = false
        chordTriggered = false
        gActiveModifierMask = nil
        gIsSpacePressed = false
        if gIsAltTabVisible {
            gIsAltTabVisible = false
            DispatchQueue.main.async { WindowManager.shared.cancel() }
        }
        if let tap = gCurrentTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    // Recording owns keyboard events before any global shortcuts or HUD navigation.
    if gIsRecordingShortcut {
        if type == .keyDown {
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags
            let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            DispatchQueue.main.async { ShortcutRecorder.shared.receive(code, flags: flags, repeated: repeated) }
            return nil
        }
        // Let keyUp and flagsChanged pass through so previously focused apps never get stuck keys/modifiers.
        return Unmanaged.passUnretained(event)
    }

    // Let the native text editor receive typing, Space, IME, clipboard and undo keys.
    if gIsScreenshotActive && gIsScreenshotEditingText &&
        (type == .keyDown || type == .keyUp || type == .flagsChanged) {
        return Unmanaged.passUnretained(event)
    }

    if type == .flagsChanged {
        let flags = event.flags
        if !flags.contains(.maskControl) || !flags.contains(.maskAlternate) {
            gLastSnapArrowKey = 0
            gLastSnapArrowTime = 0
        }
    }

    // 2. Mouse Chording: Simultaneous Left + Right Click -> F3 (Mission Control)
    if gIsMouseChordEnabled {
        switch type {
        case .leftMouseDragged, .rightMouseDragged:
            // Fast path: 99.9% of mouse drags happen when no chord is active — exit immediately with zero overhead!
            if !chordTriggered {
                return Unmanaged.passUnretained(event)
            }
            let now = CFAbsoluteTimeGetCurrent()
            if now - chordTriggerTime <= 1.5 {
                return nil
            } else {
                chordTriggered = false
            }
            return Unmanaged.passUnretained(event)

        case .leftMouseDown:
            let now = CFAbsoluteTimeGetCurrent()
            let chordWindow: TimeInterval = 0.20
            let maxChordDrift: CGFloat = 24.0
            let loc = event.location
            let rightPhysicallyDown = isRightMouseDown &&
                                      (now - rightDownTime <= chordWindow) &&
                                      CGEventSource.buttonState(.combinedSessionState, button: .right) &&
                                      (hypot(loc.x - rightDownLocation.x, loc.y - rightDownLocation.y) <= maxChordDrift)
            isLeftMouseDown = true
            leftDownTime = now
            leftDownLocation = loc

            if rightPhysicallyDown {
                chordTriggered = true
                chordTriggerTime = now
                postSyntheticMouseUp(button: .right, location: rightDownLocation)
                triggerMissionControl()
                return nil
            } else {
                chordTriggered = false
                isRightMouseDown = false
            }

        case .rightMouseDown:
            let now = CFAbsoluteTimeGetCurrent()
            let chordWindow: TimeInterval = 0.20
            let maxChordDrift: CGFloat = 24.0
            let loc = event.location
            let leftPhysicallyDown = isLeftMouseDown &&
                                     (now - leftDownTime <= chordWindow) &&
                                     CGEventSource.buttonState(.combinedSessionState, button: .left) &&
                                     (hypot(loc.x - leftDownLocation.x, loc.y - leftDownLocation.y) <= maxChordDrift)
            isRightMouseDown = true
            rightDownTime = now
            rightDownLocation = loc

            if leftPhysicallyDown {
                chordTriggered = true
                chordTriggerTime = now
                postSyntheticMouseUp(button: .left, location: leftDownLocation)
                triggerMissionControl()
                return nil
            } else {
                chordTriggered = false
                isLeftMouseDown = false
            }

        case .leftMouseUp:
            isLeftMouseDown = false
            if chordTriggered {
                let now = CFAbsoluteTimeGetCurrent()
                let rightStillHeld = isRightMouseDown &&
                                     (now - chordTriggerTime <= 1.2) &&
                                     CGEventSource.buttonState(.combinedSessionState, button: .right)
                if !rightStillHeld {
                    isRightMouseDown = false
                    chordTriggered = false
                }
                return nil
            }

        case .rightMouseUp:
            isRightMouseDown = false
            if chordTriggered {
                let now = CFAbsoluteTimeGetCurrent()
                let leftStillHeld = isLeftMouseDown &&
                                    (now - chordTriggerTime <= 1.2) &&
                                    CGEventSource.buttonState(.combinedSessionState, button: .left)
                if !leftStillHeld {
                    isLeftMouseDown = false
                    chordTriggered = false
                }
                return nil
            }

        default:
            break
        }
    }

    // One shared, O(1) exact-match registry drives all configurable global shortcuts.
    if type == .keyDown && !gIsScreenshotActive,
       let match = configuredShortcutMatch(UInt16(event.getIntegerValueField(.keyboardEventKeycode)), flags: event.flags),
       (!gIsAltTabVisible || match.action == .switchWindows) {
        // Close Clipboard HUD if another global shortcut (AltTab, Screenshot, MenuBar, etc.) fires
        if gIsClipboardHUDVisible && match.action != .clipboard {
            gIsClipboardHUDVisible = false
            DispatchQueue.main.async { ClipboardManager.shared.hideHUD() }
        }
        if match.action == .switchWindows {
            gActiveModifierMask = match.binding.holdFlags
            gIsAltTabVisible = true
            DispatchQueue.main.async { WindowManager.shared.handleShortcut(isShift: match.reversed) }
        } else {
            var action = match.action
            let key = Int64(match.binding.keyCode)
            if gShortcutConfiguration.usesDefaultArrowChords && (123...126).contains(key) &&
                match.binding.flags == [.maskControl, .maskAlternate] {
                let now = CFAbsoluteTimeGetCurrent()
                if now - gLastSnapArrowTime <= 0.65 && gLastSnapArrowKey != key {
                    let pair = Set([gLastSnapArrowKey, key])
                    if pair == Set([123, 126]) { action = .topLeft }
                    else if pair == Set([124, 126]) { action = .topRight }
                    else if pair == Set([123, 125]) { action = .bottomLeft }
                    else if pair == Set([124, 125]) { action = .bottomRight }
                }
                gLastSnapArrowKey = action == match.action ? key : 0
                gLastSnapArrowTime = now
            } else { gLastSnapArrowKey = 0 }
            let repeats = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if !repeats || action.snapAction != nil {
                let requested = action
                DispatchQueue.main.async { ShortcutManager.shared.perform(requested) }
            }
        }
        return nil
    }

    // 3. AltTab Window Switching (Command + Tab or Option + Tab)
    if gIsAltTabEnabled && !gIsScreenshotActive {
        if type == .flagsChanged {
            let flags = event.flags
            if let activeMask = gActiveModifierMask, !activeMask.isEmpty {
                let isStillHeld = flags.intersection(activeMask) == activeMask
                if !isStillHeld {
                    gActiveModifierMask = nil
                    if gIsAltTabVisible {
                        gIsAltTabVisible = false
                        DispatchQueue.main.async {
                            WindowManager.shared.handleModifierReleased()
                        }
                    }
                }
            }
        }

        if type == .keyDown && gIsAltTabVisible {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            if let quickIdx = clipboardQuickPasteIndex(for: keyCode) {
                gIsAltTabVisible = false
                gActiveModifierMask = nil
                DispatchQueue.main.async { WindowManager.shared.selectIndexAndCommit(quickIdx) }
                return nil
            }
            switch keyCode {
            case 53: // Esc
                gIsAltTabVisible = false
                gActiveModifierMask = nil
                DispatchQueue.main.async { WindowManager.shared.cancel() }
                return nil
            case 36, 76, 49: // Return / Enter / Space -> commit selection immediately
                gIsAltTabVisible = false
                gActiveModifierMask = nil
                DispatchQueue.main.async { WindowManager.shared.handleModifierReleased() }
                return nil
            case 50, 123: // ` / ~ / Left Arrow -> previous
                DispatchQueue.main.async { WindowManager.shared.selectPrevious() }
                return nil
            case 124: // Right Arrow -> next
                DispatchQueue.main.async { WindowManager.shared.selectNext() }
                return nil
            case 126: // Up Arrow
                DispatchQueue.main.async { WindowManager.shared.selectUp() }
                return nil
            case 125: // Down Arrow
                DispatchQueue.main.async { WindowManager.shared.selectDown() }
                return nil
            case 13: // W -> Close window
                DispatchQueue.main.async { WindowManager.shared.closeSelectedWindow() }
                return nil
            case 46: // M -> Minimize / Unminimize window
                DispatchQueue.main.async { WindowManager.shared.toggleMinimizeSelectedWindow() }
                return nil
            case 4: // H -> Hide / Unhide app
                DispatchQueue.main.async { WindowManager.shared.toggleHideSelectedApp() }
                return nil
            case 12: // Q -> Quit app
                DispatchQueue.main.async { WindowManager.shared.quitSelectedApp() }
                return nil
            default:
                // Swallow stray keys while AltTab overlay is up so they don't leak into background apps.
                return nil
            }
        }
    }

    // 4. Media Keys (Brightness UP/DOWN F1/F2)
    if type.rawValue == NX_SYSDEFINED {
        guard let nsEvent = NSEvent(cgEvent: event) else {
            return Unmanaged.passUnretained(event)
        }

        if nsEvent.subtype.rawValue == 8 {
            let data1 = nsEvent.data1
            let keyCode = Int32((data1 & 0xFFFF0000) >> 16)
            let keyFlags = (data1 & 0x0000FFFF)
            let keyState = (((keyFlags & 0xFF00) >> 8)) == 0x0A

            if keyState && (keyCode == NX_KEYTYPE_BRIGHTNESS_UP || keyCode == NX_KEYTYPE_BRIGHTNESS_DOWN) {
                if !gIsCursorBasedBrightnessEnabled {
                    return Unmanaged.passUnretained(event)
                }
                let isUp = (keyCode == NX_KEYTYPE_BRIGHTNESS_UP)
                DispatchQueue.main.async {
                    _ = DisplayManager.shared.handleBrightnessKey(isUp: isUp)
                }
                return nil
            }
        }
    }

    // 5. Spacebar tracking ONLY while Screenshot Mode is active (zero global CPU/SwiftUI churn during normal typing!)
    if gIsScreenshotActive && (type == .keyDown || type == .keyUp) {
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)
        if keycode == 49 { // Space
            let isDown = (type == .keyDown)
            if gIsSpacePressed != isDown {
                gIsSpacePressed = isDown
                DispatchQueue.main.async {
                    ScreenshotManager.shared.isSpaceHeld = isDown
                }
            }
            return nil // Swallow Space in screenshot mode
        }
    }

    // 6. Standard F1/F2 KeyDowns, Screenshot Mode, Finder Cut/Paste, Clipboard HUD
    if type == .keyDown {
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let hasCmd = flags.contains(.maskCommand)
        let hasCtrl = flags.contains(.maskControl)
        let hasAlt = flags.contains(.maskAlternate)
        let hasShift = flags.contains(.maskShift)

        // Screenshot Active Hotkeys (Esc to cancel, ⌘C to copy, ⌘S to save, ⌘Z to undo, Tab to switch display)
        if gIsScreenshotActive {
            if keycode == 53 && !hasCmd && !hasCtrl && !hasAlt && !hasShift {
                DispatchQueue.main.async { ScreenshotManager.shared.cancelCapture() }
                return nil
            }
            if hasCmd && !hasCtrl && !hasAlt && !hasShift && keycode == 8 { // ⌘C
                DispatchQueue.main.async { ScreenshotManager.shared.copyToClipboard() }
                return nil
            }
            if hasCmd && !hasCtrl && !hasAlt && !hasShift && keycode == 1 { // ⌘S
                DispatchQueue.main.async { ScreenshotManager.shared.saveToDownloads() }
                return nil
            }
            if hasCmd && !hasCtrl && !hasAlt && !hasShift && keycode == 6 { // ⌘Z
                DispatchQueue.main.async { ScreenshotManager.shared.undoLastStroke() }
                return nil
            }
            if !hasCmd && !hasCtrl && !hasAlt && !hasShift && keycode == 48 { // Tab
                DispatchQueue.main.async { ScreenshotManager.shared.switchScreen() }
                return nil
            }
            return nil
        }

        // Brightness Keys: 144 = Brightness Up, 145 = Brightness Down, 120 = F2 (Up), 122 = F1 (Down)
        // Only intercept bare brightness / F1-F2 keys (never hijack ⌘F1, ⌥F1, ⇧F2, ⌃F1!).
        if !hasCmd && !hasCtrl && !hasAlt && !hasShift &&
            (keycode == 144 || keycode == 145 || keycode == 120 || keycode == 122) {
            if !gIsCursorBasedBrightnessEnabled {
                return Unmanaged.passUnretained(event)
            }
            let isUp = (keycode == 144 || keycode == 120)
            DispatchQueue.main.async {
                _ = DisplayManager.shared.handleBrightnessKey(isUp: isUp)
            }
            return nil
        }

        // Finder Cut & Paste (Windows-style ⌘X ➔ ⌘V)
        if gIsFinderCutPasteEnabled {
            if keycode == 53 && gIsFinderCutActive && !hasCmd && !hasCtrl && !hasAlt {
                if FinderCutPasteManager.isFinderFrontmost() {
                    DispatchQueue.main.async { FinderCutPasteManager.shared.cancelCut(quiet: false) }
                    return nil
                }
            }

            if hasCmd && !hasCtrl && !hasAlt && !hasShift {
                if keycode == 7 { // ⌘X -> Cut file(s) in Finder
                    if FinderCutPasteManager.isFinderFrontmost() && !FinderCutPasteManager.isFinderEditingText() {
                        DispatchQueue.main.async { FinderCutPasteManager.shared.triggerCut() }
                        return nil
                    }
                } else if keycode == 9 && gIsFinderCutActive { // ⌘V -> Move cut file(s) in Finder
                    if FinderCutPasteManager.isFinderFrontmost() && !FinderCutPasteManager.isFinderEditingText() {
                        if FinderCutPasteManager.hasFreshCutPasteboard() {
                            DispatchQueue.main.async { FinderCutPasteManager.shared.triggerPaste() }
                            return nil
                        } else {
                            // User copied something elsewhere via menu/right-click -> cancel cut & let ⌘V pass through!
                            gIsFinderCutActive = false
                            DispatchQueue.main.async { FinderCutPasteManager.shared.cancelCut(quiet: true) }
                        }
                    }
                } else if keycode == 8 && gIsFinderCutActive { // ⌘C -> cancels pending cut
                    gIsFinderCutActive = false
                    DispatchQueue.main.async { FinderCutPasteManager.shared.cancelCut(quiet: true) }
                }
            }
        }

        // Any ⌘C (8) or ⌘X (7) globally -> schedule quick ClipboardManager check
        if gIsClipboardEnabled && hasCmd && !hasCtrl && !hasAlt && (keycode == 8 || keycode == 7) {
            DispatchQueue.main.async { ClipboardManager.shared.scheduleQuickCheck() }
        }

        // Clipboard HUD Active Keys
        if gIsClipboardHUDVisible {
            if hasCmd && !hasCtrl && !hasAlt && !hasShift {
                if keycode == 126 {
                    DispatchQueue.main.async { ClipboardManager.shared.moveSelectedPinned(direction: .up) }
                    return nil
                } else if keycode == 125 {
                    DispatchQueue.main.async { ClipboardManager.shared.moveSelectedPinned(direction: .down) }
                    return nil
                } else if keycode == 43 { // ⌘, -> Toggle Clipboard Settings inside HUD
                    DispatchQueue.main.async { ClipboardManager.shared.toggleHUDSettings() }
                    return nil
                } else if keycode == 16 { // ⌘Y -> Native macOS Quick Look (same shortcut as Finder!)
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.toggleQuickLookForSelected()
                    }
                    return nil
                } else if keycode == 8 && gIsClipboardSearchEmpty { // ⌘C -> Copy selected item without pasting
                    DispatchQueue.main.async { ClipboardManager.shared.copySelectedItemOnly() }
                    return nil
                } else if let index = clipboardQuickPasteIndex(for: keycode) { // ⌘1...⌘9 -> Quick paste even while searching!
                    DispatchQueue.main.async { ClipboardManager.shared.pasteItemAt(index: index) }
                    return nil
                }
            }

            if !hasCmd && !hasCtrl {
                if keycode == 53 { // Esc -> Close QuickLook first, then Settings, then HUD
                    DispatchQueue.main.async {
                        if ClipboardManager.shared.isQuickLookVisible {
                            ClipboardManager.shared.closeQuickLook()
                        } else if ClipboardManager.shared.isShowingHUDSettings {
                            ClipboardManager.shared.isShowingHUDSettings = false
                        } else {
                            gIsClipboardHUDVisible = false
                            ClipboardManager.shared.hideHUD()
                        }
                    }
                    return nil
                } else if keycode == 49 && !hasAlt && !hasShift && (gIsClipboardQuickLookOpen || (gIsClipboardSearchEmpty && gCanQuickLookSelectedItem)) {
                    // Spacebar -> Native macOS Quick Look toggle (identical to macOS Finder!)
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.toggleQuickLookForSelected()
                    }
                    return nil
                } else if keycode == 48 && !hasAlt { // Tab / ⇧Tab -> Cycle filter tabs
                    let rev = hasShift
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.cycleFilter(reverse: rev)
                    }
                    return nil
                } else if keycode == 126 { // Up Arrow
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.selectPrevious()
                    }
                    return nil
                } else if keycode == 125 { // Down Arrow
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.selectNext()
                    }
                    return nil
                } else if keycode == 36 || keycode == 76 { // Return (paste) / ⇧Return (invert plain-text)
                    let shiftHeld = hasShift
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        let plain = shiftHeld ? !ClipboardManager.shared.defaultPastePlainText : ClipboardManager.shared.defaultPastePlainText
                        ClipboardManager.shared.pasteSelectedItem(plainTextOnly: plain)
                    }
                    return nil
                } else if hasAlt && keycode == 35 { // ⌥P -> pin / unpin
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.togglePinSelected()
                    }
                    return nil
                } else if hasAlt && (keycode == 51 || keycode == 117) { // ⌥⌫ -> delete
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.deleteSelectedItem()
                    }
                    return nil
                } else if !hasAlt && !hasShift && gIsClipboardSearchEmpty,
                          let index = clipboardQuickPasteIndex(for: keycode) { // 1...9 when search empty
                    DispatchQueue.main.async {
                        guard !ClipboardManager.shared.isShowingHUDSettings else { return }
                        ClipboardManager.shared.pasteItemAt(index: index)
                    }
                    return nil
                }
            }
        }
    }

    return Unmanaged.passUnretained(event)
}

// Kept separate from dispatch so matching/feature toggles can be tested without moving windows.
func configuredShortcutMatch(_ key: UInt16, flags: CGEventFlags) -> ShortcutMatch? {
    guard let match = gShortcutConfiguration.match(key, flags: flags) else { return nil }
    let enabled: Bool
    switch match.action {
    case .screenshot: enabled = gIsScreenshotEnabled
    case .clipboard: enabled = gIsClipboardEnabled
    case .switchWindows: enabled = gIsAltTabEnabled
    case .menuBar: enabled = gIsMenuBarHiderEnabled
    default: enabled = gIsWindowSnapEnabled
    }
    return enabled ? match : nil
}

// MARK: - KeyInterceptor Singleton

@MainActor
public class KeyInterceptor {
    public static let shared = KeyInterceptor()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retryWorkItem: DispatchWorkItem?
    private var retryAttempt: Int = 0
    private var loggedTapFailure: Bool = false

    public var currentTap: CFMachPort? {
        return eventTap
    }

    private init() {}

    public func updateSettings() {
        gIsMouseChordEnabled = (UserDefaults.standard.object(forKey: "mouse_chord_enabled") as? Bool) ?? true
        gIsAltTabEnabled = (UserDefaults.standard.object(forKey: "alttab_enabled") as? Bool) ?? true
        gIsClipboardEnabled = (UserDefaults.standard.object(forKey: "clipboard_monitoring_enabled") as? Bool) ?? true
        gIsFinderCutPasteEnabled = (UserDefaults.standard.object(forKey: "finder_cut_paste_enabled") as? Bool) ?? true
        gShortcutConfiguration = ShortcutManager.shared.configuration
        gIsWindowSnapEnabled = (UserDefaults.standard.object(forKey: "window_snap_enabled") as? Bool) ?? true
        gIsCursorBasedBrightnessEnabled = (UserDefaults.standard.object(forKey: "cursor_based_brightness") as? Bool) ?? true
        gIsScreenshotEnabled = (UserDefaults.standard.object(forKey: "screenshot_enabled") as? Bool) ?? true
        gIsMenuBarHiderEnabled = (UserDefaults.standard.object(forKey: "menubar_hider_enabled") as? Bool) ?? true
    }

    public func start() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        guard eventTap == nil else { return }

        updateSettings()

        // Listen for Media Keys, KeyDowns, KeyUps, FlagsChanged, and Mouse Left/Right events.
        let keyMask: UInt64 = (UInt64(1) << UInt64(NX_SYSDEFINED)) |
                              (UInt64(1) << UInt64(CGEventType.keyDown.rawValue)) |
                              (UInt64(1) << UInt64(CGEventType.keyUp.rawValue)) |
                              (UInt64(1) << UInt64(CGEventType.flagsChanged.rawValue))
        let mouseMask: UInt64 = (UInt64(1) << UInt64(CGEventType.leftMouseDown.rawValue)) |
                                (UInt64(1) << UInt64(CGEventType.leftMouseUp.rawValue)) |
                                (UInt64(1) << UInt64(CGEventType.leftMouseDragged.rawValue)) |
                                (UInt64(1) << UInt64(CGEventType.rightMouseDown.rawValue)) |
                                (UInt64(1) << UInt64(CGEventType.rightMouseUp.rawValue)) |
                                (UInt64(1) << UInt64(CGEventType.rightMouseDragged.rawValue))
        let mask: UInt64 = keyMask | mouseMask

        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: eventTapCallback,
            userInfo: nil
        )

        guard let validTap = tap else {
            let trusted = AXIsProcessTrusted()
            if !loggedTapFailure {
                loggedTapFailure = true
                appLog("⚠️ KeyInterceptor: Could not create session CGEventTap. AXIsProcessTrusted=\(trusted). Will retry with backoff.")
            }
            // Exponential backoff: 2s -> 5s -> 15s -> 30s (capped), eliminating log/CPU spam while untrusted.
            let delays: [TimeInterval] = [2.0, 5.0, 15.0, 30.0]
            let delay = delays[min(retryAttempt, delays.count - 1)]
            retryAttempt += 1
            let work = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    self?.start()
                }
            }
            retryWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return
        }

        retryAttempt = 0
        loggedTapFailure = false
        self.eventTap = validTap
        gCurrentTap = validTap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, validTap, 0)
        self.runLoopSource = source

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: validTap, enable: true)
        appLog("✅ KeyInterceptor: Active on Session level (Safe, no deadlocks).")
    }

    public func stop() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            self.eventTap = nil
            self.runLoopSource = nil
            gCurrentTap = nil
            appLog("⏹ KeyInterceptor stopped.")
        }
    }
}
