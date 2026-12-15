import AppKit
import SwiftUI
import JustSnapCore

public struct TargetLanguageOption: Identifiable, Equatable, Sendable {
    public let code: String
    public let name: String

    public var id: String { code }

    /// What the toolbar and the language list show first (v1-core::REQ-013/AC-03).
    public var abbreviation: String { TargetLanguageCatalog.abbreviation(for: code) }

    public init(code: String, name: String) {
        self.code = code
        self.name = name
    }
}

/// What the toolbar shows as operations run, updated in place so an open language list stays open.
@MainActor
public final class CaptureToolbarState: ObservableObject {
    @Published public var targetLanguageCode: String
    /// The operation whose result box is showing.
    @Published public var currentOperation: WorkspaceOperationKind?
    @Published public var isRequestRunning = false
    /// Operations that cannot start now, while a result is unsaved (v1-core::REQ-011/AC-07).
    @Published public var unavailableOperations: Set<WorkspaceOperationKind> = []
    /// Operations a press would start as a new request while no Provider and model are usable
    /// (v1-core::REQ-013/AC-07).
    @Published public var providerRequiredOperations: Set<WorkspaceOperationKind> = []

    public init(targetLanguageCode: String) {
        self.targetLanguageCode = targetLanguageCode
    }

    func isBlocked(_ operation: WorkspaceOperationKind) -> Bool {
        (isRequestRunning && currentOperation != operation)
            || unavailableOperations.contains(operation)
            || providerRequiredOperations.contains(operation)
    }

    /// Why the operation cannot start, when that is the missing Provider or model.
    func providerHint(for operation: WorkspaceOperationKind) -> String? {
        providerRequiredOperations.contains(operation) ? JustSnapStrings.captureProviderRequiredHint : nil
    }
}

/// A transparent AppKit view over a blocked control that shows why it cannot start when the pointer rests on it.
/// AppKit's own tooltip cannot: it opens in a window at level 103 (measured), under the capture toolbar at the
/// screen saver level + 1 and the frozen capture under it, so the hint opens in a panel one level above this
/// view's window. A disabled control is not given a SwiftUI help text either, so the carrier holds the text.
struct ToolTipCarrier: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> ToolTipCarrierView { ToolTipCarrierView() }

    func updateNSView(_ view: ToolTipCarrierView, context: Context) {
        view.text = text
    }
}

final class ToolTipCarrierView: NSView {
    var text = "" {
        didSet { panel?.show(text) }
    }
    private var trackingArea: NSTrackingArea?
    private var panel: PointerHintPanel?
    /// Shows the hint once the pointer has rested. A run-loop timer, not a main-queue block: it also fires
    /// while a test spins the run loop from inside a main-queue block.
    private var restTimer: Timer?
    /// While the hint shows, checks that the toolbar is still on screen. The hint is the toolbar's child window,
    /// so it hides and comes back with the toolbar; a toolbar hidden and shown again (a new capture that fails)
    /// would bring back a hint the pointer has left, with no exit sent while it was hidden. AppKit posts nothing
    /// when a window is ordered out (no occlusion change reached an observer, measured), so the check polls.
    private var visibilityTimer: Timer?

    /// The control above takes every press; the carrier only answers the pointer's rest.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        restTimer?.invalidate()
        let timer = Timer(timeInterval: Self.restDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.showHint() }
        }
        RunLoop.main.add(timer, forMode: .common)
        restTimer = timer
    }

    override func mouseExited(with event: NSEvent) {
        hideHint()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { hideHint() }
    }

    /// How long the pointer rests before the hint shows: the user's AppKit tooltip delay, one second by default.
    private static var restDelay: TimeInterval {
        let milliseconds = UserDefaults.standard.object(forKey: "NSInitialToolTipDelay") as? Double ?? 1000
        return milliseconds / 1000
    }

    private func showHint() {
        guard let window, window.isVisible, !text.isEmpty else { return }
        let panel = self.panel ?? PointerHintPanel()
        self.panel = panel
        panel.appearance = window.effectiveAppearance
        panel.show(text)
        panel.place(beside: window.convertToScreen(convert(bounds, to: nil)), on: window.screen)
        // A child window leaves the screen with the toolbar. Adding it sets its level to the toolbar's, so the
        // level one above is set after.
        window.addChildWindow(panel, ordered: .above)
        panel.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
        visibilityTimer?.invalidate()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !(self.window?.isVisible ?? false) else { return }
                self.hideHint()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        visibilityTimer = timer
    }

    private func hideHint() {
        restTimer?.invalidate()
        restTimer = nil
        visibilityTimer?.invalidate()
        visibilityTimer = nil
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }
}

