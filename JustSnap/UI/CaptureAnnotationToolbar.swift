import SwiftUI
import JustSnapCapture
import JustSnapCaptureUI

/// What the capture toolbar's annotation group shows and what it sends on (capture-annotation::REQ-001): the
/// selected tool, colour and width, and whether Undo and Redo have anything to do. The capture module owns the
/// annotations; this is the toolbar's view of them, kept across selections within a capture and reset for the
/// next capture.
@MainActor
public final class CaptureAnnotationToolbarState: ObservableObject {
    @Published public private(set) var settings = CaptureAnnotationSettings()
    @Published public var history = CaptureAnnotationHistory()

    /// Tells the capture the tool, colour or width the user chose.
    public var onSettingsChange: (CaptureAnnotationSettings) -> Void = { _ in }
    public var onUndo: () -> Void = {}
    public var onRedo: () -> Void = {}

    public init() {}

    /// Selects a tool; choosing the selected tool again deselects it, so one tool at most is selected
    /// (capture-annotation::REQ-001/AC-03).
    public func toggle(_ tool: CaptureAnnotationTool) {
        update { $0.tool = $0.tool == tool ? nil : tool }
    }

    public func choose(_ color: CaptureAnnotationColor) {
        update { $0.color = color }
    }

    public func setWidth(_ width: Int) {
        update { $0.width = CaptureAnnotationStyle(width: width).width }
    }

    /// Back to what a capture starts with: no tool, the default colour and width, nothing to undo.
    public func reset() {
        settings = CaptureAnnotationSettings()
        history = CaptureAnnotationHistory()
    }

    private func update(_ change: (inout CaptureAnnotationSettings) -> Void) {
        var next = settings
        change(&next)
        guard next != settings else { return }
        settings = next
        onSettingsChange(next)
    }
}

/// One control of the annotation group, or a divider between its parts.
public enum CaptureAnnotationToolbarItem: Hashable, Sendable {
    case tool(CaptureAnnotationTool)
    case color(CaptureAnnotationColor)
    case strokeWidth
    case undo
    case redo
    case divider

    /// The group left to right: the tools, a divider, the colours, the stroke width, a divider, Undo and Redo
    /// (capture-annotation::REQ-001/AC-01). The view draws exactly this list.
    public static var group: [CaptureAnnotationToolbarItem] {
        CaptureAnnotationTool.allCases.map(Self.tool) + [.divider]
            + CaptureAnnotationColor.allCases.map(Self.color) + [.strokeWidth, .divider, .undo, .redo]
    }

    /// The control's tooltip and accessibility label; a divider has none.
    @MainActor public var label: String? {
        switch self {
        case let .tool(tool): tool.title
        case let .color(color): color.title
        case .strokeWidth: JustSnapStrings.annotationStrokeWidth
        case .undo: JustSnapStrings.annotationUndo
        case .redo: JustSnapStrings.annotationRedo
        case .divider: nil
        }
    }
}

/// The group's fixed dimensions, which the native tests count positions from.
public enum CaptureAnnotationToolbarMetrics {
    /// The width of one colour swatch's press area, which is also the ring that marks the chosen one.
    public static let swatchWidth: CGFloat = 15
    public static let swatchDiameter: CGFloat = 11
    public static let sliderWidth: CGFloat = 56
    /// The icons are drawn on their library's 24 unit grid at this size, which makes their strokes and
    /// shapes about as big as the symbols beside them.
    public static let iconSize: CGFloat = 16

    public static func width(of item: CaptureAnnotationToolbarItem) -> CGFloat {
        switch item {
        case .tool, .undo, .redo: JustSnapUIConstants.toolbarControlHeight
        case .color: swatchWidth
        case .strokeWidth: sliderWidth
        case .divider: 1
        }
    }

    /// The group's width: its controls and dividers with the toolbar's gap between them.
    public static func width(of items: [CaptureAnnotationToolbarItem] = CaptureAnnotationToolbarItem.group) -> CGFloat {
        items.map(width(of:)).reduce(0, +) + CGFloat(items.count - 1) * JustSnapUIConstants.toolbarControlGap
    }
}

/// The annotation tools, colours, stroke width, Undo and Redo (capture-annotation::REQ-001/AC-01).
struct CaptureAnnotationControls: View {
    @ObservedObject var state: CaptureAnnotationToolbarState

    var body: some View {
        HStack(spacing: JustSnapUIConstants.toolbarControlGap) {
            ForEach(Array(CaptureAnnotationToolbarItem.group.enumerated()), id: \.offset) { _, item in
                control(item)
            }
        }
    }

