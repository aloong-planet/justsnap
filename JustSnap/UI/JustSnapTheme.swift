import SwiftUI

enum JustSnapTheme {
    static let window = Color(nsColor: .windowBackgroundColor)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let subtleSurface = Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
        .opacity(0.35)
    static let border = Color(nsColor: .separatorColor)
    static let shadow = Color(nsColor: .shadowColor)
    static let primaryText = Color(nsColor: .labelColor)
    static let secondaryText = Color(nsColor: .secondaryLabelColor)
    static let tertiaryText = Color(nsColor: .tertiaryLabelColor)
    static let accent = Color.accentColor
    // History rows reproduce the approved surface palette, not macOS accent
    // or inactive-selection colors. Keep both appearance values explicit.
    static let historySurface = historyColor(light: 0xFFFFFF, dark: 0x2B2F36)
    static let historyHover = historyColor(light: 0xE8ECF1, dark: 0x343A43)
    static let historySelected = historyColor(light: 0xDCE6F5, dark: 0x314361)
    static let historyTitle = historyColor(light: 0x202329, dark: 0xF2F3F5)
    static let historySummary = historyColor(light: 0x646B75, dark: 0xB4BAC3)
    static let historyDate = historyColor(light: 0x8A929D, dark: 0x858D98)
    static let historyType = historyColor(light: 0x1553B2, dark: 0x9BC0FF)
    static let historySucceeded = historyColor(light: 0x20835B, dark: 0x62C596)
    static let historyCanceled = historyColor(light: 0xA96609, dark: 0xEFB45F)
    static let historyFailed = historyColor(light: 0xC34242, dark: 0xFF8080)
    static let historyDivider = historyColor(light: 0x383F49, dark: 0xE5E9F0, lightAlpha: 0.15, darkAlpha: 0.13)
    static let historyImageBorder = historyColor(light: 0x383F49, dark: 0xE5E9F0, lightAlpha: 0.27, darkAlpha: 0.24)
    static let success = Color(nsColor: .systemGreen)
    static let warning = Color(nsColor: .systemOrange)
    static let destructive = Color(nsColor: .systemRed)
    static let onAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .white : .white
    })
    static let accentSoft = tint(.controlAccentColor, light: 0.09, dark: 0.18)
    // Hover and press of the result box's buttons and the language list's rows: the label colour laid over the
    // control, so the state reads on any surface, in both appearances.
    static let controlHover = tint(.labelColor, light: 0.1, dark: 0.16)
    static let controlPressed = tint(.labelColor, light: 0.16, dark: 0.24)
    // Provider identity tiles use the approved prototype palette, independent
    // of the user's action accent. Both foreground and surface follow appearance.
    static let providerMarkForeground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 133 / 255, green: 141 / 255, blue: 152 / 255, alpha: 1)
            : NSColor(srgbRed: 138 / 255, green: 146 / 255, blue: 157 / 255, alpha: 1)
    })
    static let providerMarkBackground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 40 / 255, green: 62 / 255, blue: 96 / 255, alpha: 1)
            : NSColor(srgbRed: 230 / 255, green: 239 / 255, blue: 255 / 255, alpha: 1)
    })
    static let warningSoft = tint(.systemOrange, light: 0.09, dark: 0.15)
    static let successSoft = tint(.systemGreen, light: 0.09, dark: 0.15)
    static let destructiveHover = tint(.systemRed, light: 0.1, dark: 0.15)
    static let destructivePressed = tint(.systemRed, light: 0.18, dark: 0.24)

    private static func tint(_ color: NSColor, light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            color.withAlphaComponent(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    private static func historyColor(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }
}

struct HistoryImageButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ImageSurface(configuration: configuration)
    }

    private struct ImageSurface: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background(isHovered || configuration.isPressed ? JustSnapTheme.historyHover : JustSnapTheme.subtleSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isHovered ? JustSnapTheme.historyDate : JustSnapTheme.historyImageBorder, lineWidth: 1)
                }
                .onHover { isHovered = $0 }
        }
    }
}

struct HistoryRecordSurface: ViewModifier {
    let isSelected: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? JustSnapTheme.historySelected
                        : isHovered ? JustSnapTheme.historyHover : JustSnapTheme.historySurface,
                        in: RoundedRectangle(cornerRadius: 9, style: .circular))
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .circular))
            .onHover { isHovered = $0 }
    }
}

struct HistoryTypeButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, isSelected: isSelected)
    }

    private struct Label: View {
        let configuration: Configuration
        let isSelected: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 9)
                .frame(minWidth: 54)
                .frame(height: 28)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isSelected ? JustSnapTheme.primaryText : JustSnapTheme.secondaryText)
                .background(background, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(JustSnapTheme.border)
                    }
                }
                .shadow(color: isSelected ? JustSnapTheme.shadow.opacity(0.12) : .clear, radius: 1, y: 1)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }

        private var background: Color {
            if isSelected { return JustSnapTheme.surface }
            return isHovered || configuration.isPressed ? JustSnapTheme.subtleSurface : .clear
        }
    }
}

