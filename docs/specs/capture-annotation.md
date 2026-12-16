# Capture Annotation

> Related: ADR-0022 (annotations stay out of model input and history) · ADR-0021 (the capture module stays independent) · [v1-core](v1-core.md) (the capture overlay, the toolbar, Copy and Save)

## Problem Statement

A user who captures part of the screen to show someone else often needs to point at something in it, box it, number the steps or hide a detail before copying or saving the image. Without that, the image has to be opened in another editor first, which is the detour a quick capture is meant to avoid.

## Solution

After a selection is confirmed, the capture toolbar offers annotation tools: rectangle, ellipse, arrow, line, pen, mosaic, blur, text and number, with a colour, a stroke width, undo and redo. Annotations are drawn over the selection on the frozen frame and go into the image that Copy and Save produce. They never reach Text Extraction, Screenshot Translation or history, which keep using the unannotated Capture (ADR-0022).

## Functional Requirements

### capture-annotation::REQ-001 Annotation controls in the toolbar

- capture-annotation::REQ-001/AC-01: The toolbar's annotation group shows, from left to right: the tools 矩形 / Rectangle, 椭圆 / Ellipse, 箭头 / Arrow, 直线 / Line, 画笔 / Pen, 马赛克 / Mosaic, 模糊 / Blur, 文字 / Text and 序号 / Number; a divider; the colour button; the stroke width button; a divider; 撤销 / Undo and 重做 / Redo. Where the group sits in the toolbar is set by v1-core::REQ-013/AC-01 ([v1-core](v1-core.md)). Each tool, Undo and Redo is a toolbar icon button whose tooltip and accessibility label are the names above. The colour button shows the colour in use and the stroke width button a line as thick as the width in use, each followed by a down chevron; their tooltips and accessibility labels are 颜色：<colour> / Color: <colour> and 粗细：<width> / Stroke Width: <width>.
- capture-annotation::REQ-001/AC-02: The icons are, in the order of AC-01: Lucide rectangle-horizontal, circle, arrow-up-right, slash and pencil; Tabler texture; Material Symbols blur_on; Lucide type; Tabler circle-number-1; and for Undo and Redo, Lucide undo-2 and redo-2. Outline icons are drawn with the stroke and caps of their library; blur_on is filled.
- capture-annotation::REQ-001/AC-03: No tool is selected when the toolbar appears. Clicking a tool selects it and shows it in the selected state; clicking the selected tool deselects it; one tool at most is selected.
- capture-annotation::REQ-001/AC-04: The colour button's menu shows the colours side by side: #e23b3b (the default), #f59e0b, #22c55e, #2d84c4, #7c3aed, #111111 and #ffffff, in that order, with the tooltips and accessibility labels 红色 / Red, 橙色 / Orange, 绿色 / Green, 蓝色 / Blue, 紫色 / Purple, 黑色 / Black and 白色 / White; the colour in use is ringed. The stroke width is a whole number from 1 to 6, 2 by default; the stroke width button's menu shows the six side by side, each as a line of its own thickness, with the one in use in the selected state. Both apply to the next annotation drawn, not to existing ones; Mosaic and Blur ignore the colour.
- capture-annotation::REQ-001/AC-05: Every capture starts with no tool selected, the default colour and the default stroke width; a new selection within the same capture keeps the tool, colour and width already chosen.
- capture-annotation::REQ-001/AC-06: Undo removes the effect of the latest change to the annotations (an annotation added), and Redo restores the latest undone change. Drawing a new annotation clears what Redo could restore. Up to 50 changes can be undone; older ones are dropped. Undo is disabled when there is nothing to undo and Redo when there is nothing to redo. While the capture overlay has the keyboard, ⌘Z undoes, and ⇧⌘Z and ⌘Y redo.
- capture-annotation::REQ-001/AC-07: The menus of the colour and stroke width buttons have the toolbar's surface (v1-core::REQ-013/AC-08). A menu opens centred on its button, 4 px from the toolbar, on the side away from the selection, or on the other side when the visible screen ends there; it is moved sideways to stay on the visible screen, and the toolbar does not move. Choosing an item, pressing the button again, pressing anywhere else and `Esc` close it, as does anything that hides the toolbar; one menu at most is open. A press elsewhere then acts as it would on its own; `Esc` then does nothing else, an exception to v1-core::REQ-012/AC-03 and capture-annotation::REQ-002/AC-05.

### capture-annotation::REQ-002 Drawing annotations

Applies to: the time from the toolbar's appearance until the capture is exited, including after an operation has started (ADR-0022).

