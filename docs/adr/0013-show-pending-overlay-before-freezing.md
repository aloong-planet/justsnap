# ADR-0013: Show the pending overlay before freezing, letting the mouse through

- Status: Accepted (2026-12-11)

## Context

Freezing every display with ScreenCaptureKit takes long enough to notice, so a capture that shows its overlay only after the freeze feels slow, and the synchronous CoreGraphics capture calls are obsoleted in the macOS 15 SDK. Whatever is on screen before the frame arrives must stay out of it. A window taking the mouse under the pointer makes the app underneath see the pointer leave and drop its tooltips and hover popups before the frame is taken.

## Options

1. **Show a pending overlay with the frozen look on every display as soon as the capture is admitted and freeze at the same time; the pending overlay takes the keyboard but lets the mouse through, and takes the mouse once its frozen frame is attached**
2. A pending overlay that takes the mouse too, or only mouse-moved events, so that a selection can start before the frame — rejected: the app under the pointer drops its hover content as soon as the overlay appears, so captures of tooltips and hover menus lose them.
3. Freeze first and show the overlay afterwards, freezing and drawing faster — rejected: the freeze alone is still a perceptible delay.
4. Keep the overlay out of the frame with `NSWindow.sharingType = .none` — rejected: ScreenCaptureKit handles that property inconsistently, and its behavior was reported to change from macOS 15.
5. Synchronous CoreGraphics capture — rejected: both calls are obsoleted in the macOS 15 SDK.
6. A permanent ScreenCaptureKit stream to take a frame at any time — rejected: it keeps the system recording indicator on and holds resources, against ADR-0010.
7. Build the next overlay panels in advance — deferred: a new panel reaches the screen as fast as a reused one, and reuse must track display changes; reopen when a screen recording shows new panels steadily over one frame (16 ms) late.

## Decision

We adopt **option 1**. Once a capture is admitted, we show on every connected display a pending overlay that dims the live screen as the frozen overlay does, with no loading hint, and start the freeze at the same moment; the freeze excludes JustSnap's own process from its ScreenCaptureKit content snapshot (ADR-0010), so the overlay never enters a frame. Until its frozen frame is attached, the pending overlay takes the keyboard, so `Esc` reaches it, but not the mouse: presses, drags and hover reach the app underneath, the overlay takes the keyboard back after each press, and the snap region follows the pointer by observing its moves. Once the frames pass the geometry recheck, each becomes the layer content of its pending window, windows without a frame are withdrawn, the overlay takes the mouse, and only then do the previous overlay, toolbar, result box and the recorded source windows go. `Esc` or app termination before that leaves the capture, a selection being replaced included, and a late frame is dropped; a failed freeze, an overlay that covers no display or a request no longer valid withdraws the pending overlay and shows the previous selection again as it was.

## Consequences

- Positive: the overlay is on screen a few tens of milliseconds after the shortcut and covers each display from its first frame; dragging never redraws a full frozen frame on the main thread.
- Positive: hover content under the pointer, browser and Electron popups and tooltips included, stays through the freeze and is in the frame.
- Negative: a press or drag made before the frame arrives goes to the app underneath and starts no selection; the window is the freeze time.
- Negative: until the frame replaces it, video and animation keep playing under the dim, and JustSnap windows such as the menu bar panel or a result box show under the overlay.
- Negative: keeping the overlay out of the frame rests entirely on the per-process content filter, which only a signed app can confirm.
- Negative: the pointer keeps the shape the app underneath gives it until the frame.
- Neutral: the overlay looks the same before and after the freeze; no new interface or wording appears.

## Sources

- Installed app, real shortcut to the first overlay frame (Apple M1 Pro, Retina): about 280–570 ms freezing first, about 80–160 ms with the pending overlay; freezing one display takes about 65–200 ms.
- Chrome page under the overlay, macOS 27.2, 2026-12-11: a click passed through took the keyboard (2 of 2) and taking it back on the press restored `Esc` (3 of 3); overlays taking the mouse lost the CSS hover popup in the first sample (installed app; a mouse-only spike, 2 of 2), one taking only the keyboard kept it and the `title` tooltip for 1.3 s (2 of 2).
- Snipaste 2.7.2 capture path, static reverse-engineering report (local material, not in the repository).
- macOS 26.0 SDK `CoreGraphics/CGWindow.h` and `CGDirectDisplay.h`: `SCREEN_CAPTURE_OBSOLETE(10.5,14.0,15.0)`, `SCREEN_CAPTURE_OBSOLETE(10.6,14.4,15.0)`.
- [Apple Developer Forums 808016](https://developer.apple.com/forums/thread/808016): `NSWindowSharingNone` behaves inconsistently in ScreenCaptureKit.
