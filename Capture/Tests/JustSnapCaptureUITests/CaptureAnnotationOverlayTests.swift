import AppKit
import CoreGraphics
import Testing
import JustSnapCapture
import JustSnapCaptureTestSupport
@testable import JustSnapCaptureUI

// Drawing annotations on the overlay (capture-annotation::REQ-002, capture-annotation::REQ-001/AC-06).
// Window A of the snap list is the selection: (100, H − 300, 300, 200) in local points, as in the overlay
// tests. What the overlay shows is read by rendering its layers, so the pixels are what the user sees.
// Not covered here, checked on the installed build: the crosshair cursor over the selection while a tool is
// selected, which only a real pointer shows. (A probe moved the pointer over the selection in a test process, with
// and without a tool, and `NSCursor.currentSystem` stayed the arrow in all three places, also where the cursor rect
// of an open hand applies, so the cursor rects cannot be read from a test.)
// Keyboard-exclusive: the shortcut tests read which window has the keyboard after sending events.
@Suite("Capture annotation overlay", .serialized, .keyboardExclusive)
@MainActor
struct CaptureAnnotationOverlayTests {
    private static let red: [UInt8] = [226, 59, 59, 255]

    // capture-annotation::REQ-002/AC-01, capture-annotation::REQ-002/AC-02
    @Test("with a tool selected a drag inside the selection draws a rectangle and leaves the selection alone")
    func dragInsideDrawsRectangle() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        let selection = log.frames

        try send(.leftMouseDown, at: NSPoint(x: 150, y: height - 250), to: panel)
        try send(.leftMouseDragged, at: NSPoint(x: 250, y: height - 150), to: panel)
        // Shown while the pointer moves: the top edge is on y = H − 150, 6 points wide.
        #expect(try renderedRGBA(panel, at: NSPoint(x: 200, y: height - 150)) == Self.red)
        try send(.leftMouseUp, at: NSPoint(x: 250, y: height - 150), to: panel)

