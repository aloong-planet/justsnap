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
    /// The button that shows the colour in use and opens the menu of the colours.
    case color
    /// The button that shows the stroke width in use and opens the menu of the widths.
    case strokeWidth
    case undo
    case redo
    case divider

    /// The group left to right: the tools, a divider, the colour, the stroke width, a divider, Undo and Redo
    /// (capture-annotation::REQ-001/AC-01). The view draws exactly this list.
    public static var group: [CaptureAnnotationToolbarItem] {
        CaptureAnnotationTool.allCases.map(Self.tool) + [.divider, .color, .strokeWidth, .divider, .undo, .redo]
    }

    /// The control's tooltip and accessibility label, with the colour or width in use; a divider has none.
    @MainActor func label(for settings: CaptureAnnotationSettings) -> String? {
        switch self {
        case let .tool(tool): tool.title
        case .color: JustSnapStrings.annotationColor(settings.color.title)
        case .strokeWidth: JustSnapStrings.annotationStrokeWidth(settings.width)
        case .undo: JustSnapStrings.annotationUndo
        case .redo: JustSnapStrings.annotationRedo
        case .divider: nil
        }
    }
}

/// The group's fixed dimensions, which the native tests count positions from.
public enum CaptureAnnotationToolbarMetrics {
    /// The width of one colour's press area in its menu, which is also the ring that marks the chosen one.
    public static let swatchWidth: CGFloat = 24
    public static let swatchDiameter: CGFloat = 16
    /// The icons are drawn on their library's 24 unit grid at this size, which makes their strokes and
    /// shapes about as big as the symbols beside them.
    public static let iconSize: CGFloat = 16

    public static func width(of item: CaptureAnnotationToolbarItem) -> CGFloat {
        switch item {
        case .tool, .undo, .redo: CaptureToolbarMetrics.controlHeight
        case .color, .strokeWidth: CaptureToolbarMetrics.menuButtonWidth
        case .divider: CaptureToolbarMetrics.separatorWidth
        }
    }

    /// The group's width: its controls and dividers with the toolbar's gap between them.
    public static func width(of items: [CaptureAnnotationToolbarItem] = CaptureAnnotationToolbarItem.group) -> CGFloat {
        items.map(width(of:)).reduce(0, +) + CGFloat(items.count - 1) * CaptureToolbarMetrics.controlGap
    }
}

/// The annotation tools, the colour, the stroke width, Undo and Redo (capture-annotation::REQ-001/AC-01).
struct CaptureAnnotationControls: View {
    @ObservedObject var state: CaptureAnnotationToolbarState
    /// The item whose menu is open: one at most.
    @State private var openMenu: CaptureAnnotationToolbarItem?

    var body: some View {
        HStack(spacing: CaptureToolbarMetrics.controlGap) {
            ForEach(Array(CaptureAnnotationToolbarItem.group.enumerated()), id: \.offset) { _, item in
                control(item)
            }
        }
    }

    @ViewBuilder
    private func control(_ item: CaptureAnnotationToolbarItem) -> some View {
        // Every control's tooltip and accessibility label is the list's own.
        let label = item.label(for: state.settings) ?? ""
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
        case .color:
            CaptureToolbarMenuButton(label: label, isPresented: isOpen(item)) {
                CaptureAnnotationDot(color: state.settings.color)
            } menu: {
                CaptureAnnotationColorMenu(selected: state.settings.color) { color in
                    state.choose(color)
                    openMenu = nil
                }
            }
        case .strokeWidth:
            CaptureToolbarMenuButton(label: label, isPresented: isOpen(item)) {
                CaptureAnnotationStroke(width: state.settings.width)
            } menu: {
                CaptureAnnotationWidthMenu(selected: state.settings.width) { width in
                    state.setWidth(width)
                    openMenu = nil
                }
            }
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
            CaptureToolbarSeparator()
        }
    }

    private func isOpen(_ item: CaptureAnnotationToolbarItem) -> Binding<Bool> {
        Binding(
            get: { openMenu == item },
            set: { isOpen in
                if isOpen {
                    openMenu = item
                } else if openMenu == item {
                    openMenu = nil
                }
            }
        )
    }
}

