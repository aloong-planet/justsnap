import AppKit
import Testing
import JustSnapCapture
import JustSnapCaptureTestSupport
@testable import JustSnapCaptureUI

// A double-click inside the settled selection (v1-core::REQ-008/AC-03, v1-core::REQ-008/AC-04,
// capture-annotation::REQ-002/AC-08). Window A of the snap list is the selection: (100, H − 300, 300, 200) in local
// points, as in the overlay tests. The click count of each event is given, as the window server counts it.
// Not covered here, checked on the installed build: the system's double-click speed, which sets that count, and the
// word a double-click on typed text selects. `NSTextView` follows a press in an event loop of its own, which stops the
// main run loop of a test process and so ends it, with exit code 0 (seen with a breakpoint on `exit`).
// Keyboard-exclusive: the text tests read which view has the keyboard.
@Suite("Capture double-click", .serialized, .keyboardExclusive)
@MainActor
struct CaptureDoubleClickTests {
    /// One press and release.
    struct Press: Sendable {
        var down: CGPoint
        var up: CGPoint
        var count: Int

        init(_ down: CGPoint, to up: CGPoint? = nil, count: Int) {
            self.down = down
            self.up = up ?? down
            self.count = count
        }
    }

    struct Sequence: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var presses: [Press]
        /// The selection's origin and size afterwards, its y counted down from the top of the screen.
        var selection = CGRect(x: 100, y: 100, width: 300, height: 200)
    }

    /// Sends presses whose y counts down from the top of the screen.
    private func press(_ presses: [Press], in panel: NSWindow) throws {
        let height = try primaryScreen().frame.height
        for press in presses {
            let down = NSPoint(x: press.down.x, y: height - press.down.y)
            let up = NSPoint(x: press.up.x, y: height - press.up.y)
            try send(.leftMouseDown, at: down, to: panel, clickCount: press.count)
            if up != down { try send(.leftMouseDragged, at: up, to: panel, clickCount: press.count) }
            try send(.leftMouseUp, at: up, to: panel, clickCount: press.count)
        }
    }

    @Test("a double-click inside the selection is reported once, and a point or two of movement in it moves nothing")
    func doubleClickLeavesTheSelection() throws {
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        let selection = try #require(log.frames.last)

        try press([
            Press(CGPoint(x: 200, y: 200), to: CGPoint(x: 202, y: 200), count: 1),
            Press(CGPoint(x: 202, y: 200), to: CGPoint(x: 202, y: 201), count: 2),
        ], in: panel)

        #expect(log.doubleClicks == 1)
        #expect(log.frames.last == selection, "the crop is the selection before the first click")
        #expect(log.changes.last == selection, "and the toolbar is back at it")
    }

    @Test("a third click in a row is not a second double-click")
    func tripleClickIsOneDoubleClick() throws {
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        try press((1...3).map { Press(CGPoint(x: 200, y: 200), count: $0) }, in: panel)
        #expect(log.doubleClicks == 1)
    }

    @Test("what is not two clicks inside the selection is no double-click", arguments: [
        Sequence(testDescription: "two clicks too far apart in time", presses: [
            Press(CGPoint(x: 200, y: 200), count: 1), Press(CGPoint(x: 200, y: 200), count: 1),
        ]),
        Sequence(testDescription: "the second press is a drag, which moves the selection", presses: [
            Press(CGPoint(x: 200, y: 200), count: 1),
            Press(CGPoint(x: 200, y: 200), to: CGPoint(x: 220, y: 200), count: 2),
        ], selection: CGRect(x: 120, y: 100, width: 300, height: 200)),
        Sequence(testDescription: "the first press is a drag", presses: [
            Press(CGPoint(x: 200, y: 200), to: CGPoint(x: 220, y: 200), count: 1),
            Press(CGPoint(x: 220, y: 200), count: 2),
        ], selection: CGRect(x: 120, y: 100, width: 300, height: 200)),
        Sequence(testDescription: "both clicks on the window beside the selection: the first one selects it", presses: [
            Press(CGPoint(x: 700, y: 200), count: 1), Press(CGPoint(x: 700, y: 200), count: 2),
        ], selection: CGRect(x: 600, y: 100, width: 300, height: 200)),
    ])
    func otherPressesAreNoDoubleClick(sequence: Sequence) throws {
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        try press(sequence.presses, in: panel)
        #expect(log.doubleClicks == 0)
        let screen = try primaryScreen().frame
        let expected = CGRect(
            x: screen.minX + sequence.selection.minX, y: screen.maxY - sequence.selection.maxY,
            width: sequence.selection.width, height: sequence.selection.height
        )
        #expect(log.frames.last == expected)
    }

    @Test("with the Number tool a double-click places no number and leaves what Redo can restore")
    func doubleClickPlacesNoNumber() throws {
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .number, color: .red, width: 2)
        try press([Press(CGPoint(x: 150, y: 150), count: 1), Press(CGPoint(x: 300, y: 250), count: 1)], in: panel)
        controller.undoAnnotation()
        let kept = controller.currentAnnotations
        #expect(kept.count == 1)

        try press([Press(CGPoint(x: 200, y: 200), count: 1), Press(CGPoint(x: 200, y: 200), count: 2)], in: panel)

        #expect(log.doubleClicks == 1)
        #expect(controller.currentAnnotations == kept)
        #expect(controller.annotationHistory == CaptureAnnotationHistory(canUndo: true, canRedo: true))
    }

    @Test("when the host does not take the double-click its clicks are two clicks")
    func refusedDoubleClickIsTwoClicks() throws {
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        log.acceptsDoubleClick = false
        controller.annotationSettings = CaptureAnnotationSettings(tool: .number, color: .red, width: 2)
        try press([Press(CGPoint(x: 200, y: 200), count: 1), Press(CGPoint(x: 200, y: 200), count: 2)], in: panel)
        #expect(log.doubleClicks == 0)
        #expect(controller.currentAnnotations.count == 2)
    }

    // The second press lands in the input the first one opened, or beside it when the pointer moved up or left of it.
    @Test("with the Text tool a double-click leaves no input open and adds the text typed before it",
          arguments: [CGPoint(x: 200, y: 200), CGPoint(x: 196, y: 196)])
    func doubleClickLeavesNoTextInput(second: CGPoint) throws {
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 2)
        try press([Press(CGPoint(x: 120, y: 120), count: 1)], in: panel)
        try type("Hi", into: panel)

        try press([Press(CGPoint(x: 200, y: 200), count: 1)], in: panel)
        #expect(panel.firstResponder is CaptureTextInput, "the first click opens an input")
        try press([Press(second, count: 2)], in: panel)

        #expect(log.doubleClicks == 1)
        #expect(!(panel.firstResponder is CaptureTextInput))
        #expect(controller.currentAnnotations.map(\.shape) == [
            .text(origin: CGPoint(x: 120, y: try primaryScreen().frame.height - 120), text: "Hi"),
        ])
    }

    @Test("a double-click on an open input is the overlay's only while nothing is typed")
    func doubleClickOnTypedTextIsTheTexts() throws {
        let (controller, panel, _) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 6)
        try press([Press(CGPoint(x: 120, y: 120), count: 1)], in: panel)
        let input = try #require(panel.firstResponder as? CaptureTextInput)
        let second = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 125, y: try primaryScreen().frame.height - 125), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
            eventNumber: 1, clickCount: 2, pressure: 1
        ))
        #expect(input.isOverlayDoubleClick(second))
        try type("Hello there", into: panel)
        #expect(!input.isOverlayDoubleClick(second))
    }
}
