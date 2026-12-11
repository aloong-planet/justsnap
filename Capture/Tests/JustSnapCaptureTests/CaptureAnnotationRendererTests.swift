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

    // capture-annotation::REQ-002/AC-02: strokes end in round caps. Every stroke is drawn with one cap style, so a line
    // shows it.
    @Test("a stroke ends in a round cap: half its width past the end on its axis, and not the corner of a square one")
    func strokeEndsAreRound() throws {
        // A flat line of width 3 (6 pixels) from the pixel (20, 40) to (80, 40) covers the rows 37 to 42. A round cap
        // is a half disc of radius 3 pixels centred on each end. The pixel (81, 40) lies wholly inside it at the right
        // end, and so does (18, 40) at the left one, where a butt cap would leave both white. The pixel (82, 37) is
        // under 3 pixels from the end only at its corner nearest the end (2.83 away), so it is only partly covered
        // and is not the stroke's colour, where a square cap would paint it wholly.
        let line = drawn(.line, through: [(20, 40), (50, 40)], color: .red, width: 3)

        let image = try PNGPixels(png: try render([line]))

        #expect(image.pixel(x: 50, y: 40) == Self.red, "the line itself")
        #expect(image.pixel(x: 81, y: 40) == Self.red, "past the right end")
        #expect(image.pixel(x: 18, y: 40) == Self.red, "past the left end")
        #expect(image.pixel(x: 82, y: 37) != Self.red, "the corner a square cap would paint")
        #expect(image.pixel(x: 17, y: 37) != Self.red, "and at the other end")
        #expect(image.pixel(x: 86, y: 40) == Self.white, "well past the cap")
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

}

// Mosaic and Blur in the produced PNG (capture-annotation::REQ-002/AC-03, capture-annotation::REQ-001/AC-04).
//
// The display is 100 × 80 points, at 2 pixels per point unless a test says otherwise, with the selection of the suite
// above: x 10...60 and y 20...60 points. The frozen frame is a pattern whose pixels tell where they are, so a block's
// average colour is worked out by hand from the pattern: in `gradient` the red of a pixel is its column in the
// display and the green its row, counted from the top, so the average of a run of columns is the middle of the run.
// An average of an even number of columns lies halfway between two values, and a pixel is a whole number, so what
// is read may differ by one from what is worked out.
@Suite("Capture annotation mosaic and blur")
struct CaptureAnnotationEffectTests {
    // capture-annotation::REQ-002/AC-03
    @Test("a mosaic shows each block as the average colour of the pixels it covers, from the box's top left, cut off by its other edges")
    func mosaicShowsBlockAverages() throws {
        let fixture = try FrozenFixture.gradient()
        // The box x 20...47 and y 25...53 points is the display pixels 40..<94 across and 54..<110 down, which are the
        // PNG's 20..<74 across and 14..<70 down. Its blocks (width 2 is 6 points, 12 pixels) start at its top left, so
        // they cover the display columns 40..<52, 52..<64, 64..<76, 76..<88 and a last one of 88..<94, and the rows
        // 54..<66, 66..<78, 78..<90, 90..<102 and a last one of 102..<110.
        let columns: [(png: ClosedRange<Int>, red: Double)] = [
            (20...31, 45.5), (32...43, 57.5), (44...55, 69.5), (56...67, 81.5), (68...73, 90.5),
        ]
        let rows: [(png: ClosedRange<Int>, green: Double)] = [
            (14...25, 59.5), (26...37, 71.5), (38...49, 83.5), (50...61, 95.5), (62...69, 105.5),
        ]
        let topLeftToBottomRight = drawn(.mosaic, through: [(20, 53), (47, 25)], color: .red, width: 2)
        let bottomRightToTopLeft = drawn(.mosaic, through: [(47, 25), (20, 53)], color: .red, width: 2)

        let output = try fixture.render([topLeftToBottomRight])
        let image = try PNGPixels(png: output)

        for column in columns {
            for row in rows {
                for (x, y) in [(column.png.lowerBound, row.png.lowerBound), (column.png.upperBound, row.png.upperBound),
                               (column.png.lowerBound, row.png.upperBound), (column.png.upperBound, row.png.lowerBound)] {
                    expectPixel(image, x, y, red: column.red, green: row.green)
                }
            }
        }
        // Outside the box the picture is the frame's own: the PNG pixel (x, y) is the display pixel (x + 20, y + 40).
        for (x, y) in [(19, 20), (74, 20), (30, 13), (30, 70)] {
            expectPixel(image, x, y, red: Double(x + 20), green: Double(y + 40))
        }
        #expect(try fixture.render([bottomRightToTopLeft]) == output, "the same box, dragged from the other corner")
    }

