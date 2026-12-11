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
/// Each icon is the elements of the library's SVG file on the grid the library draws it on, copied as published
/// and drawn with CoreGraphics through `SVGPathData`. Loading the SVG as an `NSImage` would be less code, but it
/// was only seen working on macOS 27 and the app supports 14.4; a `CGPath` needs nothing from the system but the
/// drawing it has always had. Lucide and Tabler icons are outlines on a 24 unit grid: a 2 unit stroke with round
/// caps and joins, which `LibraryIconShape` keeps at any size. A Material Symbols icon is filled, with no stroke
/// at all, and its grid is a 960 unit square whose top is at -960 (its viewBox is `0 -960 960 960`): stroking its
/// path as the outlines are would draw an empty-looking ring around every dot, and giving it the 24 unit grid would
/// draw it off the screen.
enum LibraryIcon {
    case rectangleHorizontal
    case circle
    case arrowUpRight
    case slash
    case pencil
    case texture
    case blurOn
    case type
    case circleNumber1
    case undo2
    case redo2

    /// How the library draws the icon.
    enum Style {
        case outline
        case filled
    }

    var style: Style {
        switch self {
        case .blurOn: .filled
        default: .outline
        }
    }

    /// The square the library's coordinates fill: the SVG's viewBox.
    var viewBox: CGRect {
        switch self {
        case .blurOn: CGRect(x: 0, y: -960, width: 960, height: 960)
        default: CGRect(x: 0, y: 0, width: 24, height: 24)
        }
    }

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
        case .texture:
            // Tabler texture
            [.path("M6 3l-3 3"), .path("M21 18l-3 3"), .path("M11 3l-8 8"), .path("M16 3l-13 13"), .path("M21 3l-18 18"), .path("M21 8l-13 13"), .path("M21 13l-8 8")]
        case .blurOn:
            // Material Symbols blur_on
            [
                .path("M120-380q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-160q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm120 340q-17 0-28.5-11.5T200-240q0-17 11.5-28.5T240-280q17 0 28.5 11.5T280-240q0 17-11.5 28.5T240-200Zm0-160q-17 0-28.5-11.5T200-400q0-17 11.5-28.5T240-440q17 0 28.5 11.5T280-400q0 17-11.5 28.5T240-360Zm0-160q-17 0-28.5-11.5T200-560q0-17 11.5-28.5T240-600q17 0 28.5 11.5T280-560q0 17-11.5 28.5T240-520Zm0-160q-17 0-28.5-11.5T200-720q0-17 11.5-28.5T240-760q17 0 28.5 11.5T280-720q0 17-11.5 28.5T240-680Zm160 340q-25 0-42.5-17.5T340-400q0-25 17.5-42.5T400-460q25 0 42.5 17.5T460-400q0 25-17.5 42.5T400-340Zm0-160q-25 0-42.5-17.5T340-560q0-25 17.5-42.5T400-620q25 0 42.5 17.5T460-560q0 25-17.5 42.5T400-500Zm0 300q-17 0-28.5-11.5T360-240q0-17 11.5-28.5T400-280q17 0 28.5 11.5T440-240q0 17-11.5 28.5T400-200Zm0-480q-17 0-28.5-11.5T360-720q0-17 11.5-28.5T400-760q17 0 28.5 11.5T440-720q0 17-11.5 28.5T400-680Zm0 580q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-720q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm160 480q-25 0-42.5-17.5T500-400q0-25 17.5-42.5T560-460q25 0 42.5 17.5T620-400q0 25-17.5 42.5T560-340Zm0-160q-25 0-42.5-17.5T500-560q0-25 17.5-42.5T560-620q25 0 42.5 17.5T620-560q0 25-17.5 42.5T560-500Zm0 300q-17 0-28.5-11.5T520-240q0-17 11.5-28.5T560-280q17 0 28.5 11.5T600-240q0 17-11.5 28.5T560-200Zm0-480q-17 0-28.5-11.5T520-720q0-17 11.5-28.5T560-760q17 0 28.5 11.5T600-720q0 17-11.5 28.5T560-680Zm0 580q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-720q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm160 620q-17 0-28.5-11.5T680-240q0-17 11.5-28.5T720-280q17 0 28.5 11.5T760-240q0 17-11.5 28.5T720-200Zm0-160q-17 0-28.5-11.5T680-400q0-17 11.5-28.5T720-440q17 0 28.5 11.5T760-400q0 17-11.5 28.5T720-360Zm0-160q-17 0-28.5-11.5T680-560q0-17 11.5-28.5T720-600q17 0 28.5 11.5T760-560q0 17-11.5 28.5T720-520Zm0-160q-17 0-28.5-11.5T680-720q0-17 11.5-28.5T720-760q17 0 28.5 11.5T760-720q0 17-11.5 28.5T720-680Zm120 300q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Zm0-160q-8 0-14-6t-6-14q0-8 6-14t14-6q8 0 14 6t6 14q0 8-6 14t-14 6Z"),
            ]
        case .type:
            // Lucide type: its polyline and two lines, as path data (the polyline's points 4 7, 4 4, 20 4, 20 7;
            // the lines 9 20 to 15 20 and 12 4 to 12 20).
            [.path("M4 7V4h16v3"), .path("M9 20h6"), .path("M12 4v16")]
        case .circleNumber1:
            // Tabler circle-number-1
            [.path("M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0"), .path("M10 10l2 -2v8")]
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

/// A library icon as a shape that fills its rect: the library's grid scaled to the rect, an outline's stroke scaled with
/// it, so the icon looks the same at every size.
struct LibraryIconShape: Shape {
    static let strokeWidth: CGFloat = 2

    let icon: LibraryIcon

    func path(in rect: CGRect) -> Path {
        let grid = icon.viewBox
        let scale = min(rect.width, rect.height) / grid.width
        var transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -grid.minX, y: -grid.minY)
        guard let placed = icon.cgPath.copy(using: &transform) else { return Path() }
        switch icon.style {
        case .outline:
            return Path(placed.copy(
                strokingWithWidth: Self.strokeWidth * scale, lineCap: .round, lineJoin: .round, miterLimit: 10
            ))
        case .filled:
            return Path(placed)
        }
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
