import AppKit
import CoreGraphics
import Testing
import JustSnapCapture
import JustSnapCaptureTestSupport
@testable import JustSnapCaptureUI

// The Text and Number tools on the overlay (capture-annotation::REQ-002/AC-04, capture-annotation::REQ-002/AC-05)
// and the keyboard that the text input takes and gives back. Window A of the snap list is the selection:
// (100, H − 300, 300, 200) in local points, as in the overlay tests. Text is typed through the input's
// NSTextInputClient interface, which is where key events end up; what the overlay shows is read by rendering its layers.
// Not covered here, checked on the installed build: typing with a real keyboard and an input method into the input,
// and what the input looks like.
// Keyboard-exclusive: the input is the key window's first responder and the tests read which view has the keyboard.
@Suite("Capture annotation text input", .serialized, .keyboardExclusive)
@MainActor
struct CaptureAnnotationTextInputTests {
    private static let red: [UInt8] = [226, 59, 59, 255]

    // capture-annotation::REQ-002/AC-05, capture-annotation::REQ-002/AC-01
    @Test("with the Text tool a press inside the selection opens an input at the press point, in the chosen colour and size")
    func pressOpensTheInput() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .blue, width: 3)
        let selection = log.frames

        try click(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 150, y: height - 250))

        let input = try #require(panel.firstResponder as? CaptureTextInput, "the input has the keyboard")
        #expect(input.anchor == CGPoint(x: 150, y: height - 250))
        // The text's top-left corner is the press point: the input's box reaches the padding beyond it.
        #expect(input.frame.minX + CaptureTextInput.padding == 150)
        #expect(input.frame.maxY - CaptureTextInput.padding == height - 250)
        // 12 + 2 × 3 = 18 points, blue.
        #expect(input.font?.pointSize == 18)
        #expect(input.textColor == NSColor(srgbRed: 45 / 255, green: 132 / 255, blue: 196 / 255, alpha: 1))
        #expect(log.frames == selection, "opening an input starts no selection")
        #expect(log.history.isEmpty, "and adds nothing until the text is added")
    }

    // capture-annotation::REQ-002/AC-01
    @Test("with the Text tool a press outside the selection opens nothing")
    func pressOutsideOpensNothing() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings.tool = .text

        try click(panel, from: NSPoint(x: 700, y: height - 200), to: NSPoint(x: 700, y: height - 200))

        #expect(!(panel.firstResponder is CaptureTextInput))
        #expect(log.history.isEmpty)
    }

    // capture-annotation::REQ-002/AC-05: each way of adding the text.
    @Test("a press elsewhere, a press outside the selection, another tool and ⌘Return each add the typed text", arguments: CommitRoute.allCases)
    func eachRouteAddsTheText(route: CommitRoute) throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .purple, width: 4)
        let origin = CGPoint(x: 150, y: height - 250)
        try click(panel, from: origin, to: origin)
        try type("ab\ncd", into: panel)
        panel.makeKey()

        try route.perform(on: controller, panel: panel, height: height)

        // One annotation, whose text, place and style are what the input had.
        #expect(controller.currentAnnotations == [
            CaptureAnnotation(text: "ab\ncd", at: origin, style: CaptureAnnotationStyle(color: .purple, width: 4)),
        ])
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
        // A press elsewhere inside the selection acts as it would on its own: with Text still selected it opens the
        // next input. Every other route leaves no input, and the keyboard with the overlay.
        if route.opensTheNextInput {
            let next = try #require(panel.firstResponder as? CaptureTextInput)
            #expect(next.anchor == route.nextAnchor(height: height) && next.string.isEmpty)
            try pressKey("\u{1b}", in: panel)
            #expect(log.cancels == 0, "Esc dropped the empty input and did not end the capture")
        } else {
            #expect(!(panel.firstResponder is CaptureTextInput))
        }
        #expect(panel.firstResponder === panel.contentView, "the overlay has the keyboard again")
        try pressKey("\u{1b}", in: panel)
        #expect(log.cancels == 1, "so the next Esc ends the capture")
    }

    // capture-annotation::REQ-002/AC-05
    @Test(
        "text that is empty or only spaces is dropped, whichever way the input is closed",
        arguments: CommitRoute.allCases, ["", "   ", "\n \t"]
    )
    func emptyTextIsDropped(route: CommitRoute, typed: String) throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 4)
        try click(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 150, y: height - 250))
        if !typed.isEmpty { try type(typed, into: panel) }
        panel.makeKey()

        try route.perform(on: controller, panel: panel, height: height)

        #expect(controller.currentAnnotations.isEmpty)
        #expect(log.history.isEmpty, "nothing was added, so Undo has nothing new to do")
    }

    // capture-annotation::REQ-002/AC-05, v1-core::REQ-012/AC-03
    @Test("Esc drops the typed text and does not end the capture; the Esc after it does")
    func escapeDropsTheTextOnly() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 2)
        try click(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 150, y: height - 250))
        try type("dropped", into: panel)
        panel.makeKey()

        try pressKey("\u{1b}", in: panel)

        #expect(controller.currentAnnotations.isEmpty, "the text was dropped")
        #expect(log.history.isEmpty)
        #expect(log.cancels == 0, "and the capture goes on")
        #expect(!(panel.firstResponder is CaptureTextInput))
        #expect(panel.firstResponder === panel.contentView, "the overlay has the keyboard")

        try pressKey("\u{1b}", in: panel)

        #expect(log.cancels == 1, "with no input open Esc ends the capture")
    }

    // capture-annotation::REQ-002/AC-05: while typing the shortcuts are the text's; capture-annotation::REQ-001/AC-06
    // gives them to the annotations only while the overlay has the keyboard.
    @Test("⌘Z, ⇧⌘Z and ⌘Y edit the typed text and leave the annotations alone; once the text is added they undo it")
    func shortcutsEditTheTextWhileTyping() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        try drag(panel, from: NSPoint(x: 300, y: height - 250), to: NSPoint(x: 380, y: height - 150))
        controller.annotationSettings.tool = .text
        let rectangle = controller.currentAnnotations
        let history = log.history
        try click(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 150, y: height - 250))
        let input = try #require(panel.firstResponder as? CaptureTextInput)
        try type("ab", into: panel)
        panel.makeKey()

        try pressKey("z", modifiers: [.command], in: panel)
        #expect(input.string.isEmpty, "⌘Z undid the typing")
        try pressKey("z", modifiers: [.command, .shift], in: panel)
        #expect(input.string == "ab", "⇧⌘Z typed it again")
        try pressKey("z", modifiers: [.command], in: panel)
        try pressKey("y", modifiers: [.command], in: panel)
        #expect(input.string == "ab", "⌘Y does what ⇧⌘Z does")

        #expect(controller.currentAnnotations == rectangle, "the rectangle was not undone")
        #expect(log.history == history, "and Undo and Redo were not told of anything")
        #expect(panel.firstResponder === input)

        try pressKey("\r", modifiers: [.command], in: panel)
        #expect(controller.currentAnnotations.count == 2)
        try pressKey("z", modifiers: [.command], in: panel)
        #expect(controller.currentAnnotations == rectangle, "with the input closed ⌘Z undoes the text, as an annotation")
    }

    // capture-annotation::REQ-002/AC-05: the input is "in the chosen colour, at 12 + 2 × width points".
    @Test("the input follows a colour or width chosen while it is open, and the text is added in them")
    func inputFollowsTheSettings() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, _) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 2)
        let origin = CGPoint(x: 150, y: height - 250)
        try click(panel, from: origin, to: origin)
        let input = try #require(panel.firstResponder as? CaptureTextInput)
        try type("ab", into: panel)
        let narrow = input.frame.width

        controller.annotationSettings.color = .green
        controller.annotationSettings.width = 5

        #expect(input.font?.pointSize == 22)
        #expect(input.textColor == NSColor(srgbRed: 34 / 255, green: 197 / 255, blue: 94 / 255, alpha: 1))
        #expect(input.frame.width > narrow, "the typed text got bigger, and the box with it")
        #expect(input.frame.maxY - CaptureTextInput.padding == origin.y, "the top-left corner stays where it was pressed")

        controller.annotationSettings.tool = nil

        #expect(controller.currentAnnotations == [
            CaptureAnnotation(text: "ab", at: origin, style: CaptureAnnotationStyle(color: .green, width: 5)),
        ])
    }

    // The failure mode "the save panel or an alert is open over the overlay".
    @Test("while the overlay is held still a press with the Text tool opens no input")
    func heldOverlayOpensNoInput() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings.tool = .text
        controller.setSelectionEnabled(false)

        try click(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 150, y: height - 250))

        #expect(!(panel.firstResponder is CaptureTextInput))
        #expect(log.history.isEmpty)
    }

    // capture-annotation::REQ-002/AC-05: the committed text is drawn where and as the input had it.
    @Test("the added text shows on the overlay in the chosen colour, hanging from the press point")
    func addedTextShows() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, _) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 6)
        try click(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 150, y: height - 250))
        try type("T", into: panel)
        panel.makeKey()

        try pressKey("\r", modifiers: [.command], in: panel)

        // A T of 24 points is about 14 points wide and 17 tall, and starts a few points below the top of its line: its
        // red is in the box below the press point and nowhere above it. The text is drawn by the system's text
        // engine, which brightens an opaque pixel of a layer by up to about 16 (measured), so the colour is read
        // within 24 of the chosen red.
        var solid = 0, above = 0
        for x in stride(from: CGFloat(150), to: 168, by: 1) {
            for y in stride(from: height - 250 - 26, to: height - 250 + 10, by: 1) {
                let pixel = try renderedRGBA(panel, at: NSPoint(x: x, y: y))
                if pixel[3] >= 250, abs(Int(pixel[0]) - 226) <= 24, abs(Int(pixel[1]) - 59) <= 12,
                   abs(Int(pixel[2]) - 59) <= 12 {
                    solid += 1
                }
                if y > height - 250, pixel[3] != 0 { above += 1 }
            }
        }
        #expect(solid >= 20, "\(solid) points of the T are in the chosen red")
        #expect(above == 0, "nothing is above the press point")
    }

    // capture-annotation::REQ-002/AC-04
    @Test("with the Number tool a press places the next number, shown while it is pressed, and a number Undo removed is used again")
    func numbersCountOnFromTheLargest() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .number, color: .red, width: 2)
        func place(at x: CGFloat) throws {
            try click(panel, from: NSPoint(x: x, y: height - 250), to: NSPoint(x: x, y: height - 250))
        }

        // The circle's radius is 10 + 2 = 12 points: red 9 points from its centre, nothing 14 points from it.
        try send(.leftMouseDown, at: NSPoint(x: 150, y: height - 250), to: panel)
        #expect(try renderedRGBA(panel, at: NSPoint(x: 159, y: height - 250)) == Self.red, "shown while pressed")
        #expect(try renderedAlpha(panel, at: NSPoint(x: 164, y: height - 250)) == 0)
        #expect(log.history.isEmpty, "and not yet kept")
        try send(.leftMouseUp, at: NSPoint(x: 150, y: height - 250), to: panel)
        try place(at: 200)
        controller.undoAnnotation()
        try place(at: 250)

        #expect(controller.currentAnnotations.map(\.shape) == [
            .number(center: CGPoint(x: 150, y: height - 250), number: 1),
            .number(center: CGPoint(x: 250, y: height - 250), number: 2),
        ])
        #expect(controller.currentAnnotations.allSatisfy { $0.style == CaptureAnnotationStyle(color: .red, width: 2) })
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
    }
}