    // capture-annotation::REQ-002/AC-03: the blocks' width follows the stroke width, and the display's scale takes it to pixels.
    @Test(
        "a mosaic's blocks are as wide as the stroke width and the display's scale make them",
        arguments: [
            (width: 1, scale: 2, blockPixels: 12),
            (width: 2, scale: 2, blockPixels: 12),
            (width: 3, scale: 2, blockPixels: 18),
            (width: 6, scale: 2, blockPixels: 36),
            (width: 2, scale: 1, blockPixels: 6),
            (width: 4, scale: 1, blockPixels: 12),
        ]
    )
    func mosaicBlockWidth(width: Int, scale: Int, blockPixels: Int) throws {
        let fixture = try FrozenFixture.gradient(scale: scale)
        // The box x 11...59 points lies wholly inside the selection: 48 × scale pixels, from the PNG column `scale`.
        let mosaic = drawn(.mosaic, through: [(11, 58), (59, 22)], color: .red, width: width)

        let image = try PNGPixels(png: try fixture.render([mosaic]))

        // Every block of a row is one value, and the blocks' values differ, so the runs of equal values are the blocks.
        let total = 48 * scale
        let expected = Array(repeating: blockPixels, count: total / blockPixels)
            + (total % blockPixels == 0 ? [] : [total % blockPixels])
        #expect(image.runLengths(ofRedAtRow: 10 * scale, in: scale..<(scale + total)) == expected)
    }

    // capture-annotation::REQ-002/AC-03: the blur's radius follows the stroke width, and the display's scale takes it to pixels.
    @Test(
        "a blur spreads an edge by the radius the stroke width gives, in points scaled by the display's scale",
        arguments: [
            // The standard deviation of the Gaussian, in pixels: 2 points at 2 pixels per point, and 6 points.
            (width: 1, sigma: 4.0),
            (width: 3, sigma: 12.0),
        ]
    )
    func blurRadius(width: Int, sigma: Double) throws {
        // Black left of the display's column 100 and white from it on, so a Gaussian blur gives the normal
        // distribution function across the edge: the PNG column x is the display column x + 20.
        let fixture = try FrozenFixture(scale: 2) { x, _ in x < 100 ? (0, 0, 0) : (255, 255, 255) }
        let blur = drawn(.blur, through: [(11, 58), (59, 22)], color: .red, width: width)

        let image = try PNGPixels(png: try fixture.render([blur]))

        for column in [60, 72, 79, 80, 84, 88, 92] {
            let distance = Double(column + 20) + 0.5 - 100
            let expected = 255 * 0.5 * (1 + erf(distance / (sigma * 2.0.squareRoot())))
            for row in [10, 40, 70] {
                let value = Double(image.pixel(x: column, y: row)[0])
                #expect(abs(value - expected) <= 8, "column \(column), row \(row): \(value), expected about \(expected)")
            }
        }
        // Far from the edge nothing changes.
        #expect(image.pixel(x: 10, y: 40)[0] == 0)
    }

