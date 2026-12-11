import AppKit
import Foundation
import Testing
import JustSnapCapture
import JustSnapCaptureTestSupport
import JustSnapCaptureUI

// Annotations through the capture flow's public interface: the settings of a capture, what a selection keeps
// of them, and the PNG that Copy and Save take. The display is the primary screen with a white frozen frame at
// its real pixel size, so crops are real images; strokes lie on whole points, so their pixels are exact at
// either scale. Selections are made with the events of a real drag.
// Keyboard-exclusive: the overlays take the keyboard.
@Suite("Capture annotation flow", .serialized, .keyboardExclusive)
@MainActor
struct CaptureAnnotationFlowTests {
    private static let blue = [45, 132, 196, 255]
    private static let white = [255, 255, 255, 255]

    // capture-annotation::REQ-001/AC-05
    @Test("a new selection keeps the chosen colour and width, and a new capture starts from the defaults")
    func settingsLastForTheCapture() async throws {
        try await withFlow { flow, handlers in
            #expect(await flow.start(handlers: handlers.value) == .committed)
            #expect(flow.annotationSettings == CaptureAnnotationSettings())
            let overlay = try primaryOverlay()
            try drag(overlay, from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))

            flow.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .purple, width: 5)
            flow.annotationSettings.tool = nil
            try drag(overlay, from: NSPoint(x: 500, y: 500), to: NSPoint(x: 600, y: 600))
            _ = await flow.currentSelectionPNG()

            #expect(flow.annotationSettings == CaptureAnnotationSettings(tool: nil, color: .purple, width: 5))

