import CoreGraphics
import Foundation
import ImageIO

/// A decoded PNG whose pixels are read as red, green, blue and alpha (0 to 255) in sRGB, rows counted from the
/// top. Tests read what a capture, an annotation or the overlay produced from these.
public struct PNGPixels {
    public enum DecodeError: Error {
        case unreadable
    }

    public let width: Int
    public let height: Int
    private let bytes: [UInt8]

    public init(png: Data) throws {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
            throw DecodeError.unreadable
        }
        let columns = image.width
        let rows = image.height
        var buffer = [UInt8](repeating: 0, count: columns * rows * 4)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
                space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: rows))
            return true
        }
        guard drawn else { throw DecodeError.unreadable }
        width = columns
        height = rows
        bytes = buffer
    }

    public func pixel(x: Int, y: Int) -> [Int] {
        let offset = (y * width + x) * 4
        return bytes[offset..<offset + 4].map(Int.init)
    }

    /// The rows in `range` whose pixel in column `x` is `color`.
    public func rows(at x: Int, matching color: [Int], in range: Range<Int>) -> [Int] {
        range.filter { pixel(x: x, y: $0) == color }
    }

    /// The columns in `range` whose pixel in row `y` is `color`.
    public func columns(at y: Int, matching color: [Int], in range: Range<Int>) -> [Int] {
        range.filter { pixel(x: $0, y: y) == color }
    }
}