    // capture-annotation::REQ-002/AC-03: the blur is made of the pixels under its box alone, so what lies just outside
    // the box does not seep in at its edge, and the picture beyond the box is the frame's own.
    @Test("a blur takes nothing from outside its box", arguments: [1, 3])
    func blurTakesNothingFromOutsideItsBox(width: Int) throws {
        // The frame is black under the box (the display's columns 22 to 117 and rows 44 to 115) and white around it. The
        // PNG's pixel (x, y) is the display's (x + 20, y + 40), so the box is the PNG's columns 2 to 97 and rows 4
        // to 75. A blur that drew on the white beside the box would lighten the black at its edge; one that spreads
        // only the box's own pixels, whose edge pixels continue beyond it, leaves black as it was.
        let fixture = try FrozenFixture(scale: 2) { column, row in
            (22..<118).contains(column) && (44..<116).contains(row) ? (0, 0, 0) : (255, 255, 255)
        }
        let blur = drawn(.blur, through: [(11, 58), (59, 22)], color: .red, width: width)

        let image = try PNGPixels(png: try fixture.render([blur]))

        let insideEdges = [(2, 40), (3, 40), (96, 40), (97, 40), (50, 4), (50, 5), (50, 74), (50, 75), (2, 4), (97, 75)]
        for (x, y) in insideEdges {
            #expect(image.pixel(x: x, y: y)[0] <= 1, "inside the box at \(x), \(y): \(image.pixel(x: x, y: y))")
        }
        let outsideEdges = [(1, 40), (0, 40), (98, 40), (99, 40), (50, 3), (50, 0), (50, 76), (50, 79)]
        for (x, y) in outsideEdges {
            #expect(image.pixel(x: x, y: y)[0] == 255, "outside the box at \(x), \(y): \(image.pixel(x: x, y: y))")
        }
    }

    // capture-annotation::REQ-001/AC-04
    @Test("a mosaic and a blur look the same whatever colour is chosen", arguments: [CaptureAnnotationTool.mosaic, .blur])
    func colourIsIgnored(tool: CaptureAnnotationTool) throws {
        let fixture = try FrozenFixture.gradient()
        let red = drawn(tool, through: [(20, 53), (47, 25)], color: .red, width: 2)
        let blue = drawn(tool, through: [(20, 53), (47, 25)], color: .blue, width: 2)

        let inRed = try fixture.render([red])

        #expect(inRed == (try fixture.render([blue])))
        #expect(inRed != (try fixture.capture()), "the drawing is in the picture at all")
    }

    // capture-annotation::REQ-002/AC-03
    @Test(
        "a mosaic or blur covers what was drawn before it, and what is drawn after it stays on top",
        arguments: [CaptureAnnotationTool.mosaic, .blur]
    )
    func effectsTakeTheFrameAlone(tool: CaptureAnnotationTool) throws {
        let fixture = try FrozenFixture.gradient()
        let effect = drawn(tool, through: [(20, 53), (47, 25)], color: .red, width: 2)
        // A blue outline wholly inside the box: its left edge is the PNG's columns 28 to 31.
        let outline = rectangle(from: (25, 30), to: (40, 48), color: .blue, width: 2)

        let alone = try fixture.render([effect])
        let drawnBefore = try fixture.render([outline, effect])
        let drawnAfter = try PNGPixels(png: try fixture.render([effect, outline]))

        #expect(drawnBefore == alone, "nothing of the outline shows through, or into the blocks or the blur")
        #expect(drawnAfter.pixel(x: 30, y: 42) == [45, 132, 196, 255], "the outline is sharp on top")
        #expect(try PNGPixels(png: alone).pixel(x: 30, y: 42) != [45, 132, 196, 255])
    }

    // capture-annotation::REQ-002/AC-03, capture-annotation::REQ-004/AC-01: what the overlay shows of a block that
    // reaches out of the selection is its average over the whole block, so the PNG has to take that average too.
    @Test("a block that crosses the selection's edge is the average of the whole block, the part outside included")
    func blockCrossingTheSelectionEdge() throws {
        let fixture = try FrozenFixture.gradient()
        // The box starts at the display pixel (14, 60), 6 pixels left of the selection, so its first block
        // covers the display columns 14..<26 and the PNG shows the columns from 20: the block's average of
        // 19.5 over the whole block, not the 22.5 of the part inside. Its next block is 26..<38, which is 31.5.
        let mosaic = drawn(.mosaic, through: [(7, 50), (40, 22)], color: .red, width: 2)

        let image = try PNGPixels(png: try fixture.render([mosaic]))

        expectPixel(image, 0, 20, red: 19.5, green: 65.5)
        expectPixel(image, 5, 31, red: 19.5, green: 65.5)
        expectPixel(image, 6, 20, red: 31.5, green: 65.5)
    }

