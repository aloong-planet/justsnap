# ADR-0015: Show model results inside the capture overlay instead of a result window

- Status: Accepted (2026-12-11)

## Context

Opening a separate result window after "Extract" or "Translate" takes the user away from the capture, to another window that shows the image and the result. Keeping the result on the capture screen means the overlay and its frozen frames live longer, and the overlay covers the screen while the result is read.

## Options

1. **Keep the overlay, the selection and the toolbar once an operation starts, stream the result into a result box above the overlay, and close everything together when the capture ends; no separate result window**
2. Keep the separate result window — rejected: the user still has to leave the capture, the problem to be solved.
3. Leave the result box on screen as a floating window after the overlay closes — rejected: it keeps part of a separate window's lifetime and needs its own level, coexistence of several boxes, whether the next capture includes it, and whether requests continue in the background.
4. Keep only the selected display's overlay once an operation starts and free the others — rejected: a click on another display takes the keyboard from the capture, and `Esc` and ⌘C need a click back first.
5. Release the frozen frames once the selection is cropped — rejected: the overlay that shows them stays until the capture ends.

## Decision

We adopt **option 1**. Once text extraction or translation starts, we lock the selection, keep the toolbar and stream the result into one result box that is separate from the selection. Every display's overlay and frozen frame, and the display-change monitoring, stay until the capture ends; closing it closes the result box, and ending it while a request runs cancels the request.

## Consequences

- Positive: the result sits beside the image it came from, and the app has no result-window lifetime to maintain.
- Negative: other apps cannot be used while a result is read and a request cannot continue in the background; the user copies the result or leaves the capture and reads it in history.
- Negative: not yet verified: memory held by full-resolution frames of all displays until the capture ends.
- Negative: not yet verified: selecting text and ⌘C in the result box inside a non-activating `.screenSaver`-level panel, and the box staying above the overlay, on a signed installed build.
- Neutral: the capture screen shows only the translation; the sentence-by-sentence pairing of source and translation stays in the history detail.

## Sources

- Requirements alignment with the user, 2026-11-03: options 2, 3 and 4 were the user's choices.
- Feishu's behavior as the user described it; no public description of its capture text extraction and translation was found, and its implementation was not read.