/// The panel that shows a carrier's hint, drawn as a tooltip: small text on the control surface in a thin border.
final class PointerHintPanel: NSPanel {
    private(set) var text = ""
    private let hosting = NSHostingView(rootView: PointerHintLabel(text: ""))
    /// The space between the control and the hint.
    static let gap: CGFloat = 4

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        animationBehavior = .none
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = hosting
    }

    func show(_ text: String) {
        self.text = text
        hosting.rootView = PointerHintLabel(text: text)
        setContentSize(hosting.fittingSize)
    }

    /// Below the control, or above it when the screen ends below; kept inside the screen.
    func place(beside control: NSRect, on screen: NSScreen?) {
        let size = frame.size
        let bounds = screen?.frame ?? control.insetBy(dx: -10_000, dy: -10_000)
        var origin = NSPoint(x: control.minX, y: control.minY - Self.gap - size.height)
        if origin.y < bounds.minY { origin.y = control.maxY + Self.gap }
        origin.x = min(max(origin.x, bounds.minX), bounds.maxX - size.width)
        setFrameOrigin(origin)
    }
}

private struct PointerHintLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(JustSnapTheme.primaryText)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(JustSnapTheme.surface)
            .overlay { Rectangle().stroke(JustSnapTheme.border, lineWidth: 1) }
            .fixedSize()
    }
}

private extension View {
    /// The reason an operation is unavailable, for the pointer's tooltip and the accessibility description.
    @ViewBuilder
    func providerHint(_ hint: String?) -> some View {
        if let hint {
            accessibilityHint(hint).background { ToolTipCarrier(text: hint) }
        } else {
            self
        }
    }
}

public struct CaptureOperationToolbar: View {
    @ObservedObject private var state: CaptureToolbarState
    @ObservedObject private var annotation: CaptureAnnotationToolbarState
    private let targetLanguages: [TargetLanguageOption]
    private let onStart: (WorkspaceOperationKind) -> Void
    private let onTargetLanguageChange: (String) -> Void
    private let onCopy: () -> Void
    private let onSave: () -> Void
    private let onCancel: () -> Void

    public init(
        state: CaptureToolbarState,
        annotation: CaptureAnnotationToolbarState,
        targetLanguages: [TargetLanguageOption],
        onStart: @escaping (WorkspaceOperationKind) -> Void,
        onTargetLanguageChange: @escaping (String) -> Void,
        onCopy: @escaping () -> Void,
        onSave: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.state = state
        self.annotation = annotation
        self.targetLanguages = targetLanguages
        self.onStart = onStart
        self.onTargetLanguageChange = onTargetLanguageChange
        self.onCopy = onCopy
        self.onSave = onSave
        self.onCancel = onCancel
    }

    public var body: some View {
        HStack(spacing: CaptureToolbarMetrics.controlGap) {
            CaptureOperationControls(
                state: state,
                targetLanguages: targetLanguages,
                onStart: onStart,
                onTargetLanguageChange: onTargetLanguageChange
            )
            CaptureToolbarSeparator()
            CaptureAnnotationControls(state: annotation)
            CaptureToolbarSeparator()
            CaptureToolbarIconButton(
                label: JustSnapStrings.copyImage, isEnabled: !state.isRequestRunning, action: onCopy
            ) {
                JustSnapIcon.copy.image
            }
            CaptureToolbarIconButton(
                label: JustSnapStrings.saveImage, isEnabled: !state.isRequestRunning, action: onSave
            ) {
                FloppyDiskIcon()
            }
            CaptureToolbarIconButton(label: JustSnapStrings.cancel, isEnabled: true, action: onCancel) {
                JustSnapIcon.close.image
            }
        }
        .captureToolbarSurface()
    }
}

/// The line between two groups of the toolbar, in a box of its own that keeps the controls away from it.
struct CaptureToolbarSeparator: View {
    var body: some View {
        Rectangle()
            .fill(CaptureToolbarTheme.separator)
            .frame(width: 1, height: CaptureToolbarMetrics.separatorHeight)
            .frame(width: CaptureToolbarMetrics.separatorWidth)
    }
}

/// An icon button of the capture toolbar: a fixed box, the icon centred in it, no background until hovered.
/// The selected state (an annotation tool or width in use) reads as the current operation does.
struct CaptureToolbarIconButton<Icon: View>: View {
    let label: String
    let isEnabled: Bool
    var isSelected = false
    /// The icon's own box: 13 points for the symbols, bigger for icons drawn on a larger grid.
    var iconSize: CGFloat = 13
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button(action: action) {
            icon()
                .frame(width: iconSize, height: iconSize)
                .frame(width: CaptureToolbarMetrics.controlHeight, height: CaptureToolbarMetrics.controlHeight)
                .foregroundStyle(
                    !isEnabled ? CaptureToolbarTheme.disabledInk
                        : isSelected ? CaptureToolbarTheme.onSelected : CaptureToolbarTheme.ink
                )
        }
        // The style makes the whole box take the press, not only the icon's drawn pixels: the floppy
        // disk is a thin outline that a press would mostly miss.
        .buttonStyle(isSelected ? .selected : CaptureToolbarButtonStyle())
        .disabled(!isEnabled)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Extract and Translate with its target language: the capture toolbar's operations.
public struct CaptureOperationControls: View {
    @ObservedObject private var state: CaptureToolbarState
    private let targetLanguages: [TargetLanguageOption]
    private let onStart: (WorkspaceOperationKind) -> Void
    private let onTargetLanguageChange: (String) -> Void