    // capture-annotation::REQ-002/AC-03: a drag can end past the display's edge, where there is no frame.
    @Test("a box reaching past the display's edge keeps its blocks where its top left puts them")
    func boxPastTheDisplayEdge() throws {
        let fixture = try FrozenFixture.gradient()
        // The box starts at the point (50, 100), 20 points above the display's top, and runs 80 points past its right
        // side. Its blocks start at the display column 100 and, 12 pixels tall, at the row -40, so the block of
        // the rows 32..<44 is the first to reach the selection (which starts at the row 40).
        let mosaic = drawn(.mosaic, through: [(50, 100), (130, 30)], color: .red, width: 2)

        let image = try PNGPixels(png: try fixture.render([mosaic]))

        expectPixel(image, 85, 2, red: 105.5, green: 37.5)
        expectPixel(image, 85, 6, red: 105.5, green: 49.5)
        expectPixel(image, 79, 2, red: 99, green: 42)
    }

    // capture-annotation::REQ-003/AC-01
    @Test("a mosaic or blur wholly outside the selection leaves the PNG as the capture", arguments: [CaptureAnnotationTool.mosaic, .blur])
    func effectOutsideSelection(tool: CaptureAnnotationTool) throws {
        let fixture = try FrozenFixture.gradient()
        let outside = drawn(tool, through: [(65, 50), (90, 22)], color: .red, width: 2)

        #expect(try fixture.render([outside]) == (try fixture.capture()))
    }

    // The throw is what the host turns into its copy-failed and save-failed alerts.
    @Test("a mosaic with no frozen frame to take its pixels from is an error, not an unannotated picture")
    func missingFrameThrows() throws {
        let fixture = try FrozenFixture.gradient()
        let mosaic = drawn(.mosaic, through: [(20, 53), (47, 25)], color: .red, width: 2)

        #expect(throws: CaptureAnnotationRenderError.missingFrozenFrame) {
            try fixture.render([mosaic], passingFrame: false)
        }
    }
}

// Text and Number in the produced PNG (capture-annotation::REQ-002/AC-04, capture-annotation::REQ-002/AC-05,
// capture-annotation::REQ-004/AC-01).
//
// The display and selection are those of the suite above: a point (x, y) of the overlay is the pixel
// ((x - 10) × 2, (60 - y) × 2) of the PNG. Glyph shapes are not worked out pixel by pixel: the tests read where a
// glyph's ink starts and stops, which follow from the system font's capital height (0.705 of the type size) and from
// where the text's top-left corner is.
@Suite("Capture annotation text and number")
struct CaptureAnnotationTextTests {
    private static let red = [226, 59, 59, 255]
    private static let white = [255, 255, 255, 255]

    // capture-annotation::REQ-002/AC-04, capture-annotation::REQ-001/AC-04, capture-annotation::REQ-004/AC-01
    @Test(
        "a number is a disc of radius 10 + width points in the chosen colour, scaled by the display's scale",
        arguments: [(CaptureAnnotationColor.red, 3), (.blue, 1), (.purple, 6)]
    )
    func numberIsAFilledCircle(color: CaptureAnnotationColor, width: Int) throws {
        // The radius is 10 + width points, 2 pixels to a point, round the pixel (50, 40) = the point (35, 40).
        let radius = 2 * (10 + width)
        let number = CaptureAnnotation(
            tool: .number, at: CGPoint(x: 35, y: 40), style: CaptureAnnotationStyle(color: color, width: width), number: 8
        )
        let expected = [Int(color.hex >> 16) & 0xFF, Int(color.hex >> 8) & 0xFF, Int(color.hex) & 0xFF, 255]

        let image = try PNGPixels(png: try render([number]))

        // On the disc, clear of the digit (which stands in the middle) and of the edge: 8 pixels in from it.
        let inside = radius - 8, diagonalInside = Int(Double(inside) * 0.7)
        for (dx, dy) in [(-inside, 0), (inside, 0), (0, -inside), (0, inside), (diagonalInside, diagonalInside), (-diagonalInside, -diagonalInside)] {
            #expect(image.pixel(x: 50 + dx, y: 40 + dy) == expected, "on the disc at \(dx), \(dy)")
        }
        // Just outside the radius, in each direction, and where the corner of the disc's box is, which a square would fill.
        let outside = radius + 3, diagonalOutside = Int(Double(radius) * 0.8)
        for (dx, dy) in [(-outside, 0), (outside, 0), (0, -outside), (0, outside), (diagonalOutside, diagonalOutside), (-diagonalOutside, -diagonalOutside)] {
            #expect(image.pixel(x: 50 + dx, y: 40 + dy) == Self.white, "off the disc at \(dx), \(dy)")
        }
    }

