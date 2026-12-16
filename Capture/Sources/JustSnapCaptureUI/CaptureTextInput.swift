import AppKit
import JustSnapCapture

/// The input that the Text tool opens at the press point (capture-annotation::REQ-002/AC-05): several lines of typed
/// text in the chosen colour and size, the top-left of the text at the press point. The overlay adds the typed
/// text as an annotation when it commits the input; `Esc` is handed to `onCancel` and ⌘Return to `onCommit`.
///
/// While the input is the first responder, ⌘Z, ⇧⌘Z and ⌘Y edit the typed text: they go through the input's own undo
/// manager and never reach the annotations (the overlay passes them down to the input).
final class CaptureTextInput: NSTextView {
    /// The room between the typed text and the input's border.
    static let padding: CGFloat = 3
    /// The least width of the input's text area, so that an empty input is still a box to type into.
    private static let minimumTextWidth: CGFloat = 24
    private static let keyCodeEscape: UInt16 = 53
    private static let keyCodesReturn: Set<UInt16> = [36, 76]

    /// Where the typed text's top-left corner is, in the overlay's points. The input grows down and to the right from it.
    let anchor: CGPoint
    private(set) var style: CaptureAnnotationStyle
    /// ⌘Return was pressed: add the text.
    var onCommit: () -> Void = {}
    /// `Esc` was pressed with no composition under way: drop the text.
    var onCancel: () -> Void = {}
    /// Whether the second press of a double-click, while nothing is typed, is the overlay's and not the text's.
    var takesDoubleClick: (NSEvent) -> Bool = { _ in false }
    /// A double-click that `takesDoubleClick` took was completed.
    var onDoubleClick: () -> Void = {}
    /// Where the second press of a double-click that is the overlay's went down, in the window.
    private var doubleClickPress: CGPoint?

    init(anchor: CGPoint, style: CaptureAnnotationStyle) {
        self.anchor = anchor
        self.style = style
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 10_000_000, height: 10_000_000))
        // The text's own left edge is the container's, so the typed text starts where the annotation will.
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        container.heightTracksTextView = false
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        super.init(frame: .zero, textContainer: container)
        isHorizontallyResizable = true
        isVerticallyResizable = true
        minSize = .zero
        maxSize = NSSize(width: 10_000_000, height: 10_000_000)
        textContainerInset = NSSize(width: Self.padding, height: Self.padding)
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        // Annotation text is typed as it is: no smart quotes, dashes, replacements or checking.
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        // A translucent dark box with a border, so the input can be seen on any colour of the frozen frame.
        drawsBackground = true
        backgroundColor = NSColor.black.withAlphaComponent(0.25)
        wantsLayer = true
        layer?.borderWidth = 1
        apply(style)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.controlAccentColor.cgColor
        }
    }

    /// Sets the colour and size the text is typed in, for the text already typed too. The font is the one the annotation
    /// is drawn with.
    func apply(_ style: CaptureAnnotationStyle) {
        self.style = style
        // CTFont and NSFont are the same object, which Core Text hands out as the one type and AppKit takes as the other.
        let font = unsafeBitCast(CaptureAnnotationText.font(width: style.width), to: NSFont.self)
        let hex = style.color.hex
        let color = NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        typingAttributes = attributes
        textStorage?.setAttributes(attributes, range: NSRange(location: 0, length: textStorage?.length ?? 0))
        insertionPointColor = color
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.controlAccentColor.cgColor
        }
        fitToText()
    }

    override func didChangeText() {
        super.didChangeText()
        fitToText()
    }

    /// Sizes the input to the text and keeps the text's top-left corner on the anchor.
    private func fitToText() {
        guard let layoutManager, let textContainer else { return }
        layoutManager.ensureLayout(for: textContainer)
        var used = layoutManager.usedRect(for: textContainer)
        // A text that ends in a line break has an empty last line, which is where the caret is. The line is as wide as
        // the container, so only its height counts.
        let extra = layoutManager.extraLineFragmentRect
        if !extra.isEmpty { used.size.height = max(used.height, extra.maxY) }
        if let font = typingAttributes[.font] as? NSFont {
            used.size.height = max(used.height, layoutManager.defaultLineHeight(for: font))
        }
        // The caret is a point wide and sits after the last character.
        let size = NSSize(
            width: max(used.width + 2, Self.minimumTextWidth) + 2 * Self.padding,
            height: used.height + 2 * Self.padding
        )
        setFrameSize(size)
        // The overlay's y axis points up, so the input hangs down from the anchor.
        setFrameOrigin(CGPoint(x: anchor.x - Self.padding, y: anchor.y + Self.padding - size.height))
    }

    /// The first click of a double-click with the Text tool opens this input under the pointer, so the second one lands
    /// in it. An empty input has no word to select, so that click goes to the overlay
    /// (capture-annotation::REQ-002/AC-08). `NSTextView` follows the pointer to its release inside `mouseDown`, so the
    /// events after a press it was not given arrive here.
    override func mouseDown(with event: NSEvent) {
        guard isOverlayDoubleClick(event) else {
            super.mouseDown(with: event)
            return
        }
        doubleClickPress = event.locationInWindow
    }

    /// Whether a press is the second one of a double-click that is the overlay's. On typed text it is the text's.
    func isOverlayDoubleClick(_ event: NSEvent) -> Bool {
        event.clickCount > 1 && string.isEmpty && !hasMarkedText() && takesDoubleClick(event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press = doubleClickPress else { return super.mouseDragged(with: event) }
        if !CaptureOverlayClick.isClick(from: press, to: event.locationInWindow) { doubleClickPress = nil }
    }

    override func mouseUp(with event: NSEvent) {
        guard let press = doubleClickPress else { return super.mouseUp(with: event) }
        doubleClickPress = nil
        if CaptureOverlayClick.isClick(from: press, to: event.locationInWindow) { onDoubleClick() }
    }

    override func keyDown(with event: NSEvent) {
        // During an input method's composition `Esc` belongs to the composition.
        if event.keyCode == Self.keyCodeEscape, !hasMarkedText() {
            onCancel()
        } else {
            super.keyDown(with: event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers.contains(.command), !modifiers.contains(.option), !modifiers.contains(.control) else {
            return super.performKeyEquivalent(with: event)
        }
        if Self.keyCodesReturn.contains(event.keyCode), !modifiers.contains(.shift), !hasMarkedText() {
            onCommit()
            return true
        }
        switch (event.charactersIgnoringModifiers?.lowercased(), modifiers.contains(.shift)) {
        case ("z", false):
            undoManager?.undo()
        case ("z", true), ("y", false):
            undoManager?.redo()
        default:
            return super.performKeyEquivalent(with: event)
        }
        return true
    }
}