            flow.annotationSettings.tool = .rectangle
            #expect(await flow.start(handlers: handlers.value) == .committed)
            #expect(flow.annotationSettings == CaptureAnnotationSettings(), "no tool, the default colour, the default width")
        }
    }

    // capture-annotation::REQ-003/AC-01, capture-annotation::REQ-003/AC-02, capture-annotation::REQ-004/AC-01
    @Test("annotations stay where they were drawn when the selection moves, and a new selection discards them")
    func annotationsFollowTheSelectionLifecycle() async throws {
        let scale = Int(try primaryScreen().backingScaleFactor)
        try await withFlow { flow, handlers in
            #expect(await flow.start(handlers: handlers.value) == .committed)
            let overlay = try primaryOverlay()
            try drag(overlay, from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))
            flow.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .blue, width: 2)
            try drag(overlay, from: NSPoint(x: 150, y: 230), to: NSPoint(x: 250, y: 270))
            #expect(handlers.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false))
            #expect(await flow.currentAnnotatedSelectionPNG() != flow.currentSelectionPNG(), "the drawn rectangle is in it")

            // Without a tool the selection moves 20 points to the right; the rectangle stays at x = 150 on the screen.
            flow.annotationSettings.tool = nil
            try drag(overlay, from: NSPoint(x: 200, y: 250), to: NSPoint(x: 220, y: 250))
            let moved = try PNGPixels(png: try #require(await flow.currentAnnotatedSelectionPNG()))

            #expect(moved.width == 200 * scale && moved.height == 100 * scale)
            // The rectangle's left edge is 30 points into the moved selection, at its middle row, 2 points wide.
            #expect(moved.pixel(x: 30 * scale, y: 50 * scale) == Self.blue)
            #expect(moved.pixel(x: 28 * scale - 1, y: 50 * scale) == Self.white)
            #expect(moved.pixel(x: 31 * scale + 1, y: 50 * scale) == Self.white)
            // Where it was relative to the old selection, 50 points in, there is nothing.
            #expect(moved.pixel(x: 50 * scale, y: 50 * scale) == Self.white)

            // A new selection starts the annotations and their history over: this one covers the whole rectangle, so
            // its picture would show it had it been kept.
            try drag(overlay, from: NSPoint(x: 60, y: 150), to: NSPoint(x: 280, y: 290))
            let plain = try #require(await flow.currentSelectionPNG())
            #expect(await flow.currentAnnotatedSelectionPNG() == plain, "nothing is drawn, so the PNG is the capture")
            #expect(handlers.history.last == CaptureAnnotationHistory(canUndo: false, canRedo: false))
            flow.undoAnnotation()
            #expect(await flow.currentAnnotatedSelectionPNG() == plain, "Undo has nothing of the old selection to reach")
        }
    }

    // capture-annotation::REQ-002/AC-03, capture-annotation::REQ-004/AC-01
    @Test(
        "a mosaic or blur shows on the overlay as the produced PNG has it, and the capture stays the frame's own pixels",
        arguments: [CaptureAnnotationTool.mosaic, .blur]
    )
    func effectsShowAsTheyAreOutput(tool: CaptureAnnotationTool) async throws {
        let scale = try primaryScreen().backingScaleFactor
        try await withFlow(stripes: true) { flow, handlers in
            #expect(await flow.start(handlers: handlers.value) == .committed)
            let overlay = try primaryOverlay()
            try drag(overlay, from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))
            flow.annotationSettings = CaptureAnnotationSettings(tool: tool, color: .red, width: 2)
            // The box x 130...250 and y 220...280 in the window's points: a mosaic's blocks are 6 points, from its
            // top left, so their centres lie at x = 133 + 6 i and y = 277 - 6 j.
            try drag(overlay, from: NSPoint(x: 130, y: 280), to: NSPoint(x: 250, y: 220))

            let plain = try PNGPixels(png: try #require(await flow.currentSelectionPNG()))
            let annotated = try PNGPixels(png: try #require(await flow.currentAnnotatedSelectionPNG()))

            var changed = 0
            for column in 0..<19 {
                for row in 0..<9 {
                    let point = NSPoint(x: 133 + 6 * column, y: 277 - 6 * row)
                    let x = Int((point.x - 100 + 0.5) * scale), y = Int((300 - point.y - 0.5) * scale)
                    let shown = try renderedRGBA(overlay, at: point)
                    let output = annotated.pixel(x: x, y: y)
                    for channel in 0..<3 {
                        #expect(abs(Int(shown[channel]) - output[channel]) <= 4, "at \(point): shown \(shown), output \(output)")
                    }
                    #expect([0, 255].contains(plain.pixel(x: x, y: y)[0]), "the capture is the frame's own black and white")
                    if abs(plain.pixel(x: x, y: y)[0] - output[0]) > 40 { changed += 1 }
                }
            }
            #expect(changed > 19 * 9 / 2, "most of the box is not what the frame has")
        }
    }

    // capture-annotation::REQ-002/AC-04, capture-annotation::REQ-002/AC-05, capture-annotation::REQ-004/AC-01: the
    // overlay and the PNG both draw the annotation, so the place it takes must agree. The text engine sets a thin
    // stem a little differently at the overlay's resolution and at the PNG's, so what is compared is the box the ink
    // fills, read a point at a time: the edges of the two boxes lie within a point and a half of each other.
    @Test(
        "text and a number take the same place on the overlay as in the produced PNG",
        arguments: [
            (tool: CaptureAnnotationTool.number, press: NSPoint(x: 200, y: 250), box: CGRect(x: 180, y: 230, width: 40, height: 40)),
            (tool: CaptureAnnotationTool.text, press: NSPoint(x: 150, y: 280), box: CGRect(x: 140, y: 245, width: 60, height: 45)),
        ]
    )
    func textAndNumberTakeTheSamePlace(tool: CaptureAnnotationTool, press: NSPoint, box: CGRect) async throws {
        let scale = Int(try primaryScreen().backingScaleFactor)
        try await withFlow { flow, handlers in
            #expect(await flow.start(handlers: handlers.value) == .committed)
            let overlay = try primaryOverlay()
            try drag(overlay, from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))
            flow.annotationSettings = CaptureAnnotationSettings(tool: tool, color: .red, width: 3)
            try click(overlay, from: press, to: press)
            if tool == .text {
                try typeIntoOverlayInput("Tq", overlay)
                flow.annotationSettings.tool = nil
            }

            let output = try PNGPixels(png: try #require(await flow.currentAnnotatedSelectionPNG()))

            // The green of the frame is 255 and of the red ink 59; a point is ink where it is under 215.
            func inked(_ ink: [(x: Int, y: Int)]) -> (minX: Int, maxX: Int, minY: Int, maxY: Int, count: Int)? {
                guard let first = ink.first else { return nil }
                return ink.reduce((first.x, first.x, first.y, first.y, 0)) {
                    (min($0.0, $1.x), max($0.1, $1.x), min($0.2, $1.y), max($0.3, $1.y), $0.4 + 1)
                }
            }
            var onOverlay: [(x: Int, y: Int)] = [], inPNG: [(x: Int, y: Int)] = []
            for x in Int(box.minX)..<Int(box.maxX) {
                for y in Int(box.minY)..<Int(box.maxY) {
                    if try renderedRGBA(overlay, at: NSPoint(x: Double(x) + 0.5, y: Double(y) + 0.5))[1] < 215 {
                        onOverlay.append((x, y))
                    }
                    // The point's cell in the PNG: scale × scale pixels, whose rows count from the selection's top (y 300).
                    var green = 0
                    for column in 0..<scale {
                        for row in 0..<scale {
                            green += output.pixel(x: (x - 100) * scale + column, y: (300 - y - 1) * scale + row)[1]
                        }
                    }
                    if green / (scale * scale) < 215 { inPNG.append((x, y)) }
                }
            }
            let shown = try #require(inked(onOverlay), "the overlay shows the annotation")
            let written = try #require(inked(inPNG), "the PNG has the annotation")
            #expect(shown.count >= 40 && written.count >= 40)
            for (name, a, b) in [
                ("left", shown.minX, written.minX), ("right", shown.maxX, written.maxX),
                ("bottom", shown.minY, written.minY), ("top", shown.maxY, written.maxY),
            ] {
                #expect(abs(a - b) <= 1, "the \(name) edge of the ink: overlay \(a), PNG \(b)")
            }
        }
    }

    // The failure mode "Copy or Save is pressed while a text input is open", through the flow's image for them.
    @Test("text still being typed is in the image Copy and Save take, and the input is gone")
    func typedTextIsInTheAnnotatedImage() async throws {
        let scale = try primaryScreen().backingScaleFactor
        try await withFlow { flow, handlers in
            #expect(await flow.start(handlers: handlers.value) == .committed)
            let overlay = try primaryOverlay()
            try drag(overlay, from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))
            flow.annotationSettings = CaptureAnnotationSettings(tool: .text, color: .red, width: 6)
            try click(overlay, from: NSPoint(x: 150, y: 280), to: NSPoint(x: 150, y: 280))
            try typeIntoOverlayInput("T", overlay)
            let plain = try #require(await flow.currentSelectionPNG())

            let annotated = try #require(await flow.currentAnnotatedSelectionPNG())

            #expect(annotated != plain, "the typed T is in the image")
            let image = try PNGPixels(png: annotated)
            // A T of 24 points hangs from (50, 20) of the selection, so its ink is in 50...66 across and 20...40 down.
            var ink = 0
            for y in 20 * Int(scale)..<40 * Int(scale) {
                for x in 50 * Int(scale)..<66 * Int(scale) where image.pixel(x: x, y: y)[1] < 100 { ink += 1 }
            }
            #expect(ink > 100 * Int(scale * scale) / 4, "\(ink) pixels of the T")
            #expect(!(overlay.firstResponder is NSTextView), "the input was closed by taking the image")
            #expect(handlers.history.last == CaptureAnnotationHistory(canUndo: true, canRedo: false), "and the text is an annotation")
            #expect(await flow.currentSelectionPNG() == plain, "the capture itself is untouched")
        }
    }

    /// Runs a flow and ends it afterwards, so no overlay outlives the test.
    private func withFlow(stripes: Bool = false, _ body: (CaptureFlow, HandlerLog) async throws -> Void) async throws {
        let (flow, _, handlers) = try makeFlow(stripes: stripes)
        do {
            try await body(flow, handlers)
        } catch {
            await flow.end()
            throw error
        }
        await flow.end()
    }

    private func makeFlow(stripes: Bool = false) throws -> (CaptureFlow, FrozenCaptureDisplay, HandlerLog) {
        let screen = try primaryScreen()
        let display = makeWhiteDisplay(id: try displayID(screen), screen: screen, stripes: stripes)
        let flow = CaptureFlow(
            freezer: CaptureFreezeCoordinator(
                permissionChecker: GrantedPermission(),
                capturer: FrozenDisplays(display: display),
                cropper: SRGBPNGCropper()
            ),
            windowListing: NoWindows(),
            displayMonitor: CaptureDisplayMonitor(
                notifications: NotificationCenter(),
                workspaceNotifications: NotificationCenter(),
                readGeometries: { [display.geometry] }
            )
        )
        return (flow, display, HandlerLog())
    }
}

