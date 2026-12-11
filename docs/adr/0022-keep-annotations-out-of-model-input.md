# ADR-0022: Keep annotations out of model input and history

- Status: Accepted (2026-12-11)

## Context

Users annotate a capture (shapes, lines, pen strokes, mosaic, blur, text, numbers) before copying or saving it, and the same selection can then be sent to the vision model for text extraction or translation. The model reads whatever pixels it receives, so marks drawn over text can hide or corrupt what it extracts. A new operation stores the image it sends as the record's managed capture file, and a historical rerun sends that stored image again.

## Options

1. **Send the model, and store in history, only the unannotated capture; put annotations only into the image that Copy and Save produce**
2. Let mosaic and blur reach the model and history, keeping the other annotations out — rejected: it breaks the rule that the model receives the original capture, and the user asked that annotations not affect extraction or translation, without excepting any tool.
3. Send the annotated image everywhere — rejected: annotations over text change what is extracted and translated, which the user ruled out.

## Decision

We adopt **option 1**. Text extraction, screenshot translation, the managed capture file a new operation writes, and every rerun use the capture without annotations, whatever annotations are on screen when the operation starts. Annotations exist only in the capture session and in the PNG that Copy and Save produce; they are never persisted.

## Consequences

- Positive: extraction and translation results do not depend on what the user drew, and the image in history is still the image the model received, so reruns stay reproducible.
- Negative: an area hidden with mosaic or blur is still sent to the model in full; a user who wants to keep it from the model has to select a region without it. Nothing in the interface warns about this.
- Negative: the image in history is not the image the user copied or saved, and annotations cannot be recovered after the capture ends.
- Neutral: annotating stays possible after an operation has started, since it cannot change the request.

## Sources

- The user's requirement, 2026-12-11: annotations must not affect text extraction or translation; option 1 was decided under the user's standing authorization to decide (2026-11-25), not confirmed by the user in person.
- [v1-core](../specs/v1-core.md) §5: the model receives the original capture.
