# Capture module

The screen capture of JustSnap, kept independent of the rest of the app so that another macOS app can take it as a reference, or copy it, to add region capture of its own. Nothing in this folder imports another JustSnap module; it depends only on Apple frameworks (ADR-0021 in `docs/adr/`).

What it does:

- On start, an overlay covers every display at once, then every display is frozen with ScreenCaptureKit. The selection is made on the frozen frames, so video and animations stay as they were when the capture began.
- Until its frozen frame is shown, the overlay takes the keyboard (`Esc` leaves) but lets the mouse through, so tooltips and hover popups of the app under the pointer stay on screen and are in the frozen frame; presses and drags in that time go to that app.
- The capturing app's own windows are never in the frozen frames.
- Hovering highlights the window under the pointer (the Dock strip as one region, the desktop as the whole display); a click takes it, a drag draws a rectangle.
- A confirmed selection has handles: it can be moved and resized until the host locks it, except while an annotation tool is selected.
- The selection is cropped from the frozen frame at its physical pixel size and encoded as an 8-bit sRGB PNG.
- With a tool selected, a drag inside the confirmed selection draws an annotation of that tool (`CaptureAnnotationTool`) on the overlay, except for the Number and Text tools, which act on the press; Undo and Redo walk the annotations, with ⌘Z, ⇧⌘Z and ⌘Y while the overlay has the keyboard. The Number tool places the next number on a press, and the Text tool opens a multi-line input at the press point: it takes the keyboard (its ⌘Z, ⇧⌘Z and ⌘Y edit the typed text, `Esc` drops the text and leaves the capture on screen) and hands it back to the overlay when the text is added. The annotations belong to the selection: a new selection starts them over, and they end with the capture. The crop itself never carries them; `currentAnnotatedSelectionPNG()` draws them into a copy at physical pixel size.
- A double-click inside the confirmed selection, with or without a tool, calls `onDoubleClick` if `acceptsDoubleClick` says so, and leaves the selection and the annotations as they were before its first click; otherwise its clicks act as two clicks. The click that makes the selection is not part of one.
- Displays that disconnect, sleep or change resolution during a capture are dropped one by one; the flow calls `onDisplaysLost` when none is left, or when the confirmed selection's display goes, and the host then ends the capture.
- Starting a capture while one is on screen replaces it only once the new one is frozen and shown; any failure shows the old one again.

## What to copy

| Folder | Target | Contents |
|---|---|---|
| `Sources/JustSnapCapture` | engine, no AppKit | freeze (`CaptureFreezeCoordinator`, `ScreenCaptureKitFrozenDisplayCapturer`), selection and crop (`CaptureSelectionSession`, `SRGBPNGCropper`, `encodeSRGBPNG`), annotations (`CaptureAnnotation`, `CaptureAnnotationScene`, `CaptureAnnotationRenderer`, `CaptureAnnotationBackdrop`, `CaptureAnnotationText`, which lays out text and digits with Core Text), snap regions (`CaptureSnapRegionResolver`), coordinates (`CaptureCoordinateMapper`), screen recording permission (`CoreGraphicsScreenCapturePermissionChecker`, `ScreenCapturePermissionCoordinator`, `UserDefaultsPermissionRequestHistoryStore`) |
| `Sources/JustSnapCaptureUI` | AppKit | `CaptureFlow` (the whole capture, start to confirmed selection), the overlay (`FrozenCaptureOverlayController`, with the text input of the Text tool), the window list (`CoreGraphicsCaptureWindowListing`) and the display monitor (`CaptureDisplayMonitor`) |
| `Tests/JustSnapCaptureTests`, `Tests/JustSnapCaptureUITests` | Swift Testing | the module's tests; the UI tests open real windows |
| `Tests/JustSnapCaptureTestSupport` | test-only | `.keyboardExclusive`, a test trait that keeps tests taking the keyboard from overlapping, also across test targets (see Tests); `PNGPixels`, which reads the pixels of a PNG |
| `Example` | executable | the smallest integration: start a capture, write the selection to a PNG file |

