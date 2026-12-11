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
/// With `stripes` it has black vertical stripes 4 pixels wide at every 8 pixels from the left.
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
    if stripes {
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        for x in stride(from: 0, to: width, by: 8) {
            context.fill(CGRect(x: x, y: 0, width: 4, height: height))
        }
    }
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
