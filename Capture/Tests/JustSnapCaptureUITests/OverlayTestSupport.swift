import AppKit
import CoreGraphics
import JustSnapCapture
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
func send(_ type: NSEvent.EventType, at point: NSPoint, to window: NSWindow) throws {
    window.sendEvent(try #require(NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil,
        eventNumber: 1, clickCount: 1, pressure: 1
    )))
}

/// Presses, drags once and releases, as a pointer drag arrives.
@MainActor
func drag(_ window: NSWindow, from start: NSPoint, to end: NSPoint) throws {
    try send(.leftMouseDown, at: start, to: window)
    try send(.leftMouseDragged, at: end, to: window)
    try send(.leftMouseUp, at: end, to: window)
}