/// The ways the typed text is added.
enum CommitRoute: CaseIterable, CustomTestStringConvertible {
    case pressInsideSelection
    case pressOutsideSelection
    case anotherTool
    case commandReturn

    var testDescription: String {
        switch self {
        case .pressInsideSelection: "a press elsewhere in the selection"
        case .pressOutsideSelection: "a press outside the selection"
        case .anotherTool: "another tool"
        case .commandReturn: "⌘Return"
        }
    }

    /// Whether the press that adds the text then opens the next input, as the Text tool does on any press inside the selection.
    var opensTheNextInput: Bool { self == .pressInsideSelection }

    func nextAnchor(height: CGFloat) -> CGPoint { CGPoint(x: 300, y: height - 150) }

    @MainActor
    func perform(on controller: FrozenCaptureOverlayController, panel: NSWindow, height: CGFloat) throws {
        switch self {
        case .pressInsideSelection:
            let point = NSPoint(x: nextAnchor(height: height).x, y: nextAnchor(height: height).y)
            try click(panel, from: point, to: point)
        case .pressOutsideSelection:
            try click(panel, from: NSPoint(x: 700, y: height - 200), to: NSPoint(x: 700, y: height - 200))
        case .anotherTool:
            controller.annotationSettings.tool = .rectangle
        case .commandReturn:
            try pressKey("\r", modifiers: [.command], in: panel)
        }
    }
}

/// Types text into the key window's first responder, as the keyboard does: through its text input interface.
@MainActor
private func type(_ text: String, into window: NSWindow) throws {
    let responder = try #require(window.firstResponder as? NSTextInputClient, "an input has the keyboard")
    responder.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
}
