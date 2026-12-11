import SwiftUI
import JustSnapCore

// SF Symbols are centralized here so icon geometry stays native and no view
// substitutes text, Unicode glyphs, or emoji for interface icons.
// Two explicitly approved exceptions follow:
// - The Provider identity monograms below reproduce the prototype's labels, not generic action icons.
// - The capture toolbar's annotation icons are the library icons that capture-annotation::REQ-001/AC-02 names.
//   See `LibraryIcon`.
enum JustSnapIcon: String {
    case extract = "text.alignleft"
    case translate = "character.book.closed"
    case language = "globe"
    case provider = "cpu"
    case close = "xmark"
    case copy = "doc.on.doc"
    case retry = "arrow.clockwise"
    case capture = "viewfinder"
    case paste = "list.clipboard"
    case permission = "rectangle.inset.filled.and.person.filled"
    case complete = "checkmark.circle.fill"
    case warning = "exclamationmark.triangle.fill"
    case key = "key.fill"
    case model = "cpu.fill"
    case info = "info.circle"
    case history = "clock.arrow.circlepath"
    case settings = "gearshape"
    case update = "arrow.down.circle"
    case folder = "folder"
    case search = "magnifyingglass"
    case pin = "pin"
    case pinned = "pin.fill"
    case delete = "trash"
    case providerList = "server.rack"
    case general = "slider.horizontal.3"
    case warningBadge = "exclamationmark.circle.fill"
    case downloaded = "checkmark.circle"
    case diagnostics = "doc.text.magnifyingglass"
    case chevronDown = "chevron.down"
    case lock = "lock.fill"
    case eye = "eye"
    case eyeSlash = "eye.slash"

    /// A Pasted Text record's thumbnail (clipboard-paste::REQ-008/AC-02): the Extract symbol, chosen by the user on
    /// 2026-11-18. Raw values are unique, so it shares the case.
    static let pastedText = JustSnapIcon.extract

    var image: Image {
        Image(systemName: rawValue)
    }
}

struct ProviderIdentityMark: View {
    let provider: ProviderID

    private var monogram: String {
        switch provider {
        case .deepSeek: "DS"
        case .openAI: "OA"
        case .gemini: "G"
        }
    }

    var body: some View {
        Text(verbatim: monogram)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(JustSnapTheme.providerMarkForeground)
            .frame(
                width: ManagementCenterMetrics.providerMarkSize,
                height: ManagementCenterMetrics.providerMarkSize
            )
            .background(JustSnapTheme.providerMarkBackground, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
    }
}

// The brand emblem follows the approved onboarding vector, not a text glyph.
struct OnboardingBrandMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(CGRect(x: 5, y: 7, width: 14, height: 10))
        for x in [8.0, 16.0] {
            path.move(to: CGPoint(x: x, y: 4))
            path.addLine(to: CGPoint(x: x, y: 7))
            path.move(to: CGPoint(x: x, y: 17))
            path.addLine(to: CGPoint(x: x, y: 20))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}

// Save uses a floppy disk, the convention the user chose (2026-10-29). SF Symbols has no floppy disk, so
// this is the one generic action icon drawn here: Lucide's "save" outline, whose 24-unit grid draws in
// 3...21. The outline fills the rect it is given, so its size is set by the frame alone.
struct FloppyDiskShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 3))
        path.addLine(to: CGPoint(x: 15.2, y: 3))
        path.addQuadCurve(to: CGPoint(x: 16.6, y: 3.6), control: CGPoint(x: 16, y: 3))
        path.addLine(to: CGPoint(x: 20.4, y: 7.4))
        path.addQuadCurve(to: CGPoint(x: 21, y: 8.8), control: CGPoint(x: 21, y: 8))
        path.addLine(to: CGPoint(x: 21, y: 19))
        path.addArc(tangent1End: CGPoint(x: 21, y: 21), tangent2End: CGPoint(x: 19, y: 21), radius: 2)
        path.addLine(to: CGPoint(x: 5, y: 21))
        path.addArc(tangent1End: CGPoint(x: 3, y: 21), tangent2End: CGPoint(x: 3, y: 19), radius: 2)
        path.addLine(to: CGPoint(x: 3, y: 5))
        path.addArc(tangent1End: CGPoint(x: 3, y: 3), tangent2End: CGPoint(x: 5, y: 3), radius: 2)
        path.closeSubpath()
        // Label area at the bottom.
        path.move(to: CGPoint(x: 17, y: 21))
        path.addLine(to: CGPoint(x: 17, y: 14))
        path.addArc(tangent1End: CGPoint(x: 17, y: 13), tangent2End: CGPoint(x: 16, y: 13), radius: 1)
        path.addLine(to: CGPoint(x: 8, y: 13))
        path.addArc(tangent1End: CGPoint(x: 7, y: 13), tangent2End: CGPoint(x: 7, y: 14), radius: 1)
        path.addLine(to: CGPoint(x: 7, y: 21))
        // Shutter at the top.
        path.move(to: CGPoint(x: 7, y: 3))
        path.addLine(to: CGPoint(x: 7, y: 7))
        path.addArc(tangent1End: CGPoint(x: 7, y: 8), tangent2End: CGPoint(x: 8, y: 8), radius: 1)
        path.addLine(to: CGPoint(x: 15, y: 8))
        return path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / 18, y: rect.height / 18)
                .translatedBy(x: -3, y: -3)
        )
    }
}