    // capture-annotation::REQ-002/AC-04: bold white type 1.1 × the radius points. A 1 is as high as a capital, which is
    // 0.705 of the type size for the system font; the pixels it covers are counted to within the edge's softness.
    @Test(
        "the number's type is 1.1 × the circle's radius, so a 1 is as high as a capital of that size",
        arguments: [(1, 17.1), (2, 18.6), (6, 24.8)]
    )
    func digitSizeFollowsTheRadius(width: Int, capitalPixels: Double) throws {
        let number = CaptureAnnotation(
            tool: .number, at: CGPoint(x: 35, y: 40), style: CaptureAnnotationStyle(color: .red, width: width), number: 1
        )

        let image = try PNGPixels(png: try render([number]))

        // The digit's ink is white (green well above the disc's), in the middle of the disc.
        let radius = 2 * (10 + width)
        let rows = ((40 - radius + 3)...(40 + radius - 3)).filter { row in
            (50 - 8...50 + 8).contains { image.pixel(x: $0, y: row)[1] > 150 }
        }
        let height = Double((rows.last ?? 0) - (rows.first ?? 0) + 1)
        #expect(height >= capitalPixels - 0.6 && height <= capitalPixels + 1.3, "the 1 is \(height) pixels high; a capital is \(capitalPixels)")
    }

    // capture-annotation::REQ-002/AC-04: the digit is white, and stands in the middle of the circle.
    @Test("the number's digits are white and centred on the circle's centre")
    func digitsAreWhiteAndCentred() throws {
        // An 8 is as symmetric as a digit gets, so its ink is centred when the digit is.
        let number = CaptureAnnotation(
            tool: .number, at: CGPoint(x: 35, y: 40), style: CaptureAnnotationStyle(color: .red, width: 6), number: 8
        )

        let image = try PNGPixels(png: try render([number]))

        // Radius 16 points, 32 pixels, round the pixel (50, 40): the ink is the pixels whose green is well above the
        // disc's 59, and it all lies well inside the disc.
        var ink: [(x: Int, y: Int)] = []
        for y in 12...68 {
            for x in 22...78 where image.pixel(x: x, y: y)[1] > 150 && (x - 50) * (x - 50) + (y - 40) * (y - 40) < 28 * 28 {
                ink.append((x, y))
            }
        }
        // Bold: an 8 at this size has about 370 pixels of ink, where the regular weight has about 270 (measured with
        // the regular system font in its place), so a count above 320 is a bold digit.
        #expect(ink.count > 320, "the digit is bold: \(ink.count) pixels of ink")
        let centreX = Double(ink.map(\.x).reduce(0, +)) / Double(ink.count)
        let centreY = Double(ink.map(\.y).reduce(0, +)) / Double(ink.count)
        #expect(abs(centreX - 50) <= 1.5 && abs(centreY - 40) <= 1.5, "the ink is centred on (\(centreX), \(centreY))")
        let brightest = ink.map { image.pixel(x: $0.x, y: $0.y) }.max { $0[1] < $1[1] }
        #expect(brightest == Self.white, "and some of it is pure white")
    }

    // capture-annotation::REQ-002/AC-05, capture-annotation::REQ-004/AC-01
    @Test("text hangs from the press point: its first line starts below it and to its right, never above or left")
    func textHangsFromItsTopLeftCorner() throws {
        // The point (20, 55) is the pixel (20, 10).
        let text = CaptureAnnotation(text: "T", at: CGPoint(x: 20, y: 55), style: CaptureAnnotationStyle(color: .red, width: 1))

        let image = try PNGPixels(png: try render([text]))

        let ink = image.inkPixels(in: 0..<100, rows: 0..<80)
        let top = try #require(ink.map(\.y).min()), bottom = try #require(ink.map(\.y).max())
        let left = try #require(ink.map(\.x).min())
        // The line box is 14 points of type tall plus a little, below row 10; the glyph's top is a few pixels into it.
        #expect(top >= 10 && top <= 20, "the ink starts at row \(top)")
        #expect(left >= 20 && left <= 24, "and at column \(left)")
        // 12 + 2 × 1 = 14 points of type: a T is as tall as a capital, 0.705 of the type size for the system font, which
        // is 9.87 points, 19.7 pixels.
        let capital = 19.7
        #expect(abs(Double(bottom - top + 1) - capital) <= 3, "the glyph is \(bottom - top + 1) pixels tall, a capital is \(capital)")
    }

