import CoreGraphics
import Foundation
import ImageIO

public enum CaptureAnnotationRenderError: Error, Equatable {
    case unreadableCapture
    case renderFailed
}

/// Draws annotations: onto the overlay while they are drawn, and into the PNG that Copy and Save produce
/// (capture-annotation::REQ-004/AC-01).
public enum CaptureAnnotationRenderer {
    /// Draws one annotation into a context whose units are the overlay's points. The caller sets the
    /// transform, so the same drawing serves the overlay and the physical pixels of the output.
    public static func draw(_ annotation: CaptureAnnotation, in context: CGContext) {
        context.saveGState()
        context.setStrokeColor(annotation.style.color.cgColor)
        context.setLineWidth(CGFloat(annotation.style.width))
        context.setLineCap(.round)
        context.setLineJoin(.round)
        switch annotation.shape {
        case let .rectangle(start, end):
            context.stroke(CGRect.spanned(by: [start, end]))
        case let .ellipse(start, end):
            context.strokeEllipse(in: CGRect.spanned(by: [start, end]))
        case let .line(start, end):
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
        case let .arrow(start, end):
            // The head's two strokes are one path through the tip, so they meet there with a round join.
            let (first, second) = CaptureAnnotation.arrowHead(from: start, to: end, width: annotation.style.width)
            context.move(to: start)
            context.addLine(to: end)
            context.move(to: first)
            context.addLine(to: end)
            context.addLine(to: second)
            context.strokePath()
        case let .pen(points):
            // A stroke of one point has not moved yet and draws nothing.
            guard points.count >= 2 else { break }
            context.addLines(between: points)
            context.strokePath()
        }
        context.restoreGState()
    }

    /// The selection's PNG with every annotation drawn into it at the PNG's pixel size.
    ///
    /// `capture` is the selection's crop of the display; `pixelRect` is where that crop lies in the display's
    /// pixels, and `selection` is the selection in the overlay's points. Annotation sizes in points are
    /// multiplied by the display's scale, and the picture's edge cuts off what lies beyond the selection. When
    /// nothing of any annotation lies inside the selection the capture is returned untouched.
    public static func annotatedPNG(
        capture: Data,
        annotations: [CaptureAnnotation],
        geometry: CaptureDisplayGeometry,
        pixelRect: PixelRect,
        selection: CGRect
    ) throws -> Data {
        let visible = annotations.filter { $0.bounds.intersects(selection) }
        guard !visible.isEmpty else { return capture }
        guard geometry.logicalWidth > 0, geometry.logicalHeight > 0,
              let source = CGImageSourceCreateWithData(capture as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CaptureAnnotationRenderError.unreadableCapture
        }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            throw CaptureAnnotationRenderError.renderFailed
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // Points to the crop's pixels, both with the origin at the bottom left: the display's pixel rows count
        // from the top, so a point's row is flipped against the display's height and then against the crop's.
        let scaleX = Double(geometry.pixelWidth) / geometry.logicalWidth
        let scaleY = Double(geometry.pixelHeight) / geometry.logicalHeight
        context.concatenate(CGAffineTransform(
            a: scaleX, b: 0, c: 0, d: scaleY,
            tx: -Double(pixelRect.x),
            ty: Double(pixelRect.y + image.height - geometry.pixelHeight)
        ))
        for annotation in visible { draw(annotation, in: context) }
        guard let annotated = context.makeImage() else { throw CaptureAnnotationRenderError.renderFailed }
        return try encodeSRGBPNG(annotated)
    }
}
