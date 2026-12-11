import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import JustSnapCapture

// The annotated PNG that Copy and Save produce (capture-annotation::REQ-004/AC-01): the selection's PNG with
// annotations drawn into it at physical pixel size.
//
// The fixture display is 100 × 80 points at 2 pixels per point. The selection spans x 10...60 and y 20...60
// in the overlay's points (origin at the display's bottom-left), so its PNG is 100 × 80 pixels and its top-left
// pixel is the display pixel (20, 40). Every stroke below lies on whole pixels, so its pixels are exact.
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
        let image = try PixelImage(png: output)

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
    @Test("a rectangle near the top of the selection ends up near the top of the picture")
    func orientationFollowsThePicture() throws {
        let output = try render([rectangle(from: (20, 48), to: (50, 58), color: .red, width: 2)])
        let image = try PixelImage(png: output)

        #expect(image.pixel(x: 50, y: 4) == Self.red)
        #expect(image.pixel(x: 50, y: 24) == Self.red)
        #expect(image.pixel(x: 50, y: 60) == Self.white)
    }

    // capture-annotation::REQ-004/AC-01
    @Test("with no annotation the PNG is the capture, byte for byte")
    func noAnnotationReturnsTheCapture() throws {
        let capture = try whitePNG()

        #expect(try render([], capture: capture) == capture)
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

        let image = try PixelImage(png: try render([straddling]))

        #expect(image.columns(at: 40, matching: Self.red, in: 0..<100) == [58, 59, 60, 61])
        #expect(image.pixel(x: 99, y: 40) == Self.white, "the part beyond the selection's right edge is not drawn")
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
    var annotation = CaptureAnnotation(
        tool: .rectangle,
        at: CGPoint(x: start.0, y: start.1),
        style: CaptureAnnotationStyle(color: color, width: width)
    )
    annotation.extend(to: CGPoint(x: end.0, y: end.1))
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

/// A decoded PNG whose pixels are read as red, green, blue, alpha, rows counted from the top.
private struct PixelImage {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(png: Data) throws {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        width = image.width
        height = image.height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: &buffer, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        bytes = buffer
    }

    func pixel(x: Int, y: Int) -> [Int] {
        let offset = (y * width + x) * 4
        return bytes[offset..<offset + 4].map(Int.init)
    }

    /// The rows in `range` whose pixel in column `x` is `color`.
    func rows(at x: Int, matching color: [Int], in range: Range<Int>) -> [Int] {
        range.filter { pixel(x: x, y: $0) == color }
    }

    /// The columns in `range` whose pixel in row `y` is `color`.
    func columns(at y: Int, matching color: [Int], in range: Range<Int>) -> [Int] {
        range.filter { pixel(x: $0, y: y) == color }
    }
}
