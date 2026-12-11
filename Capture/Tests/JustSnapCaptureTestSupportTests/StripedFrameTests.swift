import CoreGraphics
import Testing
import JustSnapCaptureTestSupport

@Suite("Striped frame")
struct StripedFrameTests {
    @Test("black stripes 4 pixels wide start at the left edge and repeat every 8 pixels over the white that was there")
    func stripesRepeatEveryEightPixels() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 20, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 20, height: 3))

        drawBlackStripes(in: context, pixelWidth: 20, pixelHeight: 3)

        let data = try #require(context.data)
        for row in 0..<3 {
            let reds = (0..<20).map { data.load(fromByteOffset: row * context.bytesPerRow + $0 * 4, as: UInt8.self) }
            #expect(reds == [0, 0, 0, 0, 255, 255, 255, 255, 0, 0, 0, 0, 255, 255, 255, 255, 0, 0, 0, 0], "row \(row)")
        }
    }
}