        #expect(try renderedRGBA(panel, at: NSPoint(x: 200, y: height - 150)) == Self.red)
        #expect(try renderedRGBA(panel, at: NSPoint(x: 150, y: height - 200)) == Self.red, "the left edge")
        #expect(try renderedAlpha(panel, at: NSPoint(x: 200, y: height - 200)) == 0, "inside the outline is the frame")
        // Round joins leave the outer corner of a 6 point stroke almost unpainted; mitered ones would cover it.
        #expect(try renderedAlpha(panel, at: NSPoint(x: 147, y: height - 253)) < 64)
        #expect(log.frames == selection, "drawing starts no selection")
        #expect(log.changes.isEmpty, "and adjusts none")
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
    }

    // capture-annotation::REQ-001/AC-04
    @Test("a rectangle is drawn with the colour and width set when it was started, and a later change leaves it alone")
    func colourAndWidthApplyToTheNextAnnotation() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, _) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        try drag(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 250, y: height - 150))

        controller.annotationSettings.color = .blue
        controller.annotationSettings.width = 2
        try drag(panel, from: NSPoint(x: 110, y: height - 290), to: NSPoint(x: 140, y: height - 260))

        // Layers are composited with a little softness at an edge, so the stroke is read by what is clearly in it
        // and clearly outside it. The red top edge is on y = H − 150 and 6 points wide, so the pixel 2 points
        // above its centre line is in it (as is the one 1 point below), and one 4 points above is not. The blue one is on y = H − 260 and 2
        // points wide, so the pixels 2 and 3 points above its centre line are not in it.
        func pixel(_ x: CGFloat, _ y: CGFloat) throws -> [UInt8] {
            try renderedRGBA(panel, at: NSPoint(x: x, y: y))
        }
        for y in [height - 152, height - 151, height - 150, height - 149] {
            let red = try pixel(200, y)
            #expect(red[3] >= 250 && red[0] > 200 && red[1] < 80 && red[2] < 80, "red at \(y): \(red)")
        }
        for y in [height - 155, height - 146] {
            #expect(try pixel(200, y)[3] == 0, "no red at \(y)")
        }
        let blue = try pixel(125, height - 260)
        #expect(blue[3] >= 250 && blue[2] > 150 && blue[0] < 100, "blue on its centre line: \(blue)")
        for y in [height - 263, height - 262, height - 258, height - 257] {
            #expect(try pixel(125, y)[3] == 0, "no blue at \(y)")
        }
    }

    // capture-annotation::REQ-002/AC-02
    @Test("with the pen selected each move of the pointer takes the stroke further, and it shows while the pointer moves")
    func penFollowsEachMove() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .pen, color: .red, width: 6)
        // A zig-zag through (150, H − 150), (200, H − 250), (250, H − 150) and (300, H − 250): its three legs are
        // 6 points wide and cross y = H − 200 at x = 175, 225 and 275. The straight line from the first point to the
        // last would pass the point (190, H − 177), which no leg does.
        let legs = [NSPoint(x: 175, y: height - 200), NSPoint(x: 225, y: height - 200), NSPoint(x: 275, y: height - 200)]
        let chord = NSPoint(x: 190, y: height - 177)

        try send(.leftMouseDown, at: NSPoint(x: 150, y: height - 150), to: panel)
        try send(.leftMouseDragged, at: NSPoint(x: 200, y: height - 250), to: panel)
        try send(.leftMouseDragged, at: NSPoint(x: 250, y: height - 150), to: panel)
        #expect(try renderedRGBA(panel, at: legs[0]) == Self.red, "the first leg shows while the pointer moves")
        #expect(try renderedRGBA(panel, at: legs[1]) == Self.red)
        #expect(try renderedAlpha(panel, at: legs[2]) == 0, "the third leg has not been moved along yet")

        try send(.leftMouseDragged, at: NSPoint(x: 300, y: height - 250), to: panel)
        try send(.leftMouseUp, at: NSPoint(x: 300, y: height - 250), to: panel)

        for leg in legs {
            #expect(try renderedRGBA(panel, at: leg) == Self.red, "on the path at \(leg)")
        }
        #expect(try renderedAlpha(panel, at: chord) == 0)
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
    }

    // capture-annotation::REQ-002/AC-01
    @Test("with a tool selected the selection shows no handles, and shows them again when it is deselected")
    func toolHidesHandles() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, _) = try selectedWindow()
        defer { controller.close() }
        // Just outside the top-left corner: dimmed without a handle, covered by the opaque handle with one.
        let outsideCorner = NSPoint(x: 97.5, y: height - 97.5)
        #expect(try renderedAlpha(panel, at: outsideCorner) == 255)

        controller.annotationSettings.tool = .rectangle
        #expect(try renderedAlpha(panel, at: outsideCorner) < 200)

        controller.annotationSettings.tool = nil
        #expect(try renderedAlpha(panel, at: outsideCorner) == 255)
    }

    // capture-annotation::REQ-002/AC-01
    @Test("with a tool selected a press outside the selection does nothing")
    func pressOutsideDoesNothing() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings.tool = .rectangle
        let selection = log.frames
        let insideBefore = try renderedAlpha(panel, at: NSPoint(x: 250, y: height - 200))
        let outsideBefore = try renderedAlpha(panel, at: NSPoint(x: 700, y: height - 200))

        try drag(panel, from: NSPoint(x: 600, y: height - 300), to: NSPoint(x: 800, y: height - 200))
        try click(panel, from: NSPoint(x: 700, y: height - 200), to: NSPoint(x: 700, y: height - 200))

        #expect(log.frames == selection, "no new selection")
        #expect(log.changes.isEmpty, "the selection is not discarded")
        #expect(log.history.isEmpty, "nothing was drawn")
        #expect(try renderedAlpha(panel, at: NSPoint(x: 250, y: height - 200)) == insideBefore)
        #expect(try renderedAlpha(panel, at: NSPoint(x: 700, y: height - 200)) == outsideBefore)
        #expect(try renderedAlpha(panel, at: NSPoint(x: 800, y: height - 250)) == outsideBefore, "no drawn outline")
    }

    // capture-annotation::REQ-002/AC-06
    @Test("a rectangle under 3 points on a side is dropped when the pointer is released, and Undo never sees it")
    func smallRectangleIsDropped() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)

        try drag(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 152, y: height - 150))

        #expect(try renderedAlpha(panel, at: NSPoint(x: 151, y: height - 200)) == 0)
        #expect(log.history.isEmpty)
    }

    // capture-annotation::REQ-002/AC-07, capture-annotation::REQ-003/AC-01
    @Test("annotations show only inside the selection, and the part outside returns when the selection grows back")
    func annotationsShowOnlyInsideSelection() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, _) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        // Its right edge is on the selection's right edge, x = 400.
        try drag(panel, from: NSPoint(x: 300, y: height - 250), to: NSPoint(x: 400, y: height - 150))
        #expect(try renderedRGBA(panel, at: NSPoint(x: 350, y: height - 150)) == Self.red)
        controller.annotationSettings.tool = nil

        // The right-edge handle moves the selection's edge to x = 320.
        try drag(panel, from: NSPoint(x: 400, y: height - 200), to: NSPoint(x: 320, y: height - 200))

        #expect(try renderedRGBA(panel, at: NSPoint(x: 310, y: height - 150)) == Self.red, "inside the selection")
        let outside = try renderedRGBA(panel, at: NSPoint(x: 350, y: height - 150))
        #expect(outside[0] == 0, "outside the selection only the dimmed frame shows, none of the red")

        try drag(panel, from: NSPoint(x: 320, y: height - 200), to: NSPoint(x: 400, y: height - 200))
        #expect(try renderedRGBA(panel, at: NSPoint(x: 350, y: height - 150)) == Self.red)
    }

    // The failure mode "an annotation wholly outside a moved selection": capture-annotation::REQ-003/AC-01.
    @Test("an annotation wholly outside the selection is kept, hidden, and Undo still reaches it")
    func annotationOutsideSelectionIsKept() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        try drag(panel, from: NSPoint(x: 300, y: height - 250), to: NSPoint(x: 390, y: height - 150))
        controller.annotationSettings.tool = nil

        try drag(panel, from: NSPoint(x: 400, y: height - 200), to: NSPoint(x: 250, y: height - 200))

        #expect(try renderedRGBA(panel, at: NSPoint(x: 350, y: height - 150))[0] == 0, "hidden")
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false), "kept")
        try drag(panel, from: NSPoint(x: 250, y: height - 200), to: NSPoint(x: 400, y: height - 200))
        #expect(try renderedRGBA(panel, at: NSPoint(x: 350, y: height - 150)) == Self.red, "back in view")
        controller.undoAnnotation()
        #expect(try renderedRGBA(panel, at: NSPoint(x: 350, y: height - 150))[0] == 0, "Undo removed it")
    }

    // capture-annotation::REQ-001/AC-06
    @Test("⌘Z undoes, and ⇧⌘Z and ⌘Y redo, while the overlay has the keyboard")
    func shortcutsUndoAndRedo() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        try drag(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 250, y: height - 150))
        let top = NSPoint(x: 200, y: height - 150)
        panel.makeKey()
        #expect(panel.isKeyWindow)

        try pressKey("z", modifiers: [.command], in: panel)
        #expect(try renderedAlpha(panel, at: top) == 0, "⌘Z")
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: false, canRedo: true))

        try pressKey("z", modifiers: [.command, .shift], in: panel)
        #expect(try renderedRGBA(panel, at: top) == Self.red, "⇧⌘Z")

        try pressKey("z", modifiers: [.command], in: panel)
        try pressKey("y", modifiers: [.command], in: panel)
        #expect(try renderedRGBA(panel, at: top) == Self.red, "⌘Y")
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
    }

    // The failure mode "the save panel or an alert is open over the overlay".
    @Test("while the overlay is held still the shortcuts leave the annotations alone, and a press draws nothing")
    func heldOverlayTakesNoAnnotationInput() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        try drag(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 250, y: height - 150))
        panel.makeKey()
        let history = log.history

        controller.setSelectionEnabled(false)
        panel.makeKey()
        try pressKey("z", modifiers: [.command], in: panel)
        try drag(panel, from: NSPoint(x: 300, y: height - 250), to: NSPoint(x: 380, y: height - 150))

        #expect(try renderedRGBA(panel, at: NSPoint(x: 200, y: height - 150)) == Self.red, "Undo did nothing")
        #expect(try renderedAlpha(panel, at: NSPoint(x: 340, y: height - 150)) == 0, "no second rectangle")
        #expect(log.history == history)
    }

    // The failure mode "the save panel or an alert is open over the overlay": the redo shortcuts as well as ⌘Z. They share
    // a guard with ⌘Z but are separate branches of the shortcut handling, so each is read on its own.
    @Test(
        "while the overlay is held still ⇧⌘Z and ⌘Y redo nothing, and they redo again once it is released",
        arguments: [("z", true), ("y", false)]
    )
    func heldOverlayRedoesNothing(key: String, shift: Bool) throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        try drag(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 250, y: height - 150))
        let top = NSPoint(x: 200, y: height - 150)
        panel.makeKey()
        try pressKey("z", modifiers: [.command], in: panel)
        #expect(try renderedAlpha(panel, at: top) == 0, "undone while the overlay is free")
        let history = log.history
        let modifiers: NSEvent.ModifierFlags = shift ? [.command, .shift] : [.command]

        controller.setSelectionEnabled(false)
        panel.makeKey()
        try pressKey(key, modifiers: modifiers, in: panel)

        #expect(try renderedAlpha(panel, at: top) == 0, "the rectangle is still undone")
        #expect(log.history == history, "and Undo and Redo were told of nothing")

        controller.setSelectionEnabled(true)
        panel.makeKey()
        try pressKey(key, modifiers: modifiers, in: panel)
        #expect(try renderedRGBA(panel, at: top) == Self.red, "released, the same key redoes it")
    }

    // capture-annotation::REQ-002, "applies ... including after an operation has started".
    @Test("after the selection is locked drawing, Undo and Redo still work")
    func drawingWorksOnALockedSelection() throws {
        let height = try primaryScreen().frame.height
        let (controller, panel, log) = try selectedWindow()
        defer { controller.close() }
        controller.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 6)
        controller.lockSelection()

        try drag(panel, from: NSPoint(x: 150, y: height - 250), to: NSPoint(x: 250, y: height - 150))
        #expect(try renderedRGBA(panel, at: NSPoint(x: 200, y: height - 150)) == Self.red)
        controller.undoAnnotation()
        #expect(try renderedAlpha(panel, at: NSPoint(x: 200, y: height - 150)) == 0)
        controller.redoAnnotation()
        #expect(try renderedRGBA(panel, at: NSPoint(x: 200, y: height - 150)) == Self.red)
        #expect(log.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
    }
}
