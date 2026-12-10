// The smallest app that uses the capture module: it starts a capture as soon as it launches, writes the first
// selection to a PNG file and quits; Escape quits without writing. It imports nothing but the module and AppKit.
//
//     swift run JustSnapCaptureExample [output.png]
//
// The process that runs it needs the Screen Recording permission (System Settings › Privacy & Security), and
// after granting it, a restart of that process.

import AppKit
import JustSnapCapture
import JustSnapCaptureUI

@MainActor
final class ExampleCapture {
    private let output: URL
    private let flow = CaptureFlow(
        freezer: CaptureFreezeCoordinator(
            permissionChecker: CoreGraphicsScreenCapturePermissionChecker(),
            capturer: ScreenCaptureKitFrozenDisplayCapturer(),
            cropper: SRGBPNGCropper()
        ),
        windowListing: CoreGraphicsCaptureWindowListing(),
        displayMonitor: CaptureDisplayMonitor(
            notifications: .default,
            workspaceNotifications: NSWorkspace.shared.notificationCenter,
            readGeometries: CaptureDisplayMonitor.liveGeometries
        )
    )

    init(output: URL) {
        self.output = output
    }

    func run() async {
        let result = await flow.start(handlers: CaptureFlow.Handlers(
            onSelection: { [weak self] selection in
                guard let self else { return }
                Task { await self.save(selection) }
            },
            onEscape: { [weak self] in
                Task { await self?.quit("Cancelled.") }
            },
            onDisplaysLost: { [weak self] in
                await self?.quit("The displays changed.")
            },
            onSelectionFailed: { [weak self] in
                await self?.quit("The selection could not be cropped.")
            }
        ))
        switch result {
        case .committed:
            break
        case .permissionRequired:
            CoreGraphicsScreenCapturePermissionChecker().requestScreenCaptureAccess()
            await quit("Allow Screen Recording for this process, restart it, and run it again.")
        case .failed, .declined, .superseded, .alreadyStarting:
            await quit("The capture could not start.")
        }
    }

    private func save(_ selection: CaptureFlow.ConfirmedSelection) async {
        // Fix the selection while it is written.
        flow.lockSelection()
        do {
            try selection.png.write(to: output)
            await quit("Wrote \(selection.pixelRect.width)×\(selection.pixelRect.height) px to \(output.path).")
        } catch {
            await quit("Could not write \(output.path): \(error.localizedDescription)")
        }
    }

    private func quit(_ message: String) async {
        await flow.end()
        print(message)
        NSApplication.shared.terminate(nil)
    }
}

let arguments = CommandLine.arguments.dropFirst()
let output = URL(fileURLWithPath: arguments.first ?? "capture.png")
let application = NSApplication.shared
// No Dock icon or menu bar: the overlay is the whole interface.
application.setActivationPolicy(.accessory)
let capture = ExampleCapture(output: output)
Task { await capture.run() }
application.run()