    public init(
        state: CaptureToolbarState,
        targetLanguages: [TargetLanguageOption],
        onStart: @escaping (WorkspaceOperationKind) -> Void,
        onTargetLanguageChange: @escaping (String) -> Void
    ) {
        self.state = state
        self.targetLanguages = targetLanguages
        self.onStart = onStart
        self.onTargetLanguageChange = onTargetLanguageChange
    }

    public var body: some View {
        HStack(spacing: CaptureToolbarMetrics.operationGap) {
            extractButton
            TranslateControl(
                state: state,
                options: targetLanguages,
                onStart: { onStart(.translate) },
                onTargetLanguageChange: onTargetLanguageChange
            )
        }
    }

    private var extractButton: some View {
        let isCurrent = state.currentOperation == .extract
        let isBlocked = state.isBlocked(.extract)
        return Button {
            onStart(.extract)
        } label: {
            CaptureOperationLabel(title: JustSnapStrings.captureExtract, icon: .extract, iconSize: 13)
                .padding(.trailing, 8)
                .foregroundStyle(CaptureOperationLabel.ink(isCurrent: isCurrent, isBlocked: isBlocked))
        }
        // Both operations look alike until the user picks one.
        .buttonStyle(
            isCurrent ? .selected : CaptureToolbarButtonStyle(
                rest: isBlocked ? .clear : CaptureToolbarTheme.operationSurface,
                hover: CaptureToolbarTheme.operationHover,
                pressed: CaptureToolbarTheme.operationPressed
            )
        )
        .disabled(isBlocked)
        .providerHint(state.providerHint(for: .extract))
    }
}

/// An operation's icon and name.
private struct CaptureOperationLabel: View {
    let title: String
    let icon: JustSnapIcon
    let iconSize: CGFloat

    var body: some View {
        HStack(spacing: 6) {
            // Hidden so that the button is announced by its name alone.
            icon.image.font(.system(size: iconSize)).accessibilityHidden(true)
            Text(title).font(.system(size: 13, weight: .semibold))
        }
        .padding(.leading, 7)
        .frame(height: CaptureToolbarMetrics.controlHeight)
    }

    static func ink(isCurrent: Bool, isBlocked: Bool) -> Color {
        isCurrent ? CaptureToolbarTheme.onSelected
            : isBlocked ? CaptureToolbarTheme.disabledInk : CaptureToolbarTheme.operationInk
    }
}

/// Translate and its target language as one control (v1-core::REQ-013/AC-02): one surface under both parts, and a
/// line between them only under the pointer or while the control is selected.
private struct TranslateControl: View {
    @ObservedObject var state: CaptureToolbarState
    let options: [TargetLanguageOption]
    let onStart: () -> Void
    let onTargetLanguageChange: (String) -> Void
    @State private var isPresented = false
    @State private var isTranslateHovered = false
    @State private var isLanguageHovered = false

    private var isCurrent: Bool { state.currentOperation == .translate }
    private var isBlocked: Bool { state.isBlocked(.translate) }

    private var surface: Color {
        isCurrent ? CaptureToolbarTheme.selected : isBlocked ? .clear : CaptureToolbarTheme.operationSurface
    }

    private var lineColor: Color {
        if isCurrent { return CaptureToolbarTheme.onSelectedLine }
        return isLanguageHovered || (isTranslateHovered && !isBlocked) ? CaptureToolbarTheme.operationHover : .clear
    }

