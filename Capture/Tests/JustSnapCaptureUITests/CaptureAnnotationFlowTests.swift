import AppKit
import Foundation
import ImageIO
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
            let moved = try pixels(of: try #require(await flow.currentAnnotatedSelectionPNG()))

            #expect(moved.width == 200 * scale && moved.height == 100 * scale)
            // The rectangle's left edge is 30 points into the moved selection, at its middle row, 2 points wide.
            #expect(moved.pixel(x: 30 * scale, y: 50 * scale) == Self.blue)
            #expect(moved.pixel(x: 28 * scale - 1, y: 50 * scale) == Self.white)
            #expect(moved.pixel(x: 31 * scale + 1, y: 50 * scale) == Self.white)
            // Where it was relative to the old selection, 50 points in, there is nothing.
            #expect(moved.pixel(x: 50 * scale, y: 50 * scale) == Self.white)

            // A new selection starts the annotations and their history over.
            try drag(overlay, from: NSPoint(x: 500, y: 500), to: NSPoint(x: 600, y: 600))
            let plain = try #require(await flow.currentSelectionPNG())
            #expect(await flow.currentAnnotatedSelectionPNG() == plain, "nothing is drawn, so the PNG is the capture")
            #expect(handlers.history.last == CaptureAnnotationHistory(canUndo: false, canRedo: false))
            flow.undoAnnotation()
            #expect(await flow.currentAnnotatedSelectionPNG() == plain, "Undo has nothing of the old selection to reach")
        }
    }

    // capture-annotation::REQ-004/AC-02: the Capture itself never carries what is drawn.
    @Test("the capture that actions other than Copy and Save use is the same with and without annotations")
    func captureStaysWithoutAnnotations() async throws {
        try await withFlow { flow, handlers in
            #expect(await flow.start(handlers: handlers.value) == .committed)
            let overlay = try primaryOverlay()
            try drag(overlay, from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))
            let before = try #require(await flow.currentSelectionPNG())

            flow.annotationSettings = CaptureAnnotationSettings(tool: .rectangle, color: .red, width: 4)
            try drag(overlay, from: NSPoint(x: 150, y: 230), to: NSPoint(x: 250, y: 270))

            #expect(await flow.currentSelectionPNG() == before)
            #expect(flow.confirmedSelection?.png == before)
            #expect(await flow.currentAnnotatedSelectionPNG() != before)
        }
    }

    /// Runs a flow and ends it afterwards, so no overlay outlives the test.
    private func withFlow(_ body: (CaptureFlow, HandlerLog) async throws -> Void) async throws {
        let (flow, _, handlers) = try makeFlow()
        do {
            try await body(flow, handlers)
        } catch {
            await flow.end()
            throw error
        }
        await flow.end()
    }

    private func makeFlow() throws -> (CaptureFlow, FrozenCaptureDisplay, HandlerLog) {
        let screen = try primaryScreen()
        let display = makeWhiteDisplay(id: try displayID(screen), screen: screen)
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

private struct PixelGrid {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    func pixel(x: Int, y: Int) -> [Int] {
        let offset = (y * width + x) * 4
        return bytes[offset..<offset + 4].map(Int.init)
    }
}

/// A decoded PNG, rows counted from the top.
private func pixels(of png: Data) throws -> PixelGrid {
    let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    var buffer = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(
        data: &buffer, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return PixelGrid(width: image.width, height: image.height, bytes: buffer)
}
