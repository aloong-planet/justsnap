import AppKit
import CoreGraphics
import JustSnapCapture
import JustSnapCaptureUI
import Testing

// Overlay windows and pointer events shared by the overlay and capture-flow tests.

@MainActor
func visibleOverlays() -> [NSWindow] {
    NSApp.windows.filter { $0.isVisible && $0.level == .screenSaver }
}

func makeDisplay(
    id: UInt32,
    screen: NSScreen,
    pixelScale: CGFloat? = nil
) -> FrozenCaptureDisplay {
    let context = CGContext(
        data: nil,
        width: 2,
        height: 2,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return FrozenCaptureDisplay(
        geometry: CaptureDisplayGeometry(
            displayID: id,
            logicalX: screen.frame.minX,
            logicalY: screen.frame.minY,
            logicalWidth: screen.frame.width,
            logicalHeight: screen.frame.height,
            pixelWidth: pixelScale.map { Int(screen.frame.width * $0) } ?? 2,
            pixelHeight: pixelScale.map { Int(screen.frame.height * $0) } ?? 2,
            rotationDegrees: 0
        ),
        frame: FrozenDisplayFrame(image: context.makeImage()!)
    )
}

@MainActor
func primaryScreen() throws -> NSScreen {
    try #require(NSScreen.screens.first)
}

func displayID(_ screen: NSScreen) throws -> UInt32 {
    try #require(
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    )
}

@MainActor
func primaryOverlay() throws -> NSWindow {
    let screen = try primaryScreen()
    return try #require(visibleOverlays().first { $0.frame == screen.frame })
}

@MainActor
func send(_ type: NSEvent.EventType, at point: NSPoint, to window: NSWindow, clickCount: Int = 1) throws {
    window.sendEvent(try #require(NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil,
        eventNumber: 1, clickCount: clickCount, pressure: 1
    )))
}

/// Presses, drags once and releases, as a pointer drag arrives.
@MainActor
func drag(_ window: NSWindow, from start: NSPoint, to end: NSPoint) throws {
    try send(.leftMouseDown, at: start, to: window)
    try send(.leftMouseDragged, at: end, to: window)
    try send(.leftMouseUp, at: end, to: window)
}

func twoWindowResolver() -> CaptureSnapRegionResolver {
    resolver(windows: [
        CGRect(x: 100, y: 100, width: 300, height: 200),
        CGRect(x: 600, y: 100, width: 300, height: 200),
    ])
}

func resolver(windows bounds: [CGRect]) -> CaptureSnapRegionResolver {
    let windows = bounds.map {
        CaptureWindowSnapshotEntry(ownerProcessID: 4242, layer: 0, alpha: 1, isOnScreen: true, bounds: $0)
    }
    return CaptureSnapRegionResolver(
        snapshot: CaptureWindowSnapshot(windows: windows, dockProcessID: nil),
        excludedProcessID: ProcessInfo.processInfo.processIdentifier
    )
}

@MainActor
func click(_ window: NSWindow, from down: NSPoint, to up: NSPoint) throws {
    try send(.leftMouseDown, at: down, to: window)
    try send(.leftMouseUp, at: up, to: window)
}

/// Red, green, blue and alpha the overlay renders at one point of its window.
@MainActor
func renderedRGBA(_ window: NSWindow, at point: NSPoint) throws -> [UInt8] {
    let layer = try #require(window.contentView?.layer)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(
        data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.translateBy(x: -point.x, y: -point.y)
    layer.render(in: context)
    let data = try #require(context.data)
    return (0..<4).map { data.load(fromByteOffset: $0, as: UInt8.self) }
}

/// Alpha the overlay renders at one point of its window.
@MainActor
func renderedAlpha(_ window: NSWindow, at point: NSPoint) throws -> UInt8 {
    try renderedRGBA(window, at: point)[3]
}

/// Selections made on an overlay, collected by reference so tests can read them after events.
@MainActor
final class SelectionLog {
    var frames: [CGRect] = []
    /// Frames reported while a confirmed selection is adjusted; `nil` when a press outside discards it.
    var changes: [CGRect?] = []
    /// What Undo and Redo could do, each time it changed.
    var history: [CaptureAnnotationHistory] = []
    /// How many times the overlay asked for the capture to end (`Esc`).
    var cancels = 0
    /// What the overlay is told when it asks whether a double-click means something now.
    var acceptsDoubleClick = true
    var doubleClicks = 0
}

/// A committed overlay on the primary display with the two-window snap regions attached.
@MainActor
func committedSnapOverlay(
    pixelScale: CGFloat? = nil
) throws -> (FrozenCaptureOverlayController, NSWindow, SelectionLog) {
    let screen = try primaryScreen()
    let log = SelectionLog()
    let controller = FrozenCaptureOverlayController()
    let presented = controller.presentPending(
        onSelection: { log.frames.append($0.screenFrame) },
        onCancel: { log.cancels += 1 },
        onSelectionChanging: { frame, _ in log.changes.append(frame) },
        onAnnotationHistoryChange: { log.history.append($0) },
        acceptsDoubleClick: { log.acceptsDoubleClick },
        onDoubleClick: { log.doubleClicks += 1 }
    )
    #expect(presented)
    let committed = controller.commit(displays: [
        makeDisplay(id: try displayID(screen), screen: screen, pixelScale: pixelScale)
    ])
    #expect(committed)
    controller.attachSnapRegions(twoWindowResolver())
    return (controller, try primaryOverlay(), log)
}

// Test doubles for the capture flow's boundaries, shared by the flow tests.

struct GrantedPermission: ScreenCapturePermissionChecking {
    func hasScreenCaptureAccess() -> Bool { true }
}

struct FrozenDisplays: FrozenDisplayCapturing {
    let display: FrozenCaptureDisplay

    func captureFrozenDisplays() async throws(CaptureDiscoveryError) -> FrozenDisplayBatch {
        FrozenDisplayBatch(displays: [display], failures: [])
    }
}

struct NoWindows: CaptureWindowListing {
    func captureWindowSnapshot() async -> CaptureWindowSnapshot? { nil }
}

/// Types text into the key window's first responder, as the keyboard does: through its text input interface.
@MainActor
func type(_ text: String, into window: NSWindow) throws {
    let responder = try #require(window.firstResponder as? NSTextInputClient, "an input has the keyboard")
    responder.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
}

/// An overlay with window A selected, the pixel scale of the screen so that handles exist.
@MainActor
func selectedWindow() throws -> (FrozenCaptureOverlayController, NSWindow, SelectionLog) {
    let (controller, panel, log) = try committedSnapOverlay(pixelScale: try primaryScreen().backingScaleFactor)
    let height = try primaryScreen().frame.height
    try click(panel, from: NSPoint(x: 250, y: height - 200), to: NSPoint(x: 250, y: height - 200))
    #expect(log.frames.count == 1)
    return (controller, panel, log)
}

/// A key press, delivered as the application delivers it: through `NSApp` to the key window. `Esc` is "\u{1b}" and
/// Return "\r".
@MainActor
func pressKey(_ key: String, modifiers: NSEvent.ModifierFlags = [], in window: NSWindow) throws {
    let keyCodes: [String: UInt16] = ["z": 6, "y": 16, "\u{1b}": 53, "\r": 36]
    let keyCode = try #require(keyCodes[key])
    let event = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
        characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode
    ))
    NSApp.sendEvent(event)
}