/// The capture toolbar's palette, from the approved prototype. The toolbar floats over a screen dimmed with 48%
/// black, so its surface is opaque: a material would take on the dimmed screen's grey.
enum CaptureToolbarTheme {
    static let lightSurface: UInt32 = 0xFCFCFD
    static let darkSurface: UInt32 = 0x41454D
    static let surface = color(light: lightSurface, dark: darkSurface)
    static let outline = color(light: 0x161C26, lightAlpha: 0.14, dark: 0xFFFFFF, darkAlpha: 0.2)
    static let ink = color(light: 0x262B33, dark: 0xF4F5F7)
    static let secondaryInk = color(light: 0x565E6A, dark: 0xC9CED6)
    static let disabledInk = color(light: 0xA7AEB8, dark: 0x838A95)
    static let separator = color(light: 0x1E2632, lightAlpha: 0.14, dark: 0xFFFFFF, darkAlpha: 0.17)
    static let hover = color(light: 0x263040, lightAlpha: 0.12, dark: 0xFFFFFF, darkAlpha: 0.17)
    static let pressed = color(light: 0x263040, lightAlpha: 0.2, dark: 0xFFFFFF, darkAlpha: 0.26)
    static let swatchLine = color(light: 0x161C26, lightAlpha: 0.2, dark: 0xFFFFFF, darkAlpha: 0.3)

    // The colours below follow the system accent colour.

    /// The selected tool or width, and the operation whose result box is showing.
    static let selected = accented { accent, _ in (accent, 1) }
    static let onSelected = accented { accent, _ in (CaptureToolbarAccent.content(on: accent), 1) }
    static let onSelectedLine = accented { accent, _ in (CaptureToolbarAccent.content(on: accent), 0.34) }
    static let onSelectedHover = accented { accent, _ in (CaptureToolbarAccent.content(on: accent), 0.18) }
    /// The ring of the chosen colour.
    static let ring = accented { accent, isDark in (CaptureToolbarAccent.ring(accent, isDark: isDark), 1) }
    // Extract and Translate: a pale accent surface that deepens under the pointer.
    static let operationInk = accented { accent, isDark in (CaptureToolbarAccent.operationInk(accent, isDark: isDark), 1) }
    static let operationSurface = accented { accent, isDark in (accent, CaptureToolbarAccent.operationSurfaceAlpha(isDark: isDark)) }
    static let operationHover = accented { accent, isDark in
        isDark ? (CaptureToolbarAccent.lifted(accent), 0.2) : (accent, 0.13)
    }
    static let operationPressed = accented { accent, isDark in
        isDark ? (CaptureToolbarAccent.lifted(accent), 0.4) : (accent, 0.24)
    }

    private static func color(light: UInt32, lightAlpha: CGFloat = 1, dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return ToolbarRGB(hex: isDark ? dark : light).nsColor(alpha: isDark ? darkAlpha : lightAlpha)
        })
    }

    private static func accented(_ resolve: @escaping @Sendable (ToolbarRGB, Bool) -> (ToolbarRGB, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            var accent = ToolbarRGB(hex: 0x007AFF)
            appearance.performAsCurrentDrawingAppearance {
                if let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) {
                    accent = ToolbarRGB(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
                }
            }
            let (color, alpha) = resolve(accent, appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
            return color.nsColor(alpha: alpha)
        })
    }
}

/// How the toolbar's accented colours stay readable whatever accent colour the user chose in System Settings:
/// yellow takes neither white content nor its own colour as text.
enum CaptureToolbarAccent {
    private static let white = ToolbarRGB(hex: 0xFFFFFF)
    private static let black = ToolbarRGB(hex: 0x000000)

    static func operationSurfaceAlpha(isDark: Bool) -> CGFloat { isDark ? 0.26 : 0.11 }

    /// Text and icons on a control filled with the accent: white, or the dark ink where the accent is too light.
    static func content(on accent: ToolbarRGB) -> ToolbarRGB {
        white.contrast(with: accent) >= 3 ? white : ToolbarRGB(hex: 0x262B33)
    }

    /// The accent for small marks and overlays on the dark surface.
    static func lifted(_ accent: ToolbarRGB) -> ToolbarRGB { accent.mixed(with: white, 1 / 3) }

    /// The label and icon of Extract and Translate: white on the dark surface; on the light one the accent,
    /// darkened until it reads on the pale accent surface with enough left for the deeper hover.
    static func operationInk(_ accent: ToolbarRGB, isDark: Bool) -> ToolbarRGB {
        guard !isDark else { return white }
        let background = ToolbarRGB(hex: CaptureToolbarTheme.lightSurface)
            .mixed(with: accent, operationSurfaceAlpha(isDark: false))
        return darkened(accent, against: background, contrast: 5.3)
    }