    @ViewBuilder
    private func control(_ item: CaptureAnnotationToolbarItem) -> some View {
        // Every control's tooltip and accessibility label is the list's own.
        let label = item.label ?? ""
        switch item {
        case let .tool(tool):
            CaptureToolbarIconButton(
                label: label,
                isEnabled: true,
                isSelected: state.settings.tool == tool,
                iconSize: CaptureAnnotationToolbarMetrics.iconSize,
                action: { state.toggle(tool) }
            ) {
                LibraryIconView(icon: tool.icon, size: CaptureAnnotationToolbarMetrics.iconSize)
            }
        case let .color(color):
            CaptureAnnotationSwatch(
                color: color,
                label: label,
                isSelected: state.settings.color == color,
                action: { state.choose(color) }
            )
        case .strokeWidth:
            Slider(
                value: Binding(
                    get: { Double(state.settings.width) },
                    set: { state.setWidth(Int($0.rounded())) }
                ),
                in: Double(CaptureAnnotationStyle.widthRange.lowerBound)...Double(CaptureAnnotationStyle.widthRange.upperBound),
                step: 1
            )
            .controlSize(.mini)
            .frame(width: CaptureAnnotationToolbarMetrics.sliderWidth)
            .help(label)
            .accessibilityLabel(label)
            .accessibilityValue(String(state.settings.width))
        case .undo:
            CaptureToolbarIconButton(
                label: label,
                isEnabled: state.history.canUndo,
                iconSize: CaptureAnnotationToolbarMetrics.iconSize,
                action: state.onUndo
            ) {
                LibraryIconView(icon: .undo2, size: CaptureAnnotationToolbarMetrics.iconSize)
            }
        case .redo:
            CaptureToolbarIconButton(
                label: label,
                isEnabled: state.history.canRedo,
                iconSize: CaptureAnnotationToolbarMetrics.iconSize,
                action: state.onRedo
            ) {
                LibraryIconView(icon: .redo2, size: CaptureAnnotationToolbarMetrics.iconSize)
            }
        case .divider:
            Divider().frame(height: 19)
        }
    }
}

/// One colour: its fill, and a ring inside its own box when it is the chosen one.
private struct CaptureAnnotationSwatch: View {
    let color: CaptureAnnotationColor
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color.swatchColor)
                .overlay { Circle().strokeBorder(JustSnapTheme.border, lineWidth: 1) }
                .frame(
                    width: CaptureAnnotationToolbarMetrics.swatchDiameter,
                    height: CaptureAnnotationToolbarMetrics.swatchDiameter
                )
                .overlay {
                    // The ring is as wide as the swatch's own box, so it never reaches its neighbour's.
                    if isSelected {
                        Circle()
                            .strokeBorder(JustSnapTheme.accent, lineWidth: 1.5)
                            .frame(
                                width: CaptureAnnotationToolbarMetrics.swatchWidth,
                                height: CaptureAnnotationToolbarMetrics.swatchWidth
                            )
                    }
                }
                .frame(
                    width: CaptureAnnotationToolbarMetrics.swatchWidth,
                    height: JustSnapUIConstants.toolbarControlHeight
                )
                .contentShape(Rectangle())
        }
        // Hover and press show the toolbar's colours over the whole box, as on every other toolbar button.
        .buttonStyle(CaptureToolbarButtonStyle(kind: .icon))
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension CaptureAnnotationTool {
    var title: String {
        switch self {
        case .rectangle: JustSnapStrings.annotationRectangle
        case .ellipse: JustSnapStrings.annotationEllipse
        case .arrow: JustSnapStrings.annotationArrow
        case .line: JustSnapStrings.annotationLine
        case .pen: JustSnapStrings.annotationPen
        case .mosaic: JustSnapStrings.annotationMosaic
        case .blur: JustSnapStrings.annotationBlur
        case .text: JustSnapStrings.annotationText
        case .number: JustSnapStrings.annotationNumber
        }
    }

    var icon: LibraryIcon {
        switch self {
        case .rectangle: .rectangleHorizontal
        case .ellipse: .circle
        case .arrow: .arrowUpRight
        case .line: .slash
        case .pen: .pencil
        case .mosaic: .texture
        case .blur: .blurOn
        case .text: .type
        case .number: .circleNumber1
        }
    }
}

extension CaptureAnnotationColor {
    var title: String {
        switch self {
        case .red: JustSnapStrings.annotationColorRed
        case .orange: JustSnapStrings.annotationColorOrange
        case .green: JustSnapStrings.annotationColorGreen
        case .blue: JustSnapStrings.annotationColorBlue
        case .purple: JustSnapStrings.annotationColorPurple
        case .black: JustSnapStrings.annotationColorBlack
        case .white: JustSnapStrings.annotationColorWhite
        }
    }

    /// The colour the annotation is drawn in, which is the swatch's fill in either appearance.
    var swatchColor: Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
