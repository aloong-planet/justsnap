import CoreGraphics
import Testing
@testable import JustSnapUI

// The reader that draws the annotation toolbar's library icons from their published SVG path data.
// Expected shapes are worked out from the SVG 1.1 path grammar, not from the reader.
@Suite("SVG path data")
struct SVGPathDataTests {
    // Lucide undo-2: an arrow head (9 14, 4 9, 9 4) and a loop that returns right and down through two
    // half-arcs of radius 5.5, whose extremes are x = 20 and y = 20.
    @Test("Lucide undo-2 spans the 4...20 square of its grid")
    func undoIconBounds() throws {
        let arrow = try #require(SVGPathData.path(from: "M9 14 4 9l5-5"))
        let loop = try #require(SVGPathData.path(from: "M4 9h10.5a5.5 5.5 0 0 1 5.5 5.5a5.5 5.5 0 0 1-5.5 5.5H11"))

        #expect(arrow.boundingBoxOfPath.isClose(to: CGRect(x: 4, y: 4, width: 5, height: 10)))
        #expect(loop.boundingBoxOfPath.isClose(to: CGRect(x: 4, y: 9, width: 16, height: 11)))
    }

    @Test(
        "an arc bulges to the side its sweep flag names",
        arguments: [
            // From the top of a circle of radius 5.5 around (14.5, 14.5) to its right: clockwise through the upper right.
            (sweep: "1", expected: CGPoint(x: 14.5 + 5.5 * 0.70710678, y: 14.5 - 5.5 * 0.70710678)),
            // The same end points the other way round, as a circle around (20, 9): through the lower left.
            (sweep: "0", expected: CGPoint(x: 20 - 5.5 * 0.70710678, y: 9 + 5.5 * 0.70710678)),
        ]
    )
    func arcSweep(sweep: String, expected: CGPoint) throws {
        let path = try #require(SVGPathData.path(from: "M14.5 9a5.5 5.5 0 0 \(sweep) 5.5 5.5"))

        let curve = try #require(path.cubicCurves.first)
        #expect(path.cubicCurves.count == 1, "a quarter turn is one curve")
        #expect(curve.midpoint.isClose(to: expected), "\(curve.midpoint) vs \(expected)")
        #expect(curve.end.isClose(to: CGPoint(x: 20, y: 14.5)))
    }

    // Tabler circle-number-1 draws its ring as two half circles, one flagged large; both are half turns.
    @Test("two half-circle arcs close a circle of radius 9 around (12, 12)")
    func ringOfTwoArcs() throws {
        let ring = try #require(SVGPathData.path(from: "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0"))

        #expect(ring.boundingBoxOfPath.isClose(to: CGRect(x: 3, y: 3, width: 18, height: 18)))
    }

    @Test("a relative move starts relative lines, and absolute and relative data give the same shape")
    func relativeAndAbsoluteAgree() throws {
        let relative = try #require(SVGPathData.path(from: "m1 1 2 0 0 2z"))
        let absolute = try #require(SVGPathData.path(from: "M1 1L3 1 3 3Z"))

        #expect(relative.boundingBoxOfPath.isClose(to: CGRect(x: 1, y: 1, width: 2, height: 2)))
        #expect(relative.boundingBoxOfPath == absolute.boundingBoxOfPath)
    }

    @Test("compact numbers are split where a sign or a second point begins the next one")
    func compactNumbers() throws {
        let path = try #require(SVGPathData.path(from: "M1-2L.5.5H3v-1"))

        #expect(path.boundingBoxOfPath.isClose(to: CGRect(x: 0.5, y: -2, width: 2.5, height: 2.5)))
    }

    @Test("arc flags written without separators are read")
    func compactArcFlags() throws {
        let spaced = try #require(SVGPathData.path(from: "M0 0a5 5 0 0 1 5 5"))
        let compact = try #require(SVGPathData.path(from: "M0 0a5 5 0 015 5"))

        #expect(spaced.boundingBoxOfPath.isClose(to: compact.boundingBoxOfPath))
    }

    @Test("smooth curves reflect the previous control point")
    func smoothCurveReflects() throws {
        // C leaves the control point (2, 2) before (4, 0); S reflects it about (4, 0) to (6, -2).
        let path = try #require(SVGPathData.path(from: "M0 0C0 2 2 2 4 0S8 -2 8 0"))

        let curves = path.cubicCurves
        #expect(curves.count == 2)
        #expect(curves[1].control1.isClose(to: CGPoint(x: 6, y: -2)))
    }

    @Test(
        "data that does not follow the grammar gives no shape",
        arguments: ["", "L1 1", "M1", "M1 1 L", "M1 1 Z 2 2", "M1 1 X2 2", "M1 1 a5 5 0 2 1 3 3", "Z"]
    )
    func malformedData(data: String) {
        #expect(SVGPathData.path(from: data) == nil)
    }
}

private extension CGRect {
    func isClose(to other: CGRect, tolerance: CGFloat = 0.01) -> Bool {
        abs(minX - other.minX) < tolerance && abs(minY - other.minY) < tolerance
            && abs(width - other.width) < tolerance && abs(height - other.height) < tolerance
    }
}

private extension CGPoint {
    func isClose(to other: CGPoint, tolerance: CGFloat = 0.01) -> Bool {
        abs(x - other.x) < tolerance && abs(y - other.y) < tolerance
    }
}

private struct CubicCurve {
    let start: CGPoint
    let control1: CGPoint
    let control2: CGPoint
    let end: CGPoint

    /// The point half way along the curve (t = 0.5).
    var midpoint: CGPoint {
        CGPoint(
            x: (start.x + 3 * control1.x + 3 * control2.x + end.x) / 8,
            y: (start.y + 3 * control1.y + 3 * control2.y + end.y) / 8
        )
    }
}

private extension CGPath {
    /// The path's cubic curves in order, each with the point it starts from.
    var cubicCurves: [CubicCurve] {
        var curves: [CubicCurve] = []
        var current = CGPoint.zero
        applyWithBlock { element in
            let points = element.pointee.points
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint:
                current = points[0]
            case .addCurveToPoint:
                curves.append(CubicCurve(start: current, control1: points[0], control2: points[1], end: points[2]))
                current = points[2]
            default:
                break
            }
        }
        return curves
    }
}