- capture-annotation::REQ-002/AC-01: With a tool selected, pressing inside the selection draws with that tool and does not move or resize the selection; the selection's handles are hidden and the pointer over the selection is a crosshair, an exception to v1-core::REQ-007/AC-01 to v1-core::REQ-007/AC-04. Pressing outside the selection does nothing.
- capture-annotation::REQ-002/AC-02: Rectangle and Ellipse draw an outline in the box spanned by the press point and the pointer; Line draws from the press point to the pointer; Arrow draws the same line with two head strokes at the pointer end, each 8 + 2 × width points long and opening π/7 from the line; Pen follows the pointer's path. Strokes are the chosen width with round caps and joins, and the drawing is shown while the pointer moves.
- capture-annotation::REQ-002/AC-03: Mosaic and Blur act on the box spanned by the press point and the pointer, sampling the frozen frame under it. Mosaic shows the box as square blocks max(6, 3 × width) points wide, each the average colour of the pixels it covers, the first block at the box's top-left corner and the blocks at its right and bottom edges cut off by it; Blur shows it with a Gaussian blur whose standard deviation is max(2, 2 × width) points, taken from the pixels under the box alone. Both take their pixels from the frozen frame alone, so they cover annotations drawn earlier beneath them, and annotations drawn later stay sharp on top.
- capture-annotation::REQ-002/AC-04: Number places, centred on the press point, a filled circle of radius 10 + width points in the chosen colour with the number in bold white type of 1.1 × the radius points, centred in the circle. The first number in a selection is 1; each next number is one more than the largest number among the annotations present, so a number removed by Undo is used again.
- capture-annotation::REQ-002/AC-05: Text opens an input at the press point, in the chosen colour, at 12 + 2 × width points, with the top-left of the text at the press point. The input takes several lines. Pressing anywhere on the overlay, choosing another tool or ⌘Return adds the typed text as an annotation; a press that adds it then acts as it would on its own (capture-annotation::REQ-002/AC-01). Text that is empty or only spaces and line breaks is dropped. A colour or width chosen while the input is open applies to it. `Esc` while the input is open drops the typed text and does not exit the capture, an exception to v1-core::REQ-012/AC-03. While the input is open, ⌘Z, ⇧⌘Z and ⌘Y edit the typed text and not the annotations, an exception to capture-annotation::REQ-001/AC-06.
- capture-annotation::REQ-002/AC-06: A rectangle, ellipse, mosaic or blur smaller than 3 points on either side, a line or arrow shorter than 3 points, and a pen stroke without movement are dropped when the pointer is released, and change nothing that Undo would see.
- capture-annotation::REQ-002/AC-07: Annotations are shown only inside the selection; the part of an annotation outside it is not shown.
- capture-annotation::REQ-002/AC-08: A double-click that copies (v1-core::REQ-008/AC-03) places no number and leaves no text input open, an exception to capture-annotation::REQ-002/AC-04 and capture-annotation::REQ-002/AC-05; text typed before it is added as capture-annotation::REQ-002/AC-05 says. On the typed text of an open input a double-click selects a word and does not copy.

### capture-annotation::REQ-003 Annotations and the selection

- capture-annotation::REQ-003/AC-01: With no tool selected, v1-core::REQ-007 and v1-core::REQ-012/AC-01 apply to the selection. Annotations keep their position on the screen; after an adjustment the selection shows and outputs only the parts of them inside it.
- capture-annotation::REQ-003/AC-02: Starting a new selection (v1-core::REQ-007/AC-04) discards every annotation of the old selection along with what Undo and Redo could restore.
- capture-annotation::REQ-003/AC-03: Exiting the capture by any route discards the annotations without asking; only an unsaved result asks first (v1-core::REQ-012/AC-04).

### capture-annotation::REQ-004 What annotations go into

- capture-annotation::REQ-004/AC-01: Copy and Save (v1-core::REQ-008, v1-core::REQ-009) produce the selection's PNG with every annotation drawn into it, at the selection's physical pixel size; annotation sizes in points are multiplied by the display's scale. With no annotations the PNG is identical to the Capture.
- capture-annotation::REQ-004/AC-02: Text Extraction, Screenshot Translation, the Managed Capture File a new operation writes, the Current Result Rerun and the Historical Operation Rerun all use the Capture without annotations, whatever annotations are on screen when they start (ADR-0022).
- capture-annotation::REQ-004/AC-03: Annotations are not written to disk or to history, and cannot be recovered after the capture ends.

## Failure modes and boundaries

| Boundary | Expected behaviour |
|---|---|
| Copy or Save is pressed while a text input is open | The typed text is added as an annotation first (capture-annotation::REQ-002/AC-05), then the image is produced with it |
| Extract or Translate is pressed while a text input is open | The operation starts as capture-annotation::REQ-004/AC-02 says, and the input stays open with its text |
| The toolbar's Undo or Redo is pressed while a text input is open | It acts on the annotations (capture-annotation::REQ-001/AC-06) and the input stays open with its text |
| The save panel or an alert is open over the overlay | Pressing on the overlay neither draws nor opens a text input, and ⌘Z, ⇧⌘Z and ⌘Y do nothing to the annotations |
| A request is running | Drawing, Undo and Redo work; Copy and Save stay disabled (v1-core::REQ-011/AC-04) |
| The selection is moved so that an annotation lies wholly outside it | The annotation is kept but not shown or output; moving the selection back over it shows it again, and Undo still reaches it |
| The selected display stops being valid | The capture ends as v1-core::REQ-012/AC-06 says, and capture-annotation::REQ-003/AC-03 applies |

## Implementation Decisions

- Drawing, the annotation state and producing the annotated PNG belong to the capture module (ADR-0021).

## Out of Scope

- A highlighter or marker pen, choosing a font, and filled shapes: not among the tools of capture-annotation::REQ-001/AC-01.
- Selecting, moving or editing an annotation once drawn: annotations change only through Undo and Redo.
- Undo by right-click: the capture overlay gives the right button no meaning.
- Annotating a Pasted Image: the paste result box shows no image to draw on.
- Keeping an area covered by Mosaic or Blur from the vision model (ADR-0022).
