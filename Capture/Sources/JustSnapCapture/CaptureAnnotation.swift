import CoreGraphics
import Foundation

// Annotations drawn over a confirmed selection (capture-annotation spec). They are kept in the overlay's
// points, relative to the display, and are drawn into the PNG that Copy and Save produce; they never
// reach the unannotated Capture.

/// What a drag draws, in the order the toolbar lists the tools. Only the tools listed here exist; each new tool
/// is one more case.
public enum CaptureAnnotationTool: CaseIterable, Equatable, Sendable {
    case rectangle
    case ellipse
    case arrow
    case line
    case pen
    case mosaic
    case blur
    case text
    case number
}

/// The colours the user can choose from, in the order the toolbar lists them.
public enum CaptureAnnotationColor: CaseIterable, Equatable, Sendable {
    case red
    case orange
    case green
    case blue
    case purple
    case black
    case white

    public static let defaultColor = CaptureAnnotationColor.red

    /// The colour as 0xRRGGBB in sRGB.
    public var hex: UInt32 {
        switch self {
        case .red: 0xE23B3B
        case .orange: 0xF59E0B
        case .green: 0x22C55E
        case .blue: 0x2D84C4
        case .purple: 0x7C3AED
        case .black: 0x111111
        case .white: 0xFFFFFF
        }
    }

    var cgColor: CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// How the next annotation is drawn: a colour and a whole stroke width in points.
public struct CaptureAnnotationStyle: Equatable, Sendable {
    public static let widthRange = 1...6
    public static let defaultWidth = 2

    public let color: CaptureAnnotationColor
    public let width: Int

    /// A width outside `widthRange` is brought into it.
    public init(color: CaptureAnnotationColor = .defaultColor, width: Int = defaultWidth) {
        self.color = color
        self.width = min(max(width, Self.widthRange.lowerBound), Self.widthRange.upperBound)
    }
}

/// What the capture is set to draw with: the tool, if one is selected, and the style it uses.
public struct CaptureAnnotationSettings: Equatable, Sendable {
    public var tool: CaptureAnnotationTool?
    public var color: CaptureAnnotationColor
    public var width: Int

    /// A capture starts with no tool selected, the default colour and the default stroke width
    /// (capture-annotation::REQ-001/AC-05).
    public init(
        tool: CaptureAnnotationTool? = nil,
        color: CaptureAnnotationColor = .defaultColor,
        width: Int = CaptureAnnotationStyle.defaultWidth
    ) {
        self.tool = tool
        self.color = color
        self.width = width
    }

    public var style: CaptureAnnotationStyle {
        CaptureAnnotationStyle(color: color, width: width)
    }
}

/// One drawn annotation: its geometry in the overlay's points and the style it was drawn with.
public struct CaptureAnnotation: Equatable, Sendable {
    public enum Shape: Equatable, Sendable {
        /// The outline of the box spanned by two corner points.
        case rectangle(start: CGPoint, end: CGPoint)
        /// The ellipse that fills the box spanned by two corner points.
        case ellipse(start: CGPoint, end: CGPoint)
        /// A straight stroke from the press point to the pointer.
        case line(start: CGPoint, end: CGPoint)
        /// A line whose pointer end carries a head of two strokes (`arrowHead`).
        case arrow(start: CGPoint, end: CGPoint)
        /// The pointer's path, one point for each place it was seen to be at.
        case pen(points: [CGPoint])
        /// The box spanned by two corner points, shown as square blocks of the frozen frame's average colours.
        case mosaic(start: CGPoint, end: CGPoint)
        /// The box spanned by two corner points, shown as the frozen frame blurred.
        case blur(start: CGPoint, end: CGPoint)
        /// Typed text, possibly over several lines, whose top-left corner is at `origin`.
        case text(origin: CGPoint, text: String)
        /// A filled circle centred on `center` with its number in it.
        case number(center: CGPoint, number: Int)
    }

    /// A box under this many points on a side, or a line or arrow under this many points long, is dropped when the
    /// pointer is released.
    public static let minimumExtent: CGFloat = 3
    /// How far an arrow's head strokes open from its line.
    public static let arrowHeadAngle = CGFloat.pi / 7

    public private(set) var shape: Shape
    public let style: CaptureAnnotationStyle

    /// Starts an annotation at the press point; `extend(to:)` follows the pointer. `number` is what a Number
    /// annotation shows (`CaptureAnnotationScene.nextNumber`); the other tools ignore it. A Text annotation
    /// starts empty, which is not kept (`hasUsableSize`): the typed text is given by `init(text:at:style:)`.
    public init(tool: CaptureAnnotationTool, at point: CGPoint, style: CaptureAnnotationStyle, number: Int = 1) {
        switch tool {
        case .rectangle: shape = .rectangle(start: point, end: point)
        case .ellipse: shape = .ellipse(start: point, end: point)
        case .arrow: shape = .arrow(start: point, end: point)
        case .line: shape = .line(start: point, end: point)
        case .pen: shape = .pen(points: [point])
        case .mosaic: shape = .mosaic(start: point, end: point)
        case .blur: shape = .blur(start: point, end: point)
        case .text: shape = .text(origin: point, text: "")
        case .number: shape = .number(center: point, number: number)
        }
        self.style = style
    }