    var body: some View {
        HStack(spacing: 0) {
            translateButton
            Rectangle()
                .fill(lineColor)
                .frame(width: 1)
            languageButton
        }
        .frame(height: CaptureToolbarMetrics.controlHeight)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: CaptureToolbarMetrics.controlCornerRadius, style: .continuous))
    }

    private var translateButton: some View {
        Button(action: onStart) {
            CaptureOperationLabel(title: JustSnapStrings.translate, icon: .translate, iconSize: 13.5)
                .padding(.trailing, 4)
                .foregroundStyle(CaptureOperationLabel.ink(isCurrent: isCurrent, isBlocked: isBlocked))
        }
        .buttonStyle(CaptureToolbarButtonStyle(
            hover: isCurrent ? .clear : CaptureToolbarTheme.operationHover,
            pressed: isCurrent ? .clear : CaptureToolbarTheme.operationPressed,
            cornerRadius: 0
        ))
        .onHover { isTranslateHovered = $0 }
        .disabled(isBlocked)
        .providerHint(state.providerHint(for: .translate))
    }

    private var languageButton: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 3) {
                Text(TargetLanguageCatalog.abbreviation(for: state.targetLanguageCode))
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .padding(.leading, 4)
            .padding(.trailing, 5)
            .frame(maxHeight: .infinity)
            .foregroundStyle(
                isCurrent ? CaptureToolbarTheme.onSelected
                    : isBlocked ? CaptureToolbarTheme.secondaryInk : CaptureToolbarTheme.operationInk
            )
        }
        .buttonStyle(CaptureToolbarButtonStyle(
            hover: isCurrent ? CaptureToolbarTheme.onSelectedHover : CaptureToolbarTheme.operationHover,
            pressed: isCurrent ? CaptureToolbarTheme.onSelectedHover : CaptureToolbarTheme.operationPressed,
            cornerRadius: 0
        ))
        .onHover { isLanguageHovered = $0 }
        .help(selectedLanguageHint)
        .accessibilityLabel(selectedLanguageHint)
        .unanimatedPopover(isPresented: $isPresented) {
            TargetLanguageList(
                options: options,
                selectedCode: state.targetLanguageCode
            ) { code in
                state.targetLanguageCode = code
                onTargetLanguageChange(code)
                isPresented = false
            }
        }
    }

    private var selectedLanguageHint: String {
        let name = options.first { $0.code == state.targetLanguageCode }?.name ?? state.targetLanguageCode
        return JustSnapStrings.targetLanguageHint(name)
    }
}

/// The target language list that the toolbar's language part, the menu panel's language row and
/// the result box's title menu open (v1-core::REQ-013/AC-04, v1-core::REQ-017/AC-02, v1-core::REQ-011/AC-08).
struct TargetLanguageList: View {
    /// A row above the languages, for the title menu's Extract (clipboard-paste::REQ-006/AC-03).
    struct LeadingRow {
        let title: String
        let isChecked: Bool
        let isEnabled: Bool
        let action: () -> Void
    }

    let options: [TargetLanguageOption]
    let selectedCode: String
    var leadingRow: LeadingRow?
    var isEnabled: (String) -> Bool = { _ in true }
    let onSelect: (String) -> Void

    var body: some View {
        VStack(spacing: 8) {
            if let leadingRow {
                TargetLanguageListRow(isEnabled: leadingRow.isEnabled, action: leadingRow.action) {
                    HStack(spacing: 8) {
                        Text(leadingRow.title)
                            .font(.system(size: 12, weight: .semibold))
                        Spacer(minLength: 0)
                        if leadingRow.isChecked {
                            Image(systemName: "checkmark")
                                .foregroundStyle(JustSnapTheme.accent)
                        }
                    }
                    .foregroundStyle(leadingRow.isEnabled ? JustSnapTheme.primaryText : JustSnapTheme.tertiaryText)
                }
                Divider()
            }
            // A short fixed list in a plain stack: a `List` builds a table whose cost grows with its rows.
            VStack(spacing: 0) {
                ForEach(options) { option in
                    TargetLanguageListRow(isEnabled: isEnabled(option.code)) {
                        onSelect(option.code)
                    } label: {
                        HStack(spacing: 6) {
                            Text(option.abbreviation)
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 22, alignment: .leading)
                            Text(option.name)
                                .foregroundStyle(JustSnapTheme.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 0)
                            if selectedCode == option.code {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(JustSnapTheme.accent)
                            }
                        }
                    }
                }
            }
        }
        .padding(TargetLanguageListMetrics.padding)
        .frame(width: TargetLanguageListMetrics.width)
    }
}

/// How a row of the list looks under the pointer.
enum TargetLanguageListRowAppearance {
    /// The hover colour while the pointer is over a row that can be chosen; nothing otherwise.
    static func background(isHovered: Bool, isEnabled: Bool) -> Color {
        isHovered && isEnabled ? JustSnapTheme.controlHover : .clear
    }
}

/// One row of the list: the whole row takes a press and shows the hover colour under the pointer,
/// as a menu item does. A row that cannot be chosen takes neither.
private struct TargetLanguageListRow<Label: View>: View {
    let isEnabled: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            label()
                .padding(.horizontal, 4)
                .frame(height: TargetLanguageListMetrics.rowHeight)
                .background(
                    RoundedRectangle(cornerRadius: JustSnapUIConstants.compactCornerRadius, style: .continuous)
                        .fill(TargetLanguageListRowAppearance.background(isHovered: isHovered, isEnabled: isEnabled))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovered = $0 }
    }
}
