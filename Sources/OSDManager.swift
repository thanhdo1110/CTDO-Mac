import SwiftUI
import AppKit

// MARK: - Observable OSD State (avoids rebuilding NSHostingView on every F1/F2 press)

@MainActor
private final class OSDState: ObservableObject {
    @Published var title: String = ""
    @Published var value: Double = 0.5
}

// MARK: - OSD HUD View

public struct OSDView: View {
    public let title: String
    public let value: Double // 0.0 ... 1.0

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: value > 0.01 ? "sun.max.fill" : "sun.min")
                .font(.system(size: FS.mega, weight: .medium))
                .foregroundStyle(.primary)
                .accessibilityHidden(true)

            Text(title)
                .font(.system(size: FS.body, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            // Progress Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.15))
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: max(0, min(geo.size.width, geo.size.width * CGFloat(value))))
                }
            }
            .frame(height: 7)
            .padding(.horizontal, 4)
        }
        .padding(18)
        .frame(width: 170, height: 150)
        .background(
            RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: Rad.lg, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
        )
    }
}

private struct LiveOSDView: View {
    @ObservedObject var state: OSDState
    var body: some View {
        OSDView(title: state.title, value: state.value)
    }
}

// MARK: - OSD Manager

@MainActor
public class OSDManager {
    public static let shared = OSDManager()

    private let state = OSDState()
    private var panel: NSPanel?
    private var hideTimer: Timer?
    private var showGeneration: UInt64 = 0

    private init() {}

    private func ensurePanel() -> NSPanel {
        if let existing = panel { return existing }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 170, height: 150),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.panel = p
        return p
    }

    public func show(title: String, brightness: Double, on screen: NSScreen?) {
        let panel = ensurePanel()
        showGeneration &+= 1
        let gen = showGeneration

        state.title = title
        state.value = max(0.0, min(1.0, brightness))

        if panel.contentView == nil {
            panel.contentView = NSHostingView(rootView: LiveOSDView(state: state))
        }

        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        if let s = targetScreen {
            let vf = s.visibleFrame
            let x = vf.origin.x + (vf.width - 170) / 2
            let y = vf.origin.y + 84
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        // Cancel any in-flight fade animation immediately
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = 1.0
        }
        panel.alphaValue = 1.0
        panel.orderFrontRegardless()

        hideTimer?.invalidate()
        let timer = Timer(timeInterval: 1.2, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.fadeOut(generation: gen)
            }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    private func fadeOut(generation: UInt64) {
        guard showGeneration == generation, let panel = panel else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self, weak panel] in
            Task { @MainActor in
                guard let self, let panel, self.showGeneration == generation else { return }
                panel.orderOut(nil)
                panel.contentView = nil // Release SwiftUI/CA layer memory when hidden
            }
        })
    }
}
