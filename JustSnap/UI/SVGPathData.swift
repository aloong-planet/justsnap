import CoreGraphics
import Foundation

/// Reads the `d` attribute of an SVG `<path>` into a `CGPath`, so an icon library's geometry can be copied
/// in as published and drawn with CoreGraphics alone. That path works on every macOS the app supports; the
/// system's own SVG loading in `NSImage` was only seen working on macOS 27.
///
/// All path commands of SVG 1.1 are read: M, L, H, V, C, S, Q, T, A and Z, absolute and relative, with
/// implicit repeats and the compact number forms icon files use (`1-5.5`, `.5.5`, arc flags written without
/// separators). Data that does not follow the grammar gives `nil` instead of a half-read shape.
enum SVGPathData {
    static func path(from data: String) -> CGPath? {
        var reader = Reader(Array(data))
        let path = CGMutablePath()
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var hasSubpath = false
        // What a smooth curve (S after C or S, T after Q or T) reflects: the previous curve's last control point.
        var reflected: (family: Character, point: CGPoint)?
        var command: Character?

        while true {
            reader.skipSeparators()
            if reader.isAtEnd { break }
            if let letter = reader.takeCommand() {
                command = letter
                if letter == "Z" || letter == "z" {
                    guard hasSubpath else { return nil }
                    path.closeSubpath()
                    current = subpathStart
                    reflected = nil
                    continue
                }
            }
            // Numbers need a command before them, and cannot follow a close.
            guard let active = command, active != "Z", active != "z" else { return nil }
            let relative = active.isLowercase
            let family = Character(active.lowercased())
            guard hasSubpath || family == "m" else { return nil }
            func point(_ x: Double, _ y: Double) -> CGPoint {
                relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
            }

            switch family {
            case "m":
                guard let x = reader.number(), let y = reader.number() else { return nil }
                let target = point(x, y)
                path.move(to: target)
                current = target
                subpathStart = target
                hasSubpath = true
                reflected = nil
                // Further coordinate pairs after a move are lines.
                command = relative ? "l" : "L"
            case "l":
                guard let x = reader.number(), let y = reader.number() else { return nil }
                let target = point(x, y)
                path.addLine(to: target)
                current = target
                reflected = nil
            case "h":
                guard let x = reader.number() else { return nil }
                let target = CGPoint(x: relative ? current.x + x : x, y: current.y)
                path.addLine(to: target)
                current = target
                reflected = nil
            case "v":
                guard let y = reader.number() else { return nil }
                let target = CGPoint(x: current.x, y: relative ? current.y + y : y)
                path.addLine(to: target)
                current = target
                reflected = nil
            case "c":
                guard let x1 = reader.number(), let y1 = reader.number(),
                      let x2 = reader.number(), let y2 = reader.number(),
                      let x = reader.number(), let y = reader.number() else { return nil }
                let control1 = point(x1, y1), control2 = point(x2, y2), target = point(x, y)
                path.addCurve(to: target, control1: control1, control2: control2)
                current = target
                reflected = ("c", control2)
            case "s":
                guard let x2 = reader.number(), let y2 = reader.number(),
                      let x = reader.number(), let y = reader.number() else { return nil }
                let control1 = reflected?.family == "c" ? reflect(reflected?.point, about: current) : current
                let control2 = point(x2, y2), target = point(x, y)
                path.addCurve(to: target, control1: control1, control2: control2)
                current = target
                reflected = ("c", control2)
            case "q":
                guard let x1 = reader.number(), let y1 = reader.number(),
                      let x = reader.number(), let y = reader.number() else { return nil }
                let control = point(x1, y1), target = point(x, y)
                path.addQuadCurve(to: target, control: control)
                current = target
                reflected = ("q", control)
            case "t":
                guard let x = reader.number(), let y = reader.number() else { return nil }
                let control = reflected?.family == "q" ? reflect(reflected?.point, about: current) : current
                let target = point(x, y)
                path.addQuadCurve(to: target, control: control)
                current = target
                reflected = ("q", control)
            case "a":
                guard let rx = reader.number(), let ry = reader.number(), let rotation = reader.number(),
                      let largeArc = reader.flag(), let sweep = reader.flag(),
                      let x = reader.number(), let y = reader.number() else { return nil }
                let target = point(x, y)
                addArc(
                    to: path, from: current, radiusX: rx, radiusY: ry, rotationDegrees: rotation,
                    largeArc: largeArc, sweep: sweep, end: target
                )
                current = target
                reflected = nil
            default:
                return nil
            }
        }
        return hasSubpath ? path : nil
    }

    private static func reflect(_ control: CGPoint?, about point: CGPoint) -> CGPoint {
        guard let control else { return point }
        return CGPoint(x: 2 * point.x - control.x, y: 2 * point.y - control.y)
    }

