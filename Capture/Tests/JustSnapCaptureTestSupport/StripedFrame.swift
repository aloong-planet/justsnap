import CoreGraphics

/// Draws black vertical stripes over a white frame, 4 pixels wide at every 8 pixels from the left edge, so that a
/// frame of a display changes where it is averaged or blurred and stays what it was where it is not. The caller fills
/// the context white first; `pixelWidth` and `pixelHeight` are the context's size.
public func drawBlackStripes(in context: CGContext, pixelWidth: Int, pixelHeight: Int) {
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    for x in stride(from: 0, to: pixelWidth, by: 8) {
        context.fill(CGRect(x: x, y: 0, width: 4, height: pixelHeight))
    }
}
