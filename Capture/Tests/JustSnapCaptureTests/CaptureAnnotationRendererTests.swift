import CoreGraphics
import Foundation
import ImageIO
import JustSnapCaptureTestSupport
import Testing
@testable import JustSnapCapture

// The annotated PNG that Copy and Save produce (capture-annotation::REQ-004/AC-01): the selection's PNG with
// annotations drawn into it at physical pixel size.
//
// The fixture display is 100 × 80 points at 2 pixels per point. The selection spans x 10...60 and y 20...60
// in the overlay's points (origin at the display's bottom-left), so its PNG is 100 × 80 pixels and its top-left
// pixel is the display pixel (20, 40). A point (x, y) of the overlay is the pixel ((x - 10) × 2, (60 - y) × 2) of
// the PNG. The rectangles' strokes lie on whole pixels, so their pixels are exact; the other shapes are read at pixels
// that lie wholly inside a stroke (the pixel is the stroke's colour) or well outside it (the pixel is the capture's).
@Suite("Capture annotation renderer")
struct CaptureAnnotationRendererTests {
    private static let red = [226, 59, 59, 255]
    private static let blue = [45, 132, 196, 255]
    private static let white = [255, 255, 255, 255]

    // capture-annotation::REQ-001/AC-04, capture-annotation::REQ-004/AC-01
    @Test("each rectangle is drawn in its own colour and width, scaled by the display's scale")
    func rectanglesKeepTheirColourAndWidth() throws {
        let first = rectangle(from: (20, 48), to: (50, 58), color: .red, width: 2)
        let second = rectangle(from: (30, 25), to: (55, 35), color: .blue, width: 3)

        let output = try render([first, second])
        let image = try PNGPixels(png: output)

        #expect(image.width == 100 && image.height == 80)
        // The first rectangle's top edge is on row 4 and 2 points wide: rows 2 and 3, 4 and 5.
        #expect(image.rows(at: 50, matching: Self.red, in: 0..<20) == [2, 3, 4, 5])
        #expect(image.columns(at: 14, matching: Self.red, in: 0..<100) == [18, 19, 20, 21, 78, 79, 80, 81])
        // The second one's top edge is on row 50 and 3 points wide.
        #expect(image.rows(at: 60, matching: Self.blue, in: 30..<62) == [47, 48, 49, 50, 51, 52])
        #expect(image.columns(at: 60, matching: Self.blue, in: 0..<100) == [37, 38, 39, 40, 41, 42, 87, 88, 89, 90, 91, 92])
        // Inside a rectangle and in the untouched rest of the capture the pixels are the capture's.
        #expect(image.pixel(x: 50, y: 14) == Self.white)
        #expect(image.pixel(x: 5, y: 40) == Self.white)
    }

    // capture-annotation::REQ-004/AC-01
    @Test("with no annotation the PNG is the capture, byte for byte")
    func noAnnotationReturnsTheCapture() throws {
        let capture = try whitePNG()

        #expect(try render([], capture: capture) == capture)
    }

