import CoreGraphics
import Foundation
import ImageIO

public enum CaptureAnnotationRenderError: Error, Equatable {
    case unreadableCapture
    case renderFailed
    /// A mosaic or blur is to be drawn and the frozen frame it takes its pixels from was not given.
    case missingFrozenFrame
}

/// Draws annotations: onto the overlay while they are drawn, and into the PNG that Copy and Save produce
/// (capture-annotation::REQ-004/AC-01).
public enum CaptureAnnotationRenderer {
    /// Draws one annotation into a context whose units are the overlay's points. The caller sets the
    /// transform, so the same drawing serves the overlay and the physical pixels of the output.
    ///
    /// A mosaic or blur takes its pixels from `backdrop`, the frozen frame; without it, or where the box lies
    /// off the frame, it shows nothing, and the frame beneath shows as it is.
    public static func draw(
        _ annotation: CaptureAnnotation,
        in context: CGContext,
        backdrop: CaptureAnnotationBackdrop? = nil
    ) {
        switch annotation.shape {
        case .mosaic, .blur:
            if let backdrop { try? drawEffect(annotation, in: context, backdrop: backdrop) }
        case let .text(origin, text):
            CaptureAnnotationText.draw(text, at: origin, style: annotation.style, in: context)
        case let .number(center, number):
            drawNumber(number, at: center, style: annotation.style, in: context)
        default:
            drawStroke(annotation, in: context)
        }
    }

    /// A filled circle of the chosen colour with its number in bold white (capture-annotation::REQ-002/AC-04).
    private static func drawNumber(
        _ number: Int,
        at center: CGPoint,
        style: CaptureAnnotationStyle,
        in context: CGContext
    ) {
        let radius = CaptureAnnotation.numberRadius(width: style.width)
        context.saveGState()
        context.setFillColor(style.color.cgColor)
        context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        context.restoreGState()
        CaptureAnnotationText.drawDigits(number, centeredOn: center, radius: radius, in: context)
    }

    /// Draws a mosaic or blur: the frame's pixels in its box, which replace what is under them.
    private static func drawEffect(
        _ annotation: CaptureAnnotation,
        in context: CGContext,
        backdrop: CaptureAnnotationBackdrop
    ) throws {
        guard let effect = try backdrop.effect(for: annotation) else { return }
        context.saveGState()
        // The picture is made at the grid of the frame's pixels, which the context's pixels follow; no resampling.
        context.interpolationQuality = .none
        context.draw(effect.image, in: effect.rect)
        context.restoreGState()
    }

    private static func drawStroke(_ annotation: CaptureAnnotation, in context: CGContext) {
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
        case .mosaic, .blur, .text, .number:
            break
        }
        context.restoreGState()
    }

    /// The selection's PNG with every annotation drawn into it at the PNG's pixel size.
    ///
    /// `capture` is the selection's crop of the display; `pixelRect` is where that crop lies in the display's
    /// pixels, and `selection` is the selection in the overlay's points. Annotation sizes in points are
    /// multiplied by the display's scale, and the picture's edge cuts off what lies beyond the selection. When
    /// nothing of any annotation lies inside the selection the capture is returned untouched. `frame` is the
    /// display's frozen frame, which a mosaic or blur takes its pixels from, also those outside the selection:
    /// it is needed once one of them lies inside it.
    public static func annotatedPNG(
        capture: Data,
        annotations: [CaptureAnnotation],
        frame: CGImage? = nil,
        geometry: CaptureDisplayGeometry,
        pixelRect: PixelRect,
        selection: CGRect
    ) throws -> Data {
        let visible = annotations.filter { $0.bounds.intersects(selection) }
        guard !visible.isEmpty else { return capture }
        let backdrop = frame.map { CaptureAnnotationBackdrop(frame: $0, geometry: geometry) }
        guard backdrop != nil || !visible.contains(where: \.isPixelEffect) else {
            throw CaptureAnnotationRenderError.missingFrozenFrame
        }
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
        // In the order they were drawn, so each covers the ones before it.
        for annotation in visible {
            if annotation.isPixelEffect, let backdrop {
                try drawEffect(annotation, in: context, backdrop: backdrop)
            } else {
                draw(annotation, in: context)
            }
        }
        guard let annotated = context.makeImage() else { throw CaptureAnnotationRenderError.renderFailed }
        return try encodeSRGBPNG(annotated)
    }
}