    /// The text typed into an input whose top-left corner is at `point` (capture-annotation::REQ-002/AC-05).
    public init(text: String, at point: CGPoint, style: CaptureAnnotationStyle) {
        shape = .text(origin: point, text: text)
        self.style = style
    }

    /// Moves the end of the shape that follows the pointer; a pen stroke takes the point on to its path unless
    /// the pointer has not moved since the last one. A number stays where it was pressed, and so does text.
    public mutating func extend(to point: CGPoint) {
        switch shape {
        case .text, .number: return
        case let .rectangle(start, _): shape = .rectangle(start: start, end: point)
        case let .ellipse(start, _): shape = .ellipse(start: start, end: point)
        case let .arrow(start, _): shape = .arrow(start: start, end: point)
        case let .line(start, _): shape = .line(start: start, end: point)
        case let .mosaic(start, _): shape = .mosaic(start: start, end: point)
        case let .blur(start, _): shape = .blur(start: start, end: point)
        case var .pen(points):
            guard points.last != point else { return }
            points.append(point)
            shape = .pen(points: points)
        }
    }

    /// Whether the annotation shows the frozen frame's pixels, changed, instead of strokes of its own.
    var isPixelEffect: Bool {
        switch shape {
        case .mosaic, .blur: true
        default: false
        }
    }

    /// Whether the annotation is worth keeping once the pointer is released or the text is added
    /// (capture-annotation::REQ-002/AC-06): a box needs 3 points on each side, a line or arrow 3 points of
    /// length, and a pen stroke some movement; text needs something besides spaces and line breaks
    /// (capture-annotation::REQ-002/AC-05), and a number is always kept.
    public var hasUsableSize: Bool {
        switch shape {
        case let .rectangle(start, end), let .ellipse(start, end), let .mosaic(start, end), let .blur(start, end):
            abs(end.x - start.x) >= Self.minimumExtent && abs(end.y - start.y) >= Self.minimumExtent
        case let .line(start, end), let .arrow(start, end):
            hypot(end.x - start.x, end.y - start.y) >= Self.minimumExtent
        case let .pen(points):
            points.count >= 2
        case let .text(_, text):
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .number:
            true
        }
    }

    /// The area the drawn annotation can touch, stroke included. A mosaic or blur has no stroke: it is its box.
    public var bounds: CGRect {
        let reach = CGFloat(style.width) / 2
        let covered: CGRect
        switch shape {
        case let .mosaic(start, end), let .blur(start, end):
            return CGRect.spanned(by: [start, end])
        case let .text(origin, text):
            // The text hangs from its top-left corner, which is at the highest y of its box.
            let size = CaptureAnnotationText.size(of: text, style: style)
            return CGRect(x: origin.x, y: origin.y - size.height, width: size.width, height: size.height)
        case let .number(center, _):
            let radius = Self.numberRadius(width: style.width)
            return CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
        case let .rectangle(start, end), let .ellipse(start, end), let .line(start, end):
            covered = CGRect.spanned(by: [start, end])
        case let .arrow(start, end):
            // The head's strokes reach back past the start of a short line.
            let (first, second) = Self.arrowHead(from: start, to: end, width: style.width)
            covered = CGRect.spanned(by: [start, end, first, second])
        case let .pen(points):
            covered = CGRect.spanned(by: points)
        }
        return covered.insetBy(dx: -reach, dy: -reach)
    }

    /// The radius of a number's circle in points: 10 + width (capture-annotation::REQ-002/AC-04).
    public static func numberRadius(width: Int) -> CGFloat {
        10 + CGFloat(width)
    }

    /// The size of typed text in points: 12 + 2 × width (capture-annotation::REQ-002/AC-05).
    public static func textFontSize(width: Int) -> CGFloat {
        12 + 2 * CGFloat(width)
    }

    /// How long each of an arrow's two head strokes is, in points, for the chosen width.
    public static func arrowHeadLength(width: Int) -> CGFloat {
        8 + 2 * CGFloat(width)
    }

    /// The far ends of an arrow's two head strokes, which both start at the pointer end `tip` of the line from
    /// `start`: each runs back along the line, turned away from it by `arrowHeadAngle`, and is
    /// `arrowHeadLength(width:)` long (capture-annotation::REQ-002/AC-02).
    public static func arrowHead(from start: CGPoint, to tip: CGPoint, width: Int) -> (CGPoint, CGPoint) {
        let direction = atan2(tip.y - start.y, tip.x - start.x)
        let length = arrowHeadLength(width: width)
        func stroke(turnedBy angle: CGFloat) -> CGPoint {
            CGPoint(x: tip.x - length * cos(direction + angle), y: tip.y - length * sin(direction + angle))
        }
        return (stroke(turnedBy: -arrowHeadAngle), stroke(turnedBy: arrowHeadAngle))
    }
}

extension CGRect {
    /// The smallest box that holds every point; an empty list gives the empty box at the origin.
    static func spanned(by points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for point in points.dropFirst() {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
