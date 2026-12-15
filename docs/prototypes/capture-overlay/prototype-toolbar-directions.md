# Attached capture toolbar

## Question

Does the capture toolbar read as bright and orderly over the dimmed screen, whatever was captured, and is it short enough with colour and stroke width each behind a button?

- The toolbar floats over a screen that the overlay dims with 48% black. Its surface is opaque, so its brightness does not depend on what lies under it, and it has a shadow.
- Extract and Translate stand out from the tools by colour: a semibold 13 px label and its icon on a pale blue surface, which deepens under the pointer. Label and icon are dark blue in the light appearance and white in the dark one. They look alike: neither is shown as selected before the user picks one. When one cannot be used, it turns grey and loses its surface.
- Translate and its target language are one control on one surface, 98 px wide in Chinese. Nothing separates them at rest; under the pointer a line shows between the parts and the part pointed at deepens. When its result box is showing, the whole control is solid accent.
- The selected tool, and the operation whose result box is showing, are solid accent with white content. Hover and press are greys, or a deeper pale blue on Extract and Translate, so they never look selected, and hovering a selected control does not change it.
- Controls are 28 px high with a 7 px corner radius, in a bar with 4 px padding and an 11 px corner radius. Controls in a group are 2 px apart and 5 px from a separator.
- Both appearances are drawn. The dark appearance uses a raised grey, lighter than the dimmed screen, with a light outline.
- The toolbar is 721 px wide in Chinese and 773 px in English.
- Two buttons stand beside the annotation tools, always visible: one shows the colour in use, the other a line of the stroke width in use. Each has a chevron and opens a menu: the seven colours, or the six widths drawn as lines of that thickness. The width menu replaces the slider.
- A choice closes the menu. Pressing the button again, pressing outside the toolbar, or Escape also closes it, and Escape then does nothing else. Opening one menu closes the other.
- A menu opens centred on its button, 4 px from the toolbar, on the side away from the selection; when the screen ends there, it opens on the other side, over the selection. The toolbar never moves for it.

## Structure basis

- The controls, their icons and their strings are those of the app's capture toolbar, in its order. Colour and stroke width behind two buttons beside the tools is the direction the user chose.
- The place is the app's: 4 px below the selection and left-aligned with it; above it when there is no room below; inside its bottom-right corner, 4 px in, when there is no room above either.
- The selection's border, handles and dimming are the app's. The handles go away while a tool is selected and once an operation has started.

## Demo scaffolding

Not part of the design; do not implement.

- The floating bar marked `data-demo-harness`: the toolbar's state, where the selection is and the brightness of the captured page.
- The language and the appearance follow the gallery's settings.

## Uncovered dimensions

- The system accent colour: only blue is drawn.
- The target-language list does not open here; the result box page draws it.