    // capture-annotation::REQ-002/AC-05
    @Test(
        "text is 12 + 2 × width points of type, in the chosen colour",
        arguments: [(1, CaptureAnnotationColor.red, 19.7), (3, .blue, 25.4), (6, .purple, 33.8)]
    )
    func textSizeFollowsWidth(width: Int, color: CaptureAnnotationColor, capital: Double) throws {
        // A T is as tall as a capital: 0.705 of the type size for the system font, in pixels at 2 per point: 12 + 2 × 1 = 14
        // points give 19.7, 12 + 2 × 3 = 18 give 25.4 and 12 + 2 × 6 = 24 give 33.8.
        let text = CaptureAnnotation(text: "T", at: CGPoint(x: 20, y: 55), style: CaptureAnnotationStyle(color: color, width: width))

        let image = try PNGPixels(png: try render([text]))

        let ink = image.inkPixels(in: 0..<100, rows: 0..<80)
        let top = try #require(ink.map(\.y).min()), bottom = try #require(ink.map(\.y).max())
        #expect(abs(Double(bottom - top + 1) - capital) <= 3, "the glyph is \(bottom - top + 1) pixels tall, a capital is \(capital)")
        // The stem of the T is solid colour in the middle of its width.
        let hex = color.hex
        let expected = [Int(hex >> 16) & 0xFF, Int(hex >> 8) & 0xFF, Int(hex) & 0xFF, 255]
        let stem = image.pixel(x: (ink.map(\.x).min()! + ink.map(\.x).max()!) / 2, y: bottom - 2)
        #expect(zip(stem, expected).allSatisfy { abs($0 - $1) <= 3 }, "the stem is \(stem), the colour \(expected)")
    }

    // capture-annotation::REQ-002/AC-05
    @Test("a second line of text starts one line below the first, at the same left edge")
    func textHasSeveralLines() throws {
        let text = CaptureAnnotation(text: "T\nT", at: CGPoint(x: 20, y: 55), style: CaptureAnnotationStyle(color: .red, width: 1))

        let image = try PNGPixels(png: try render([text]))

        // The bars of the two Ts are the rows with a long run of ink; they are one line apart, a line being a little
        // more than the font's size, 14 points = 28 pixels.
        let barRows = (0..<80).filter { image.inkPixels(in: 0..<100, rows: $0..<($0 + 1)).count >= 12 }
        let firstBar = try #require(barRows.first)
        let secondBar = try #require(barRows.first { $0 > firstBar + 8 })
        #expect((31...39).contains(secondBar - firstBar), "the bars are \(secondBar - firstBar) pixels apart")
        let lefts = [firstBar, secondBar].map { image.inkPixels(in: 0..<100, rows: $0..<($0 + 1)).map(\.x).min() }
        #expect(lefts[0] == lefts[1], "both lines start at the same column")
    }

    // capture-annotation::REQ-002/AC-05: the text is what the box says it is, so an annotation that reaches into the
    // selection is output and one that does not is left out.
    @Test("text whose box reaches into the selection is output, text wholly outside it is not")
    func textBoxDecidesWhetherItIsOutput() throws {
        let capture = try whitePNG()
        let inside = CaptureAnnotation(text: "T", at: CGPoint(x: 20, y: 55), style: CaptureAnnotationStyle(color: .red, width: 1))
        // Hung from y 70, the T's ink spans about y 57 to 66: the part below y 60 is inside the selection.
        let reaching = CaptureAnnotation(text: "T", at: CGPoint(x: 20, y: 70), style: CaptureAnnotationStyle(color: .red, width: 1))
        let above = CaptureAnnotation(text: "T", at: CGPoint(x: 20, y: 90), style: CaptureAnnotationStyle(color: .red, width: 1))

        #expect(try render([inside], capture: capture) != capture)
        #expect(try render([reaching], capture: capture) != capture, "its lower part is inside the selection")
        #expect(try render([above], capture: capture) == capture)
    }
}