The `JustSnap` prefix of the module names is only this repository's convention; the type names carry no prefix. Copy the two source folders into one or two targets of your own, under any name, and change the `import` lines to match.

## Requirements

- macOS 14.4 or later: the freeze uses `SCShareableContent.currentProcess` to leave the app's own windows out.
- Swift 6 language mode (the code is written for strict concurrency).
- Frameworks: ScreenCaptureKit, CoreGraphics, CoreImage, CoreText, CoreVideo, ImageIO, UniformTypeIdentifiers, AppKit, QuartzCore.
- The Screen Recording permission. Add `NSScreenCaptureUsageDescription` to the app's `Info.plist`. No entitlement is needed for capture, and it works in an App Sandbox. Reading the window list for snap regions needs no permission.
- macOS only lets the app capture after a restart once the permission is granted. `ScreenCapturePermissionCoordinator` walks through this: its first action requests the permission, once, and asks for a restart when the user allows it; after a refusal, each action opens System Settings. Its states are in `ScreenCapturePermissionReadiness`.

## Using it

```swift
let flow = CaptureFlow(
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

let result = await flow.start(handlers: CaptureFlow.Handlers(
    onSelection: { selection in /* selection.png, selection.screenFrame, selection.screen */ },
    onEscape: { Task { await flow.end() } },
    onDisplaysLost: { await flow.end() },
    onSelectionFailed: { await flow.end() }
))
```

`Example/main.swift` is the same as a complete program.

`start` returns once the capture is on screen (`.committed`) or could not be shown. Only one start runs at a time; another returns `.alreadyStarting`.

- `.permissionRequired`: show your permission guidance.
- `.failed`: tell the user the capture failed.
- `.declined`: your own `canCommit` said no.

In these three cases a capture that was already on screen is shown again unchanged.

- `.superseded`: `end()` was called while the displays were freezing. It closed everything, the capture that was on screen included, so nothing is shown.

A committed capture starts without a selection: `confirmedSelection` and `currentSelectionPNG()` are `nil` until the user selects on it.

The hooks of `start` let the host app join the capture without the flow knowing about it:

- `onPresented`: the overlay is up (hide your own panels here).
- `canCommit`: is this capture still wanted now that its frames are frozen?
- `onCommitted`: the new capture replaced the old one. It runs before anything else can run, so retire what belonged to the old capture here.

While a capture is on screen, the host app can:

- `currentSelectionPNG()`: read the crop of the selection as it is after any adjustment still being cropped. It never carries annotations.
- `currentAnnotatedSelectionPNG()`: the same crop with the annotations drawn in at its pixel size, or the crop itself when there are none; text still being typed is added first. A mosaic or blur takes its pixels from the display's frozen frame, so also from outside the selection, and the overlay and this PNG show the same.
- `annotationSettings`: the tool, colour and width the next annotation is drawn with. A capture starts with the defaults (no tool, the first colour, width 2); a new selection keeps what was set. `undoAnnotation()` and `redoAnnotation()` walk the history, and the handlers' `onAnnotationHistoryChange` tells when either has something to do, so the host can enable its buttons.
- `presentAlert(_:onDisplay:)`: show an alert as a sheet of the overlay. A modal alert would land under the overlay, which sits at the screen-saver level.
- `setSelectionEnabled(_:)`: hold the overlay still while a panel such as a save panel is open.
- `lockSelection()`: fix the selection once the host acts on it.
- `end()`: close everything and release the frozen frames.

## Left to the host app

The module has no user-visible text and no toolbar. What a selection is used for (copy, save, send somewhere), the buttons beside it, the alerts and their wording, the permission onboarding screens, and when a capture ends are all the host's. In JustSnap that is `Sources/JustSnapApp/JustSnapApplicationModel.swift`.

## Tests

The UI tests open real windows: run them without touching the Mac and with a hard timeout.

Swift Testing runs suites in parallel, even across test targets. A test that suspends and then reads which window has the keyboard can therefore see a window another test made key in the meantime. Mark every suite whose tests take the keyboard with `.keyboardExclusive` from `JustSnapCaptureTestSupport`, so that no two of them run at the same time; marked suites may be nested. `.serialized` only orders the tests of one suite.