/// The flow's handlers, with the annotation history they were told of kept for reading.
@MainActor
private final class HandlerLog {
    var history: [CaptureAnnotationHistory] = []

    var value: CaptureFlow.Handlers {
        CaptureFlow.Handlers(
            onSelection: { _ in },
            onEscape: {},
            onDisplaysLost: {},
            onSelectionFailed: {},
            onAnnotationHistoryChange: { [self] in history.append($0) }
        )
    }
}

/// A display whose frozen frame is white at the screen's real pixel size, so that a crop of it is a real image.
/// With `stripes` it carries `drawBlackStripes`.
private func makeWhiteDisplay(id: UInt32, screen: NSScreen, stripes: Bool = false) -> FrozenCaptureDisplay {
    let scale = screen.backingScaleFactor
    let width = Int(screen.frame.width * scale)
    let height = Int(screen.frame.height * scale)
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    if stripes { drawBlackStripes(in: context, pixelWidth: width, pixelHeight: height) }
    return FrozenCaptureDisplay(
        geometry: CaptureDisplayGeometry(
            displayID: id,
            logicalX: screen.frame.minX, logicalY: screen.frame.minY,
            logicalWidth: screen.frame.width, logicalHeight: screen.frame.height,
            pixelWidth: width, pixelHeight: height, rotationDegrees: 0
        ),
        frame: FrozenDisplayFrame(image: context.makeImage()!)
    )
}

/// Types into the input that has the keyboard on the overlay, as the keyboard does.
@MainActor
private func typeIntoOverlayInput(_ text: String, _ overlay: NSWindow) throws {
    let input = try #require(overlay.firstResponder as? NSTextInputClient, "an input has the keyboard")
    input.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
}
