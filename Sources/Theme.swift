import SwiftUI
import AppKit

/// Design tokens dùng chung cho toàn bộ UI. Giữ ít bậc để giao diện gọn, nhất quán.
/// Quy ước: không dùng cỡ chữ < `FS.caption` (10pt); đậm chỉ dùng cho số lớn (>= `FS.value`).

/// Cỡ chữ (pt).
enum FS {
    static let caption: CGFloat = 10   // chú thích, gợi ý phụ (sàn tối thiểu Apple HIG)
    static let label: CGFloat = 11     // nhãn, nút nhỏ, tag
    static let body: CGFloat = 12      // nội dung chính
    static let title: CGFloat = 13     // tiêu đề thẻ
    static let subhead: CGFloat = 14   // tiêu đề mục lớn
    static let value: CGFloat = 16     // số liệu nổi bật
    static let display: CGFloat = 22   // số lớn
    static let hero: CGFloat = 28
    static let huge: CGFloat = 32
    static let mega: CGFloat = 36
}

/// Bo góc.
enum Rad {
    static let sm: CGFloat = 6    // nút, chip, ô nhỏ
    static let md: CGFloat = 10   // thẻ
    static let lg: CGFloat = 14   // bảng lớn
}

/// Màu ngữ nghĩa: chỉ dùng màu khi nó mang ý nghĩa. Mọi thứ khác dùng accent hoặc xám.
enum Tone {
    static let accent = Color.accentColor   // bật / đang chọn / hành động chính
    /// Xanh lá dịu (không dùng systemGreen chói): sáng hơn một chút ở dark mode.
    static let good = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.36, green: 0.76, blue: 0.49, alpha: 1)
            : NSColor(srgbRed: 0.16, green: 0.52, blue: 0.30, alpha: 1)
    })                                      // đã cấp / ổn / hoàn tất
    static let warn = Color.orange          // cảnh báo
    static let bad = Color.red              // lỗi / nguy hiểm
    static let muted = Color.secondary      // icon và chữ phụ (mặc định cho icon)
}

/// Bố cục "tràn dòng": các phần tử tự xuống hàng theo từng mục (không bẻ chữ giữa chừng).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + lineSpacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: proposal.width ?? width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > bounds.width { x = 0; y += rowH + lineSpacing; rowH = 0 }
            sub.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), anchor: .topLeading, proposal: .unspecified)
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

/// Bảng phím tắt 2 cột: mô tả bên trái, phím bên phải, các cột thẳng hàng.
struct ShortcutGrid<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 14, alignment: .top), GridItem(.flexible(), alignment: .top)],
            alignment: .leading,
            spacing: 6
        ) { content() }
    }
}

/// Nền thẻ duy nhất cho toàn app: rõ nét trên cả Light & Dark mode, cùng bo góc, cùng viền mảnh.
extension View {
    func cardBackground(highlighted: Bool = false) -> some View {
        background(
            RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                        .stroke(
                            highlighted ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08),
                            lineWidth: highlighted ? 1.25 : 1
                        )
                )
        )
    }
}

// MARK: - CTDO Brand Identity & Cached Assets (CTDOTEAM · Dev by dothanh1110)

@MainActor
enum BrandAssets {
    static let appName = "CTDO"
    static let teamName = "CTDOTEAM"
    static let developer = "dothanh1110"
    static let taglineVI = "Bộ công cụ tối ưu macOS của CTDOTEAM"
    static let taglineEN = "macOS Control Suite by CTDOTEAM"

    /// Signature emerald-to-cyan gradient matching the CTDO mark.
    static let brandEmerald = Color(red: 0.24, green: 0.78, blue: 0.59)
    static let brandCyan = Color(red: 0.00, green: 0.71, blue: 0.85)
    static let brandGradient = LinearGradient(
        colors: [brandEmerald, brandCyan],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    private static func loadResourceImage(named name: String, ext: String) -> NSImage? {
        if let path = Bundle.main.path(forResource: name, ofType: ext),
           let img = NSImage(contentsOfFile: path) {
            return img
        }
        let fallbacks = [
            "/Applications/CTDO.app/Contents/Resources/\(name).\(ext)",
            "/Applications/HyperMac.app/Contents/Resources/\(name).\(ext)",
            FileManager.default.currentDirectoryPath + "/Resources/\(name).\(ext)"
        ]
        for path in fallbacks where FileManager.default.fileExists(atPath: path) {
            if let img = NSImage(contentsOfFile: path) { return img }
        }
        return nil
    }

    static let appLogo: NSImage? = loadResourceImage(named: "ctdo_logo", ext: "png")

    static let coverImage: NSImage? = loadResourceImage(named: "cover", ext: "jpg")

    /// Crisp 18x18pt monochrome template icon for the macOS Menu Bar (auto-adapts Dark/Light Menu Bar).
    static let menuBarIcon: NSImage = {
        let img = NSImage(size: NSSize(width: 18, height: 18))
        var loadedAny = false
        for candidate in ["menubar_icon", "menubar_icon@2x", "menubar_icon@3x"] {
            if let src = loadResourceImage(named: candidate, ext: "png") {
                for rep in src.representations {
                    img.addRepresentation(rep)
                    loadedAny = true
                }
            }
        }
        if loadedAny {
            img.size = NSSize(width: 18, height: 18)
            img.isTemplate = true
            return img
        }
        let fallback = NSImage(systemSymbolName: "command.circle.fill", accessibilityDescription: appName) ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }()
}