    /// An elliptical arc as cubic curves of at most a quarter turn each (SVG 1.1 appendix F.6: the arc is
    /// given by its end points, and the centre and angles are worked out from them).
    private static func addArc(
        to path: CGMutablePath, from start: CGPoint, radiusX: Double, radiusY: Double, rotationDegrees: Double,
        largeArc: Bool, sweep: Bool, end: CGPoint
    ) {
        if start == end { return }
        var rx = abs(radiusX), ry = abs(radiusY)
        // A flat ellipse is a straight line.
        if rx == 0 || ry == 0 {
            path.addLine(to: end)
            return
        }
        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let halfX = (start.x - end.x) / 2, halfY = (start.y - end.y) / 2
        let x1 = cosPhi * halfX + sinPhi * halfY
        let y1 = -sinPhi * halfX + cosPhi * halfY
        // Radii too small to reach the end point are scaled up until they just do.
        let scale = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if scale > 1 {
            rx *= scale.squareRoot()
            ry *= scale.squareRoot()
        }
        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var factor = denominator == 0 ? 0 : max(0, numerator / denominator).squareRoot()
        if largeArc == sweep { factor = -factor }
        let centerX1 = factor * rx * y1 / ry
        let centerY1 = -factor * ry * x1 / rx
        let centerX = cosPhi * centerX1 - sinPhi * centerY1 + (start.x + end.x) / 2
        let centerY = sinPhi * centerX1 + cosPhi * centerY1 + (start.y + end.y) / 2
        let startAngle = atan2((y1 - centerY1) / ry, (x1 - centerX1) / rx)
        var sweepAngle = atan2((-y1 - centerY1) / ry, (-x1 - centerX1) / rx) - startAngle
        if !sweep, sweepAngle > 0 { sweepAngle -= 2 * .pi }
        if sweep, sweepAngle < 0 { sweepAngle += 2 * .pi }

        let segments = max(1, Int((abs(sweepAngle) / (.pi / 2) - 1e-9).rounded(.up)))
        let step = sweepAngle / Double(segments)
        let handle = 4.0 / 3.0 * tan(step / 4)
        func onEllipse(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(
                x: centerX + rx * x * cosPhi - ry * y * sinPhi,
                y: centerY + rx * x * sinPhi + ry * y * cosPhi
            )
        }
        var angle = startAngle
        for _ in 0..<segments {
            let from = (cos: cos(angle), sin: sin(angle))
            let to = (cos: cos(angle + step), sin: sin(angle + step))
            path.addCurve(
                to: onEllipse(to.cos, to.sin),
                control1: onEllipse(from.cos - handle * from.sin, from.sin + handle * from.cos),
                control2: onEllipse(to.cos + handle * to.sin, to.sin - handle * to.cos)
            )
            angle += step
        }
    }

    private struct Reader {
        private let characters: [Character]
        private var index = 0

        init(_ characters: [Character]) {
            self.characters = characters
        }

        var isAtEnd: Bool { index >= characters.count }

        mutating func skipSeparators() {
            while index < characters.count, characters[index].isWhitespace || characters[index] == "," {
                index += 1
            }
        }

        mutating func takeCommand() -> Character? {
            guard index < characters.count, "MmLlHhVvCcSsQqTtAaZz".contains(characters[index]) else { return nil }
            defer { index += 1 }
            return characters[index]
        }

        /// A number as SVG writes it: an optional sign, digits with at most one point, an optional exponent.
        /// A second point or a sign begins the next number.
        mutating func number() -> Double? {
            skipSeparators()
            let start = index
            var cursor = index
            if cursor < characters.count, characters[cursor] == "+" || characters[cursor] == "-" { cursor += 1 }
            var digits = 0
            while cursor < characters.count, characters[cursor].isASCII, characters[cursor].isNumber {
                cursor += 1
                digits += 1
            }
            if cursor < characters.count, characters[cursor] == "." {
                cursor += 1
                while cursor < characters.count, characters[cursor].isASCII, characters[cursor].isNumber {
                    cursor += 1
                    digits += 1
                }
            }
            guard digits > 0 else { return nil }
            if cursor < characters.count, characters[cursor] == "e" || characters[cursor] == "E" {
                var exponent = cursor + 1
                if exponent < characters.count, characters[exponent] == "+" || characters[exponent] == "-" {
                    exponent += 1
                }
                let firstDigit = exponent
                while exponent < characters.count, characters[exponent].isASCII, characters[exponent].isNumber {
                    exponent += 1
                }
                if exponent > firstDigit { cursor = exponent }
            }
            index = cursor
            return Double(String(characters[start..<cursor]))
        }

        /// An arc flag: one character, 0 or 1, which a file may write without a separator after it.
        mutating func flag() -> Bool? {
            skipSeparators()
            guard index < characters.count, characters[index] == "0" || characters[index] == "1" else { return nil }
            defer { index += 1 }
            return characters[index] == "1"
        }
    }
}
