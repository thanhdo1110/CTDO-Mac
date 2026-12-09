import Foundation
import AppKit
import SwiftUI

// Fast lock-free flags for eventTapCallback (Session level)
public var gIsFinderCutPasteEnabled: Bool = true
public var gIsFinderCutActive: Bool = false
public var gIsSynthesizingEvent: Bool = false
public var gFinderCutChangeCount: Int = -1

// MARK: - Toast View for Finder Cut & Paste Feedback

public struct FinderCutToastView: View {
    public let icon: String
    public let iconColor: Color
    public let title: String
    public let subtitle: String?

    public var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.18))
                    .frame(width: 28, height: 28)

                Image(systemName: icon)
                    .font(.system(size: FS.title, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: FS.body, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let sub = subtitle {
                    Text(sub)
                        .font(.system(size: FS.caption, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minWidth: 220, maxWidth: 360, minHeight: 46)
        .background(
            RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )
        )
    }
}

// MARK: - Finder Cut & Paste Manager Singleton

@MainActor
public class FinderCutPasteManager: ObservableObject {
    public static let shared = FinderCutPasteManager()

    @Published public var isEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "finder_cut_paste_enabled")
            gIsFinderCutPasteEnabled = isEnabled
            if !isEnabled {
                cancelCut(quiet: true)
            }
        }
    }

    @Published public var isDetailsExpanded: Bool = false {
        didSet {
            UserDefaults.standard.set(isDetailsExpanded, forKey: "finder_cut_details_expanded")
        }
    }

    @Published public var isCutActive: Bool = false
    @Published public var cutFileNames: [String] = []

    private var cutURLs: [URL] = []
    private var cutChangeCount: Int = -1
    private var toastPanel: NSPanel?
    private var toastDismissWorkItem: DispatchWorkItem?
    private var toastGeneration: UInt64 = 0

    private init() {
        if UserDefaults.standard.object(forKey: "finder_cut_paste_enabled") != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: "finder_cut_paste_enabled")
        } else {
            self.isEnabled = true
        }
        gIsFinderCutPasteEnabled = self.isEnabled

        if UserDefaults.standard.object(forKey: "finder_cut_details_expanded") != nil {
            self.isDetailsExpanded = UserDefaults.standard.bool(forKey: "finder_cut_details_expanded")
        }
    }

    // MARK: - Lazy Floating Toast Panel (0 RAM at idle)

    private func ensureToastPanel() -> NSPanel {
        if let existing = toastPanel { return existing }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 46),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.toastPanel = panel
        return panel
    }

    // MARK: - Frontmost & Text Editing Inspection

    nonisolated public static func isFinderFrontmost() -> Bool {
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    }

    /// Fast synchronous check whether the pasteboard still holds our cut files (called by KeyInterceptor before swallowing ⌘V).
    nonisolated public static func hasFreshCutPasteboard() -> Bool {
        gIsFinderCutActive && gFinderCutChangeCount != -1 && NSPasteboard.general.changeCount == gFinderCutChangeCount
    }

    /// Determines if Finder's focused element is a text field (e.g. renaming a file, searching, or entering password).
    /// Enforces a strict 30ms AX timeout so `eventTapCallback` can never stall WindowServer.
    nonisolated public static func isFinderEditingText() -> Bool {
        guard let finder = NSWorkspace.shared.frontmostApplication,
              finder.bundleIdentifier == "com.apple.finder" else {
            return false
        }

        let appElement = AXUIElementCreateApplication(finder.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 0.03)
        var focusedElement: AnyObject?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focusedElement) == .success,
              let focusedRef = focusedElement,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return false
        }
        let element = unsafeBitCast(focusedRef, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.03)

        var role: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
           let roleStr = role as? String {
            if roleStr == "AXTextField" || roleStr == "AXTextArea" || roleStr == "AXComboBox" || roleStr == "AXSecureTextField" {
                return true
            }
        }

        var subrole: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) == .success,
           let subroleStr = subrole as? String {
            if subroleStr == "AXSearchField" || subroleStr == "AXSecureTextField" {
                return true
            }
        }

        return false
    }

    // MARK: - Cut Action (Triggered on ⌘X)

    public func triggerCut() {
        guard isEnabled else { return }

        let beforeChangeCount = NSPasteboard.general.changeCount
        synthesizeCmdC()

        // Verify NSPasteboard.changeCount actually incremented so stale clipboard files are NEVER mistakenly cut!
        pollCutResult(beforeChangeCount: beforeChangeCount, attempt: 0)
    }

    private func pollCutResult(beforeChangeCount: Int, attempt: Int) {
        let delay: TimeInterval = attempt == 0 ? 0.06 : 0.10
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            let pb = NSPasteboard.general
            if pb.changeCount == beforeChangeCount {
                if attempt < 1 {
                    self.pollCutResult(beforeChangeCount: beforeChangeCount, attempt: attempt + 1)
                    return
                }
                // Nothing was selected in Finder (pasteboard unchanged) -> do not cut stale clipboard items!
                self.clearCutState()
                return
            }

            let urls = (pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL]) ?? []
            let fileURLs = urls.filter { $0.isFileURL }

            if !fileURLs.isEmpty {
                self.cutURLs = fileURLs
                self.cutFileNames = fileURLs.map { $0.lastPathComponent }
                self.cutChangeCount = pb.changeCount
                gFinderCutChangeCount = pb.changeCount
                self.isCutActive = true
                gIsFinderCutActive = true

                NSSound(named: "Tink")?.play()

                let title: String
                if fileURLs.count == 1 {
                    title = tr("Đã cắt: \(fileURLs[0].lastPathComponent)", "Cut: \(fileURLs[0].lastPathComponent)")
                } else {
                    title = tr("Đã cắt \(fileURLs.count) tệp và thư mục", "Cut \(fileURLs.count) items")
                }

                self.showToast(
                    icon: "scissors",
                    iconColor: .secondary,
                    title: title,
                    subtitle: tr("Bấm ⌘V để di chuyển • Esc để huỷ", "Press ⌘V to move • Esc to cancel")
                )
                appLog("✂️ FinderCutPaste: Cut \(fileURLs.count) item(s)")
            } else {
                self.clearCutState()
            }
        }
    }

    // MARK: - Paste Action (Triggered on ⌘V when Cut is active)

    public func triggerPaste() {
        guard isEnabled && isCutActive else { return }

        let pb = NSPasteboard.general
        if self.cutChangeCount != -1 && pb.changeCount != self.cutChangeCount {
            appLog("⚠️ FinderCutPaste: Pasteboard changed since cut; cancelling cut state.")
            cancelCut(quiet: true)
            return
        }

        let count = cutURLs.count
        let first = cutFileNames.first ?? tr("tệp", "file")

        // Synthesize Option + Command + V (Native Finder "Move Item Here")
        synthesizeOptCmdV()
        clearCutState()

        let title: String
        if count == 1 {
            title = tr("Đang di chuyển: \(first)", "Moving: \(first)")
        } else if count > 1 {
            title = tr("Đang di chuyển \(count) mục", "Moving \(count) items")
        } else {
            title = tr("Đã gửi lệnh di chuyển", "Move command sent")
        }

        showToast(
            icon: "shippingbox.fill",
            iconColor: .secondary,
            title: title,
            subtitle: tr("Finder đang di chuyển vào thư mục hiện tại", "Finder is moving items to the current folder")
        )
        appLog("📦 FinderCutPaste: Triggered move for \(count) item(s) via ⌥⌘V")
    }

    // MARK: - Cancel Cut (Triggered on Esc or explicit ⌘C)

    public func cancelCut(quiet: Bool = false) {
        let wasActive = isCutActive || gIsFinderCutActive
        clearCutState()
        guard wasActive else { return }

        if !quiet {
            showToast(
                icon: "xmark.circle.fill",
                iconColor: .secondary,
                title: tr("Đã huỷ lệnh cắt", "Cut Cancelled"),
                subtitle: tr("Tệp vẫn giữ nguyên vị trí cũ", "Files remained in original location")
            )
            NSSound(named: "Pop")?.play()
        }
        appLog("✕ FinderCutPaste: Cut cancelled (quiet=\(quiet))")
    }

    private func clearCutState() {
        self.isCutActive = false
        gIsFinderCutActive = false
        gFinderCutChangeCount = -1
        self.cutURLs = []
        self.cutFileNames = []
        self.cutChangeCount = -1
    }

    // MARK: - Keystroke Synthesis (Tagged with Magic UserData — Zero Blind Window!)

    private func synthesizeCmdC() {
        let src = CGEventSource(stateID: .combinedSessionState)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: 8, keyDown: true) {
            down.flags = .maskCommand
            down.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
            down.post(tap: .cgSessionEventTap)
        }
        if let up = CGEvent(keyboardEventSource: src, virtualKey: 8, keyDown: false) {
            up.flags = .maskCommand
            up.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
            up.post(tap: .cgSessionEventTap)
        }
    }

    private func synthesizeOptCmdV() {
        let src = CGEventSource(stateID: .combinedSessionState)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: true) {
            down.flags = [.maskCommand, .maskAlternate]
            down.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
            down.post(tap: .cgSessionEventTap)
        }
        if let up = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: false) {
            up.flags = [.maskCommand, .maskAlternate]
            up.setIntegerValueField(.eventSourceUserData, value: kHyperMacSyntheticEventUserData)
            up.post(tap: .cgSessionEventTap)
        }
    }

    // MARK: - Toast Presentation & Auto-dismiss

    private func showToast(icon: String, iconColor: Color, title: String, subtitle: String?) {
        let panel = ensureToastPanel()
        toastDismissWorkItem?.cancel()
        toastGeneration &+= 1
        let gen = toastGeneration

        let rootView = FinderCutToastView(
            icon: icon,
            iconColor: iconColor,
            title: title,
            subtitle: subtitle
        )

        let hostingView = NSHostingView(rootView: rootView)
        let fittingSize = hostingView.fittingSize
        panel.setContentSize(fittingSize)
        panel.contentView = hostingView

        // Position above Dock on the screen containing cursor or main screen
        let mouseLoc = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main ?? NSScreen.screens.first
        if let s = targetScreen {
            let vf = s.visibleFrame
            let x = vf.origin.x + (vf.width - fittingSize.width) / 2
            let y = vf.origin.y + 36
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 1.0
        }

        let workItem = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel, self.toastGeneration == gen else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.22
                panel.animator().alphaValue = 0.0
            }, completionHandler: { [weak self, weak panel] in
                Task { @MainActor in
                    guard let self, let panel, self.toastGeneration == gen else { return }
                    panel.orderOut(nil)
                    panel.contentView = nil // Release SwiftUI/CA layer memory when hidden!
                }
            })
            self.toastDismissWorkItem = nil
        }

        self.toastDismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: workItem)
    }
}
