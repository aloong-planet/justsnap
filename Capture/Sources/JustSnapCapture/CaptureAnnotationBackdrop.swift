import CoreGraphics
import CoreImage
import Foundation

/// The frozen frame of one display, which a mosaic or blur takes its pixels from, with the map from the overlay's
/// points to the frame's pixels (capture-annotation::REQ-002/AC-03).
///
/// The overlay and the PNG that Copy and Save produce both ask the backdrop for what an annotation shows, so they
/// agree: the pixels come from this frame alone, whatever has been drawn over it, and the box is snapped to whole
/// pixels of the frame, which is also the grid of the PNG's crop of it.
public struct CaptureAnnotationBackdrop {
    public let frame: CGImage
    public let geometry: CaptureDisplayGeometry

    public init(frame: CGImage, geometry: CaptureDisplayGeometry) {
        self.frame = frame
        self.geometry = geometry
    }

    /// What a mosaic or blur shows: an opaque picture of the frame's pixels in the box, and where it lies in the
    /// overlay's points.
    struct Effect {
        let image: CGImage
        let rect: CGRect
    }

    /// A box in the frame's pixels: rows are counted from the top, and `right` and `bottom` are not part of it.
    struct PixelBox: Equatable {
        var left: Int
        var top: Int
        var right: Int
        var bottom: Int

        var width: Int { right - left }
        var height: Int { bottom - top }
        var isEmpty: Bool { width <= 0 || height <= 0 }

        func clipped(toWidth frameWidth: Int, height frameHeight: Int) -> PixelBox {
            PixelBox(
                left: max(left, 0), top: max(top, 0), right: min(right, frameWidth), bottom: min(bottom, frameHeight)
            )
        }
    }

    /// The pixels per point across and down.
    private var scale: (x: Double, y: Double)? {
        guard geometry.logicalWidth > 0, geometry.logicalHeight > 0 else { return nil }
        return (Double(frame.width) / geometry.logicalWidth, Double(frame.height) / geometry.logicalHeight)
    }

    /// The box of the overlay's points as whole pixels of the frame, the edges rounded to the nearest pixel.
    func pixelBox(of box: CGRect) -> PixelBox? {
        guard let scale else { return nil }
        let height = geometry.logicalHeight
        let edges = [box.minX * scale.x, box.maxX * scale.x, (height - box.maxY) * scale.y, (height - box.minY) * scale.y]
        // Points are screen coordinates; anything beyond this is not one and cannot be told apart from it.
        guard edges.allSatisfy({ $0.isFinite && abs($0) < 1_000_000 }) else { return nil }
        return PixelBox(
            left: Int(edges[0].rounded()), top: Int(edges[2].rounded()),
            right: Int(edges[1].rounded()), bottom: Int(edges[3].rounded())
        )
    }

    /// What the annotation shows, or `nil` when it is not a mosaic or blur or none of its box lies on the frame.
    func effect(for annotation: CaptureAnnotation) throws -> Effect? {
        guard let scale else { return nil }
        let box: CGRect
        switch annotation.shape {
        case let .mosaic(start, end), let .blur(start, end):
            box = CGRect.spanned(by: [start, end])
        default:
            return nil
        }
        guard let unclipped = pixelBox(of: box) else { return nil }
        let visible = unclipped.clipped(toWidth: frame.width, height: frame.height)
        guard !visible.isEmpty else { return nil }
        guard let region = Bitmap(frame: frame, box: visible) else { throw CaptureAnnotationRenderError.renderFailed }
        let image: CGImage?
        switch annotation.shape {
        case .mosaic:
            let block = CaptureAnnotation.mosaicBlockPoints(width: annotation.style.width)
            region.pixelate(
                blockWidth: block * scale.x, blockHeight: block * scale.y,
                gridLeft: unclipped.left - visible.left, gridTop: unclipped.top - visible.top
            )
            image = region.makeImage()
        default:
            let radius = CaptureAnnotation.blurRadiusPoints(width: annotation.style.width)
            image = Self.blurred(region.makeImage(), sigma: radius * scale.x)
        }
        guard let image else { throw CaptureAnnotationRenderError.renderFailed }
        return Effect(
            image: image,
            rect: CGRect(
                x: Double(visible.left) / scale.x,
                y: geometry.logicalHeight - Double(visible.bottom) / scale.y,
                width: Double(visible.width) / scale.x,
                height: Double(visible.height) / scale.y
            )
        )
    }