    static func ring(_ accent: ToolbarRGB, isDark: Bool) -> ToolbarRGB {
        isDark ? lifted(accent)
            : darkened(accent, against: ToolbarRGB(hex: CaptureToolbarTheme.lightSurface), contrast: 3)
    }

    /// The accent, or the least darker shade of it that reaches the contrast.
    private static func darkened(_ accent: ToolbarRGB, against background: ToolbarRGB, contrast: CGFloat) -> ToolbarRGB {
        let shades = stride(from: 0, through: 1, by: 0.02).lazy.map { accent.mixed(with: black, $0) }
        return shades.first { $0.contrast(with: background) >= contrast } ?? black
    }
}

/// An opaque sRGB colour, for mixing colours and measuring their contrast.
struct ToolbarRGB: Equatable, Sendable {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat

    init(red: CGFloat, green: CGFloat, blue: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255)
    }

    func mixed(with other: ToolbarRGB, _ amount: CGFloat) -> ToolbarRGB {
        func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * amount }
        return ToolbarRGB(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }

    /// The WCAG contrast ratio, from 1 to 21.
    func contrast(with other: ToolbarRGB) -> CGFloat {
        (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
    }

    func nsColor(alpha: CGFloat) -> NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }

    private var luminance: CGFloat {
        func linear(_ value: CGFloat) -> CGFloat { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// What a capture toolbar button is drawn on: its colour at rest, and what the pointer and a press lay over it.
/// The whole box takes the press.
struct CaptureToolbarButtonStyle: ButtonStyle {
    var rest = Color.clear
    var hover = CaptureToolbarTheme.hover
    var pressed = CaptureToolbarTheme.pressed
    /// Zero for a part of a control that draws its own surface and corners.
    var cornerRadius = CaptureToolbarMetrics.controlCornerRadius

    /// A selected control looks the same under the pointer, so hovering never reads as another state.
    static let selected = CaptureToolbarButtonStyle(rest: CaptureToolbarTheme.selected, hover: .clear, pressed: .clear)
    /// The button whose menu is open.
    static let open = CaptureToolbarButtonStyle(rest: CaptureToolbarTheme.pressed, hover: .clear, pressed: .clear)

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, style: self)
    }

    private struct StyledLabel: View {
        let configuration: Configuration
        let style: CaptureToolbarButtonStyle
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
            configuration.label
                .background {
                    ZStack {
                        style.rest
                        if isEnabled, configuration.isPressed {
                            style.pressed
                        } else if isEnabled, isHovered {
                            style.hover
                        }
                    }
                    .clipShape(shape)
                }
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}

extension View {
    /// The bar the toolbar's controls sit in, which its menus share.
    func captureToolbarSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: CaptureToolbarMetrics.cornerRadius, style: .continuous)
        return padding(CaptureToolbarMetrics.padding)
            .background(CaptureToolbarTheme.surface)
            .clipShape(shape)
            .overlay { shape.strokeBorder(CaptureToolbarTheme.outline, lineWidth: 1) }
            .fixedSize()
    }
}

/// The result box's buttons: icon buttons have no background until hovered; the others sit on the surface.
/// Hover and press lay the hover colours over either, and the whole rounded box takes the press.
struct CaptureResultBoxButtonStyle: ButtonStyle {
    enum Kind {
        case icon
        case field
    }

    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, kind: kind)
    }

    private struct StyledLabel: View {
        let configuration: Configuration
        let kind: Kind
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(
                cornerRadius: JustSnapUIConstants.compactCornerRadius,
                style: .continuous
            )
            configuration.label
                .background { background.clipShape(shape) }
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }

        @ViewBuilder private var background: some View {
            ZStack {
                if case .field = kind { JustSnapTheme.surface }
                if isEnabled, configuration.isPressed {
                    JustSnapTheme.controlPressed
                } else if isEnabled, isHovered {
                    JustSnapTheme.controlHover
                }
            }
        }
    }
}

struct SetupActionButtonStyle: ButtonStyle {
    var isDestructive = false
    var horizontalPadding: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, isDestructive: isDestructive, horizontalPadding: horizontalPadding)
    }

    private struct StyledLabel: View {
        let configuration: Configuration
        let isDestructive: Bool
        let horizontalPadding: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, isDestructive ? 8 : horizontalPadding)
                .frame(height: isDestructive ? 28 : 32)
                .foregroundStyle(isDestructive ? JustSnapTheme.destructive : JustSnapTheme.primaryText)
                .background(background, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    if !isDestructive {
                        RoundedRectangle(cornerRadius: 6).stroke(JustSnapTheme.border)
                    }
                }
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.5)
                .onHover { isHovered = $0 }
        }

        private var background: Color {
            if isEnabled && (isHovered || configuration.isPressed) {
                return isDestructive ? (configuration.isPressed ? JustSnapTheme.destructivePressed : JustSnapTheme.destructiveHover)
                    : JustSnapTheme.subtleSurface
            }
            return isDestructive ? .clear : JustSnapTheme.surface
        }
    }
}