private extension PNGPixels {
    /// The pixels of a glyph's ink on a white capture: those that are no longer white, in the columns and rows given.
    func inkPixels(in columns: Range<Int>, rows: Range<Int>) -> [(x: Int, y: Int)] {
        var found: [(x: Int, y: Int)] = []
        for y in rows {
            for x in columns where pixel(x: x, y: y) != [255, 255, 255, 255] { found.append((x, y)) }
        }
        return found
    }
}

/// A frozen frame of the fixture display, its selection's crop and the geometry that relates them.
private struct FrozenFixture {
    let scale: Int
    let frame: CGImage

    /// The display's pixels are `pixel(column, row)`, rows counted from the top.
    init(scale: Int, pixel: (Int, Int) -> (UInt8, UInt8, UInt8)) throws {
        self.scale = scale
        let width = 100 * scale, height = 80 * scale
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for row in 0..<height {
            for column in 0..<width {
                let (red, green, blue) = pixel(column, row)
                let offset = (row * width + column) * 4
                bytes[offset] = red
                bytes[offset + 1] = green
                bytes[offset + 2] = blue
            }
        }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                  space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else {
            throw FixtureError.noFrame
        }
        frame = image
    }

    enum FixtureError: Error { case noFrame }

    /// Red is the display column and green the display row.
    static func gradient(scale: Int = 2) throws -> FrozenFixture {
        try FrozenFixture(scale: scale) { column, row in (UInt8(column), UInt8(row), 0) }
    }

    let selection = CGRect(x: 10, y: 20, width: 50, height: 40)

    var geometry: CaptureDisplayGeometry {
        CaptureDisplayGeometry(
            displayID: 1, logicalX: 0, logicalY: 0, logicalWidth: 100, logicalHeight: 80,
            pixelWidth: 100 * scale, pixelHeight: 80 * scale, rotationDegrees: 0
        )
    }

    /// The selection in the display's pixels: x 10...60 and y 20...60 points, rows counted from the top.
    var pixelRect: PixelRect {
        PixelRect(x: 10 * scale, y: 20 * scale, width: 50 * scale, height: 40 * scale)
    }

    /// The selection's crop of the frame, as the capture module crops it.
    func capture() throws -> Data {
        let crop = CGRect(x: pixelRect.x, y: pixelRect.y, width: pixelRect.width, height: pixelRect.height)
        return try encodeSRGBPNG(try #require(frame.cropping(to: crop)))
    }

    func render(_ annotations: [CaptureAnnotation], passingFrame: Bool = true) throws -> Data {
        try CaptureAnnotationRenderer.annotatedPNG(
            capture: try capture(),
            annotations: annotations,
            frame: passingFrame ? frame : nil,
            geometry: geometry,
            pixelRect: pixelRect,
            selection: selection
        )
    }
}

/// Reads a pixel of the PNG as the red and green of the pattern, which an average or a rounding may put one off.
private func expectPixel(
    _ image: PNGPixels, _ x: Int, _ y: Int, red: Double, green: Double,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let pixel = image.pixel(x: x, y: y)
    #expect(
        abs(Double(pixel[0]) - red) <= 1 && abs(Double(pixel[1]) - green) <= 1 && pixel[2] == 0 && pixel[3] == 255,
        "the pixel (\(x), \(y)) is \(pixel), expected red \(red), green \(green)",
        sourceLocation: sourceLocation
    )
}

private extension PNGPixels {
    /// The lengths of the runs of equal red along a row, over the columns in `range`.
    func runLengths(ofRedAtRow row: Int, in range: Range<Int>) -> [Int] {
        var runs: [Int] = []
        var previous: Int?
        for column in range {
            let red = pixel(x: column, y: row)[0]
            if red == previous { runs[runs.count - 1] += 1 } else { runs.append(1) }
            previous = red
        }
        return runs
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

/// The geometry and selection described at the top, and a capture of the selection's size filled white.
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
