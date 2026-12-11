# ADR-0010: Freeze every display when a capture is triggered, then select

- Status: Accepted (2026-08-25)

## Context

Video, animation, loading states and fast-changing interfaces can change while the user drags a selection, so a capture taken on release can differ from what the user saw when starting it. Capturing every display up front costs memory for a moment and needs a clear lifetime for the frames.

## Options

1. **Capture and freeze every display when the capture is triggered, and crop the selection from the frozen frames**
2. Capture the display where the drag starts — rejected: the screen can still change between the trigger and the drag.
3. Capture the screen after the mouse is released — rejected: the image may not be the animation frame the user selected from.

## Decision

We adopt **option 1**. Triggering a capture freezes the current frame of every display at once, without hiding JustSnap's windows or waiting for window animations, and every selection is cropped from the frozen frame of its display, never from a new capture of the live screen. The freeze takes the current process and the displays from one ScreenCaptureKit content snapshot and excludes the current process; when that snapshot cannot resolve both, one global snapshot is used for the whole batch, and when the current process cannot be resolved at all the capture fails rather than include JustSnap's own windows. Displays freeze independently: one that fails, disconnects or changes geometry becomes unusable while the others stay selectable, and the capture ends only when none is left. There is no countdown or delayed capture.

## Consequences

- Positive: captures of animation and video match the moment of the trigger, and the selection preview never drifts from the final image.
- Positive: selecting needs no continuous screen recording and no second capture when the mouse is released.
- Negative: every trigger holds full-resolution frames of all displays for a while, a memory peak on high-resolution multi-display setups.
- Negative: relying on `SCShareableContent.currentProcess` sets the minimum system to macOS 14.4.
- Negative: HDR or Display P3 content written as the 8-bit SDR sRGB image of the v1-core spec can look slightly different from the screen in very bright areas and some colours.
- Neutral: the freeze is not all-or-nothing across displays; the user may see a display that cannot be selected and still finish on the others.
- Neutral: the freeze changes only JustSnap's selection view; other apps keep running and playing.

## Sources

- The v1 requirements alignment with the user, 2026-08-25 (local working record, not in the repository).