    private static let imageContext: CIContext = {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return CIContext() }
        // Blurring the colours as they are written, not in linear light, as a picture editor does.
        return CIContext(options: [
            .workingColorSpace: space, .outputColorSpace: space, .cacheIntermediates: false,
        ])
    }()

    /// A Gaussian blur of the picture with the standard deviation `sigma` pixels. The picture's own edge pixels
    /// continue beyond it, so what lies outside the box does not leak into it.
    private static func blurred(_ picture: CGImage?, sigma: Double) -> CGImage? {
        guard let picture, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let source = CIImage(cgImage: picture)
        let blurred = source.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: source.extent)
        return imageContext.createCGImage(blurred, from: source.extent, format: .RGBA8, colorSpace: space)
    }
}

extension CaptureAnnotation {
    /// How wide a mosaic's blocks are, in points, for the chosen width (capture-annotation::REQ-002/AC-03).
    public static func mosaicBlockPoints(width: Int) -> Double {
        Double(max(6, 3 * width))
    }

    /// The radius of a blur, in points, for the chosen width (capture-annotation::REQ-002/AC-03).
    public static func blurRadiusPoints(width: Int) -> Double {
        Double(max(2, 2 * width))
    }
}

/// The pixels of a box of the frame as 8-bit sRGB, which the mosaic changes in place.
private final class Bitmap {
    private let context: CGContext
    private let width: Int
    private let height: Int
    private let bytes: UnsafeMutablePointer<UInt8>

    init?(frame: CGImage, box: CaptureAnnotationBackdrop.PixelBox) {
        guard let cropped = frame.cropping(to: CGRect(x: box.left, y: box.top, width: box.width, height: box.height)),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: box.width, height: box.height, bitsPerComponent: 8, bytesPerRow: box.width * 4,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let data = context.data else { return nil }
        context.interpolationQuality = .none
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: box.width, height: box.height))
        self.context = context
        width = box.width
        height = box.height
        bytes = data.bindMemory(to: UInt8.self, capacity: box.width * box.height * 4)
    }

    func makeImage() -> CGImage? {
        context.makeImage()
    }

    /// Replaces each block of the grid with the average colour of the pixels it covers. The grid's blocks are
    /// `blockWidth` by `blockHeight` pixels, the first with its top left at (`gridLeft`, `gridTop`) of this bitmap, which
    /// may lie above or left of it; a block's edges are rounded to whole pixels, and the blocks at the bitmap's
    /// edges are cut off by it.
    func pixelate(blockWidth: Double, blockHeight: Double, gridLeft: Int, gridTop: Int) {
        let columns = Self.edges(spanning: width, from: gridLeft, step: blockWidth)
        let rows = Self.edges(spanning: height, from: gridTop, step: blockHeight)
        for row in rows.indices.dropLast() {
            for column in columns.indices.dropLast() {
                average(
                    x: max(columns[column], 0)..<min(columns[column + 1], width),
                    y: max(rows[row], 0)..<min(rows[row + 1], height)
                )
            }
        }
    }

    /// The edges of the blocks that start at `origin` and are `step` wide, from the last one at or before 0 to the
    /// first one at or after `limit`.
    private static func edges(spanning limit: Int, from origin: Int, step: Double) -> [Int] {
        var edges: [Int] = []
        var index = Int((Double(-origin) / step).rounded(.down))
        while true {
            let edge = origin + Int((Double(index) * step).rounded())
            edges.append(edge)
            if edge >= limit { break }
            index += 1
        }
        return edges
    }

    private func average(x: Range<Int>, y: Range<Int>) {
        guard !x.isEmpty, !y.isEmpty else { return }
        var sums = (red: 0, green: 0, blue: 0, alpha: 0)
        for row in y {
            var pixel = bytes + (row * width + x.lowerBound) * 4
            for _ in x {
                sums.red += Int(pixel[0])
                sums.green += Int(pixel[1])
                sums.blue += Int(pixel[2])
                sums.alpha += Int(pixel[3])
                pixel += 4
            }
        }
        let count = x.count * y.count
        func mean(_ sum: Int) -> UInt8 { UInt8((sum + count / 2) / count) }
        let color = (mean(sums.red), mean(sums.green), mean(sums.blue), mean(sums.alpha))
        for row in y {
            var pixel = bytes + (row * width + x.lowerBound) * 4
            for _ in x {
                pixel[0] = color.0
                pixel[1] = color.1
                pixel[2] = color.2
                pixel[3] = color.3
                pixel += 4
            }
        }
    }
}
