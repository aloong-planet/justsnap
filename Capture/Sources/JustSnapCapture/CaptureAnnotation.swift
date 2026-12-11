import CoreGraphics

// Annotations drawn over a confirmed selection (capture-annotation spec). They are kept in the overlay's
// points, relative to the display, and are drawn into the PNG that Copy and Save produce; they never
// reach the unannotated Capture.

/// What a drag draws. Only the tools listed here exist; each new tool is one more case.
public enum CaptureAnnotationTool: CaseIterable, Equatable, Sendable {
    case rectangle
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
    }

    /// A shape under this many points on a side is dropped when the pointer is released.
    public static let minimumExtent: CGFloat = 3

    public private(set) var shape: Shape
    public let style: CaptureAnnotationStyle

    /// Starts an annotation at the press point; `extend(to:)` follows the pointer.
    public init(tool: CaptureAnnotationTool, at point: CGPoint, style: CaptureAnnotationStyle) {
        switch tool {
        case .rectangle: shape = .rectangle(start: point, end: point)
        }
        self.style = style
    }

    /// Moves the end of the shape that follows the pointer.
    public mutating func extend(to point: CGPoint) {
        switch shape {
        case let .rectangle(start, _): shape = .rectangle(start: start, end: point)
        }
    }

    /// Whether the shape is big enough to keep once the pointer is released.
    public var hasUsableSize: Bool {
        switch shape {
        case let .rectangle(start, end):
            abs(end.x - start.x) >= Self.minimumExtent && abs(end.y - start.y) >= Self.minimumExtent
        }
    }

    /// The area the drawn annotation can touch, stroke included.
    public var bounds: CGRect {
        let reach = CGFloat(style.width) / 2
        switch shape {
        case let .rectangle(start, end):
            return CGRect(
                x: min(start.x, end.x), y: min(start.y, end.y),
                width: abs(end.x - start.x), height: abs(end.y - start.y)
            ).insetBy(dx: -reach, dy: -reach)
        }
    }
}
