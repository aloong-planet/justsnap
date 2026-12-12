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

/// A transparent AppKit view that carries a tooltip over the control drawn on it. A control that is
/// disabled is not given a SwiftUI help text a test can read, so the hint of a blocked operation is
/// carried here.
struct ToolTipCarrier: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> ToolTipCarrierView { ToolTipCarrierView() }

    func updateNSView(_ view: ToolTipCarrierView, context: Context) {
        view.toolTip = text
    }
}

final class ToolTipCarrierView: NSView {
    /// The control above takes every press; the carrier only answers the pointer's rest.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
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
        HStack(spacing: JustSnapUIConstants.toolbarControlGap) {
            CaptureOperationControls(
                state: state,
                targetLanguages: targetLanguages,
                onStart: onStart,
                onTargetLanguageChange: onTargetLanguageChange
            )
            Divider().frame(height: 19)
            CaptureAnnotationControls(state: annotation)
            Divider().frame(height: 19)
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
        .padding(JustSnapUIConstants.toolbarPadding)
        .background(.regularMaterial)
        .clipShape(
            RoundedRectangle(
                cornerRadius: JustSnapUIConstants.compactCornerRadius,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: JustSnapUIConstants.compactCornerRadius,
                style: .continuous
            )
            .stroke(JustSnapTheme.border, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
        .fixedSize()
    }
}

/// An icon button of the capture toolbar: a fixed box, the icon centred in it, no background until hovered.
/// The selected state (an annotation tool in use) reads as the current operation does.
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
                .frame(
                    width: JustSnapUIConstants.toolbarControlHeight,
                    height: JustSnapUIConstants.toolbarControlHeight
                )
                .foregroundStyle(
                    !isEnabled ? JustSnapTheme.tertiaryText : isSelected ? JustSnapTheme.accent : JustSnapTheme.primaryText
                )
        }
        // The style makes the whole box take the press, not only the icon's drawn pixels: the floppy
        // disk is a thin outline that a press would mostly miss.
        .buttonStyle(CaptureToolbarButtonStyle(kind: .icon, isCurrent: isSelected))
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
        HStack(spacing: JustSnapUIConstants.toolbarControlGap) {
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
            Label(JustSnapStrings.captureExtract, systemImage: JustSnapIcon.extract.rawValue)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 9)
                .frame(height: JustSnapUIConstants.toolbarControlHeight)
                .foregroundStyle(
                    isBlocked ? JustSnapTheme.tertiaryText : isCurrent ? JustSnapTheme.accent : JustSnapTheme.primaryText
                )
                .overlay {
                    RoundedRectangle(
                        cornerRadius: JustSnapUIConstants.compactCornerRadius,
                        style: .continuous
                    )
                    .stroke(isCurrent ? JustSnapTheme.accent : JustSnapTheme.border, lineWidth: 1)
                }
        }
        // Both actions look alike until the user picks one.
        .buttonStyle(CaptureToolbarButtonStyle(kind: .field, isCurrent: isCurrent))
        .disabled(isBlocked)
        .providerHint(state.providerHint(for: .extract))
    }
}

/// Translate and its target language as one control (v1-core::REQ-013/AC-02).
private struct TranslateControl: View {
    @ObservedObject var state: CaptureToolbarState
    let options: [TargetLanguageOption]
    let onStart: () -> Void
    let onTargetLanguageChange: (String) -> Void
    @State private var isPresented = false

    private var isCurrent: Bool { state.currentOperation == .translate }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: JustSnapUIConstants.compactCornerRadius, style: .continuous)
    }

    private var lineColor: Color {
        isCurrent ? JustSnapTheme.accent : JustSnapTheme.border
    }

    var body: some View {
        HStack(spacing: 0) {
            translateButton
            Rectangle()
                .fill(lineColor)
                .frame(width: 1)
            languageButton
        }
        .frame(height: JustSnapUIConstants.toolbarControlHeight)
        .background(JustSnapTheme.surface)
        .clipShape(shape)
        .overlay { shape.stroke(lineColor, lineWidth: 1) }
    }

    private var translateButton: some View {
        let isBlocked = state.isBlocked(.translate)
        return Button(action: onStart) {
            Label(JustSnapStrings.translate, systemImage: JustSnapIcon.translate.rawValue)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 9)
                .frame(maxHeight: .infinity)
                .foregroundStyle(
                    isBlocked ? JustSnapTheme.tertiaryText : isCurrent ? JustSnapTheme.accent : JustSnapTheme.primaryText
                )
        }
        .buttonStyle(CaptureToolbarButtonStyle(kind: .part, isCurrent: isCurrent))
        .disabled(isBlocked)
        .providerHint(state.providerHint(for: .translate))
    }

    private var languageButton: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 2) {
                Text(TargetLanguageCatalog.abbreviation(for: state.targetLanguageCode))
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .padding(.leading, 6)
            .padding(.trailing, 4)
            .frame(maxHeight: .infinity)
            .foregroundStyle(isCurrent ? JustSnapTheme.accent : JustSnapTheme.secondaryText)
        }
        .buttonStyle(CaptureToolbarButtonStyle(kind: .part, isCurrent: isCurrent))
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
    /// The toolbar's hover colour while the pointer is over a row that can be chosen; nothing otherwise.
    static func background(isHovered: Bool, isEnabled: Bool) -> Color {
        isHovered && isEnabled ? JustSnapTheme.toolbarHover : .clear
    }
}

/// One row of the list: the whole row takes a press and shows the toolbar's hover colour under the pointer,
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
