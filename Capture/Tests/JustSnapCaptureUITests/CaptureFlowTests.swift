import AppKit
import Foundation
import Testing
import JustSnapCapture
import JustSnapCaptureTestSupport
import JustSnapCaptureUI

// The flow through its public interface, on the primary display with an injected freeze and display list.
// Not covered here: after a replacement, a change of the display the previous selection was on, with another
// display still covered, must drop only that display (v1-core::REQ-001/AC-02); it needs two displays.
// Keyboard-exclusive: the overlays take the keyboard.
@Suite("Capture flow", .serialized, .keyboardExclusive)
@MainActor
struct CaptureFlowTests {
    @Test("a capture that replaces another starts without a selection")
    func replacementStartsWithoutSelection() async throws {
        let screen = try primaryScreen()
        let display = makeDisplay(id: try displayID(screen), screen: screen, pixelScale: screen.backingScaleFactor)
        let flow = CaptureFlow(
            freezer: CaptureFreezeCoordinator(
                permissionChecker: GrantedPermission(),
                capturer: FrozenDisplays(display: display),
                cropper: NumberedCrops()
            ),
            windowListing: NoWindows(),
            displayMonitor: CaptureDisplayMonitor(
                notifications: NotificationCenter(),
                workspaceNotifications: NotificationCenter(),
                readGeometries: { [display.geometry] }
            )
        )
        let handlers = CaptureFlow.Handlers(
            onSelection: { _ in },
            onEscape: {},
            onDisplaysLost: {},
            onSelectionFailed: {}
        )

        #expect(await flow.start(handlers: handlers) == .committed)
        try drag(try primaryOverlay(), from: NSPoint(x: 100, y: 200), to: NSPoint(x: 300, y: 300))
        #expect(await flow.currentSelectionPNG() == Data("crop 1".utf8))
        #expect(flow.confirmedSelection != nil)

        #expect(await flow.start(handlers: handlers) == .committed)
        #expect(flow.confirmedSelection == nil)
        #expect(await flow.currentSelectionPNG() == nil)
        await flow.end()
    }
}

private struct GrantedPermission: ScreenCapturePermissionChecking {
    func hasScreenCaptureAccess() -> Bool { true }
}

private struct FrozenDisplays: FrozenDisplayCapturing {
    let display: FrozenCaptureDisplay

    func captureFrozenDisplays() async throws(CaptureDiscoveryError) -> FrozenDisplayBatch {
        FrozenDisplayBatch(displays: [display], failures: [])
    }
}

/// Each crop is "crop N", N counting the crops made.
private actor NumberedCrops: CaptureImageCropping {
    private var count = 0

    func cropPNG(frame: FrozenDisplayFrame, displayID: UInt32, pixelRect: PixelRect) async throws -> Data {
        count += 1
        return Data("crop \(count)".utf8)
    }
}

private struct NoWindows: CaptureWindowListing {
    func captureWindowSnapshot() async -> CaptureWindowSnapshot? { nil }
}