/// A toolbar button that shows a value in use and a chevron, and opens the menu of the values.
private struct CaptureToolbarMenuButton<Value: View, Menu: View>: View {
    let label: String
    @Binding var isPresented: Bool
    @ViewBuilder let value: () -> Value
    @ViewBuilder let menu: () -> Menu

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 5) {
                value()
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(CaptureToolbarTheme.secondaryInk)
            }
            .frame(width: CaptureToolbarMetrics.menuButtonWidth, height: CaptureToolbarMetrics.controlHeight)
        }
        .buttonStyle(isPresented ? .open : CaptureToolbarButtonStyle())
        .help(label)
        .accessibilityLabel(label)
        .captureToolbarMenu(isPresented: $isPresented, content: menu)
    }
}

/// The seven colours side by side, the one in use ringed (capture-annotation::REQ-001/AC-04).
struct CaptureAnnotationColorMenu: View {
    let selected: CaptureAnnotationColor
    let onChoose: (CaptureAnnotationColor) -> Void

    var body: some View {
        HStack(spacing: CaptureToolbarMetrics.controlGap) {
            ForEach(CaptureAnnotationColor.allCases, id: \.self) { color in
                Button { onChoose(color) } label: {
                    CaptureAnnotationDot(color: color)
                        .frame(
                            width: CaptureAnnotationToolbarMetrics.swatchWidth,
                            height: CaptureToolbarMetrics.controlHeight
                        )
                        .overlay {
                            // The ring is as wide as the colour's own box, so it never reaches its neighbour's.
                            if color == selected {
                                Circle()
                                    .strokeBorder(CaptureToolbarTheme.ring, lineWidth: 1.5)
                                    .frame(
                                        width: CaptureAnnotationToolbarMetrics.swatchWidth,
                                        height: CaptureAnnotationToolbarMetrics.swatchWidth
                                    )
                            }
                        }
                }
                .buttonStyle(CaptureToolbarButtonStyle())
                .help(color.title)
                .accessibilityLabel(color.title)
                .accessibilityAddTraits(color == selected ? .isSelected : [])
            }
        }
        .captureToolbarSurface()
    }
}

/// The stroke widths side by side, each a line of its own thickness (capture-annotation::REQ-001/AC-04).
struct CaptureAnnotationWidthMenu: View {
    let selected: Int
    let onChoose: (Int) -> Void

    var body: some View {
        HStack(spacing: CaptureToolbarMetrics.controlGap) {
            ForEach(Array(CaptureAnnotationStyle.widthRange), id: \.self) { width in
                CaptureToolbarIconButton(
                    label: JustSnapStrings.annotationStrokeWidth(width),
                    isEnabled: true,
                    isSelected: width == selected,
                    iconSize: CaptureAnnotationToolbarMetrics.iconSize,
                    action: { onChoose(width) }
                ) {
                    CaptureAnnotationStroke(width: width)
                }
            }
        }
        .captureToolbarSurface()
    }
}

/// A colour as the toolbar shows it: its fill, with a thin line that keeps white and black apart from the surface.
private struct CaptureAnnotationDot: View {
    let color: CaptureAnnotationColor

    var body: some View {
        Circle()
            .fill(color.swatchColor)
            .overlay { Circle().strokeBorder(CaptureToolbarTheme.swatchLine, lineWidth: 1) }
            .frame(
                width: CaptureAnnotationToolbarMetrics.swatchDiameter,
                height: CaptureAnnotationToolbarMetrics.swatchDiameter
            )
    }
}

/// A stroke width as the toolbar shows it: a line as thick as the strokes it draws.
private struct CaptureAnnotationStroke: View {
    let width: Int

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .frame(width: CaptureAnnotationToolbarMetrics.iconSize, height: CGFloat(width))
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