/// Drawn as wide as the Copy symbol next to it in the capture toolbar: 13 pt including the stroke, inset
/// by half the stroke so the outline stays inside its frame.
struct FloppyDiskIcon: View {
    private static let lineWidth: CGFloat = 1.2

    var body: some View {
        FloppyDiskShape()
            .stroke(style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
            .padding(Self.lineWidth / 2)
    }
}

/// Icons of an icon library, drawn from the library's own published geometry instead of an SF Symbol: the
/// capture toolbar's annotation icons (capture-annotation::REQ-001/AC-02).
///
/// Each icon is the elements of the library's SVG file on its 24 × 24 grid, copied as published and drawn
/// with CoreGraphics through `SVGPathData`. Loading the SVG as an `NSImage` would be less code, but it was only
/// seen working on macOS 27 and the app supports 14.4; a `CGPath` needs nothing from the system but the
/// drawing it has always had. Lucide icons are outlines: a 2 unit stroke with round caps and joins, which
/// `LibraryIconShape` keeps at any size.
enum LibraryIcon {
    case rectangleHorizontal
    case circle
    case arrowUpRight
    case slash
    case pencil
    case undo2
    case redo2

    enum Element {
        case path(String)
        /// SVG `<circle>`.
        case circle(cx: Double, cy: Double, r: Double)
        /// SVG `<rect>`: its corner radius applies to both axes.
        case rect(x: Double, y: Double, width: Double, height: Double, cornerRadius: Double)
    }

    /// The icon library's SVG elements, as published.
    var elements: [Element] {
        switch self {
        case .rectangleHorizontal:
            // Lucide rectangle-horizontal
            [.rect(x: 2, y: 6, width: 20, height: 12, cornerRadius: 2)]
        case .circle:
            // Lucide circle
            [.circle(cx: 12, cy: 12, r: 10)]
        case .arrowUpRight:
            // Lucide arrow-up-right
            [.path("M7 7h10v10"), .path("M7 17 17 7")]
        case .slash:
            // Lucide slash
            [.path("M22 2 2 22")]
        case .pencil:
            // Lucide pencil
            [
                .path("M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"),
                .path("m15 5 4 4"),
            ]
        case .undo2:
            // Lucide undo-2
            [.path("M9 14 4 9l5-5"), .path("M4 9h10.5a5.5 5.5 0 0 1 5.5 5.5a5.5 5.5 0 0 1-5.5 5.5H11")]
        case .redo2:
            // Lucide redo-2
            [.path("m15 14 5-5-5-5"), .path("M20 9H9.5A5.5 5.5 0 0 0 4 14.5A5.5 5.5 0 0 0 9.5 20H13")]
        }
    }

    /// The elements on the 24 unit grid.
    var cgPath: CGPath {
        let path = CGMutablePath()
        for element in elements {
            switch element {
            case let .path(data):
                if let shape = SVGPathData.path(from: data) { path.addPath(shape) }
            case let .circle(cx, cy, r):
                path.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
            case let .rect(x, y, width, height, cornerRadius):
                path.addPath(CGPath(
                    roundedRect: CGRect(x: x, y: y, width: width, height: height),
                    cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil
                ))
            }
        }
        return path
    }
}

/// A library icon's outline as a shape that fills its rect: the 24 unit grid scaled to the rect, the stroke
/// scaled with it, so the icon looks the same at every size.
struct LibraryIconShape: Shape {
    static let grid: CGFloat = 24
    static let strokeWidth: CGFloat = 2

    let icon: LibraryIcon

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / Self.grid
        var transform = CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale)
        guard let placed = icon.cgPath.copy(using: &transform) else { return Path() }
        return Path(placed.copy(
            strokingWithWidth: Self.strokeWidth * scale, lineCap: .round, lineJoin: .round, miterLimit: 10
        ))
    }
}

/// A library icon at `size` points, in the foreground colour.
struct LibraryIconView: View {
    let icon: LibraryIcon
    let size: CGFloat

    var body: some View {
        LibraryIconShape(icon: icon)
            .fill()
            .frame(width: size, height: size)
    }
}