    // The throw is what the host turns into its copy-failed and save-failed alerts.
    @Test("a capture that cannot be read as an image is an error, not an unannotated picture")
    func unreadableCaptureThrows() {
        let rectangle = rectangle(from: (20, 48), to: (50, 58), color: .red, width: 2)

        #expect(throws: CaptureAnnotationRenderError.unreadableCapture) {
            try render([rectangle], capture: Data("not a PNG".utf8))
        }
    }

    // capture-annotation::REQ-003/AC-01
    @Test("an annotation wholly outside the selection leaves the PNG as the capture")
    func annotationOutsideSelectionIsNotOutput() throws {
        let capture = try whitePNG()
        let outside = rectangle(from: (70, 30), to: (90, 50), color: .red, width: 2)

        #expect(try render([outside], capture: capture) == capture)
    }

    // capture-annotation::REQ-003/AC-01, capture-annotation::REQ-002/AC-07
    @Test("an annotation reaching out of the selection is output as far as the selection goes")
    func partInsideSelectionIsOutput() throws {
        // Its right edge is at x 70, outside the selection; its left edge at x 40 is inside.
        let straddling = rectangle(from: (40, 30), to: (70, 50), color: .red, width: 2)

        let image = try PNGPixels(png: try render([straddling]))

        #expect(image.columns(at: 40, matching: Self.red, in: 0..<100) == [58, 59, 60, 61])
        #expect(image.pixel(x: 99, y: 40) == Self.white, "the part beyond the selection's right edge is not drawn")
    }

    // capture-annotation::REQ-002/AC-02, capture-annotation::REQ-004/AC-01
    @Test("an ellipse fills the box between the press point and the pointer, whichever way it was dragged")
    func ellipseFillsItsBox() throws {
        // Dragged from the upper right to the lower left: the box is x 20...50 and y 30...50, which is the pixels
        // 20...80 across and 20...60 down. Its ring is 4 pixels wide around the ellipse of radii 30 and 20.
        let ellipse = drawn(.ellipse, through: [(50, 50), (20, 30)], color: .red, width: 2)

        let image = try PNGPixels(png: try render([ellipse]))

        // The ring at the top, left, right and bottom of the box, and at about one o'clock.
        for (x, y) in [(50, 19), (50, 20), (19, 40), (20, 40), (79, 40), (80, 40), (50, 59), (50, 60), (71, 26)] {
            #expect(image.pixel(x: x, y: y) == Self.red, "on the ring at \(x), \(y)")
        }
        // Inside and outside the ring, and at the corners of the box, which a rectangle would reach.
        for (x, y) in [(50, 14), (50, 25), (14, 40), (26, 40), (50, 40), (20, 20), (22, 22), (80, 60), (78, 58), (50, 65)] {
            #expect(image.pixel(x: x, y: y) == Self.white, "off the ring at \(x), \(y)")
        }
    }

    // capture-annotation::REQ-002/AC-02, capture-annotation::REQ-004/AC-01
    @Test("a line runs from the press point to the pointer in the chosen colour and width")
    func lineRunsFromPressToPointer() throws {
        // Up and to the right from the pixel (20, 60) to (60, 20), and a flat one 3 points wide, 6 pixels, at row 70.
        let diagonal = drawn(.line, through: [(20, 30), (40, 50)], color: .red, width: 2)
        let flat = drawn(.line, through: [(20, 25), (55, 25)], color: .blue, width: 3)

        let image = try PNGPixels(png: try render([diagonal, flat]))

        for (x, y) in [(20, 60), (30, 50), (40, 40), (50, 30), (60, 20)] {
            #expect(image.pixel(x: x, y: y) == Self.red, "on the diagonal at \(x), \(y)")
        }
        // The other diagonal of the same box is not drawn, and nothing lies past either end.
        for (x, y) in [(30, 30), (50, 50), (40, 30), (12, 68), (68, 12)] {
            #expect(image.pixel(x: x, y: y) == Self.white, "off the diagonal at \(x), \(y)")
        }
        #expect(image.rows(at: 60, matching: Self.blue, in: 50..<80) == [67, 68, 69, 70, 71, 72])
        #expect(image.pixel(x: 30, y: 70) == Self.blue)
        #expect(image.pixel(x: 5, y: 70) == Self.white, "the flat line starts at the pixel 20")
        #expect(image.pixel(x: 97, y: 70) == Self.white, "and ends at 90")
    }

    // capture-annotation::REQ-002/AC-02, capture-annotation::REQ-004/AC-01
    @Test("an arrow has its line and two head strokes of 8 + 2 × width points at its pointer end")
    func arrowHasItsHeadAtThePointer() throws {
        // Width 3: strokes 14 points, 28 pixels, long and 6 wide. The line runs from the pixel (10, 40) to the tip at
        // (90, 40); the strokes end at (64.8, 27.9) and (64.8, 52.1), as cos and sin of π/7 give.
        let arrow = drawn(.arrow, through: [(15, 40), (55, 40)], color: .red, width: 3)

        let image = try PNGPixels(png: try render([arrow]))

        for (x, y) in [(10, 40), (40, 40), (85, 40)] {
            #expect(image.pixel(x: x, y: y) == Self.red, "on the line at \(x), \(y)")
        }
        // Each stroke halfway to its far end, and at 95 per cent of its length, which a stroke shorter than
        // 8 + 2 × width points would not reach.
        for (x, y) in [(77, 33), (66, 28), (77, 46), (66, 51)] {
            #expect(image.pixel(x: x, y: y) == Self.red, "on a head stroke at \(x), \(y)")
        }
        // Past the strokes' far ends, and behind the line's start.
        for (x, y) in [(58, 24), (58, 55), (3, 40)] {
            #expect(image.pixel(x: x, y: y) == Self.white, "off the arrow at \(x), \(y)")
        }
    }

    // capture-annotation::REQ-002/AC-02, capture-annotation::REQ-004/AC-01
    @Test("a pen stroke follows the path of the pointer, not the line from its first point to its last")
    func penFollowsThePath() throws {
        // Four points that zig-zag: the pixels (10, 20), (40, 60), (70, 20) and (90, 60).
        let pen = drawn(.pen, through: [(15, 50), (30, 30), (45, 50), (55, 30)], color: .red, width: 2)

        let image = try PNGPixels(png: try render([pen]))

        for (x, y) in [(10, 20), (25, 40), (40, 59), (55, 40), (70, 20), (80, 40), (90, 59)] {
            #expect(image.pixel(x: x, y: y) == Self.red, "on the path at \(x), \(y)")
        }
        #expect(image.pixel(x: 50, y: 40) == Self.white, "the line from the first point to the last would pass here")
        #expect(image.pixel(x: 25, y: 20) == Self.white)
        #expect(image.pixel(x: 80, y: 20) == Self.white)
    }

    // capture-annotation::REQ-002/AC-07, capture-annotation::REQ-003/AC-01: what is output is decided by where the
    // stroke is, head and path included, not by where its end points are.
    @Test("an arrow whose head reaches into the selection is output, though its line is outside it")
    func arrowHeadReachesIntoTheSelection() throws {
        // The line runs from x 62 to 66, right of the selection, which ends at x 60. Its strokes run back from
        // x 66 to 55.2 and so cross into the selection.
        let arrow = drawn(.arrow, through: [(62, 40), (66, 40)], color: .red, width: 2)

        let image = try PNGPixels(png: try render([arrow]))

        #expect(image.pixel(x: 94, y: 31) == Self.red, "the upper stroke, inside the selection")
        #expect(image.pixel(x: 94, y: 48) == Self.red, "the lower stroke")
        #expect(image.pixel(x: 94, y: 40) == Self.white, "between them there is no line")
    }

    @Test("a pen stroke that starts and ends outside the selection but passes through it is output")
    func penPassingThroughTheSelection() throws {
        let pen = drawn(.pen, through: [(70, 30), (30, 40), (70, 50)], color: .red, width: 2)

        let image = try PNGPixels(png: try render([pen]))

        #expect(image.pixel(x: 40, y: 40) == Self.red, "the point of the path inside the selection")
    }

    // The geometry and selection described above, and a capture of the selection's size filled white.
    private func render(
        _ annotations: [CaptureAnnotation],
        capture: Data? = nil
    ) throws -> Data {
        try CaptureAnnotationRenderer.annotatedPNG(
            capture: try capture ?? whitePNG(),
            annotations: annotations,
            geometry: CaptureDisplayGeometry(
                displayID: 1, logicalX: 0, logicalY: 0, logicalWidth: 100, logicalHeight: 80,
                pixelWidth: 200, pixelHeight: 160, rotationDegrees: 0
            ),
            pixelRect: PixelRect(x: 20, y: 40, width: 100, height: 80),
            selection: CGRect(x: 10, y: 20, width: 50, height: 40)
        )
    }
}

private func rectangle(
    from start: (Double, Double),
    to end: (Double, Double),
    color: CaptureAnnotationColor,
    width: Int
) -> CaptureAnnotation {
    drawn(.rectangle, through: [start, end], color: color, width: width)
}

/// An annotation drawn by pressing at the first point and moving the pointer through the others.
private func drawn(
    _ tool: CaptureAnnotationTool,
    through points: [(Double, Double)],
    color: CaptureAnnotationColor,
    width: Int
) -> CaptureAnnotation {
    var annotation = CaptureAnnotation(
        tool: tool,
        at: CGPoint(x: points[0].0, y: points[0].1),
        style: CaptureAnnotationStyle(color: color, width: width)
    )
    for point in points.dropFirst() { annotation.extend(to: CGPoint(x: point.0, y: point.1)) }
    return annotation
}

private func whitePNG(width: Int = 100, height: Int = 80) throws -> Data {
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return try encodeSRGBPNG(try #require(context.makeImage()))
}
