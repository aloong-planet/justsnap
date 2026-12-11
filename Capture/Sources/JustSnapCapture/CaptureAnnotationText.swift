import CoreGraphics
import CoreText
import Foundation

/// How typed text and a number's digits are set, measured and drawn with CoreText (capture-annotation::REQ-002/AC-04
/// and capture-annotation::REQ-002/AC-05).
///
/// The overlay's text input takes its font and line height from `font(width:)` and `lineHeight(width:)`, so the text
/// is laid out as the annotation it becomes is drawn, and what the overlay shows is what the PNG has.
public enum CaptureAnnotationText {
    /// The system font at 12 + 2 × width points, the size of typed text.
    public static func font(width: Int) -> CTFont {
        CTFontCreateUIFontForLanguage(.system, CaptureAnnotation.textFontSize(width: width), nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, CaptureAnnotation.textFontSize(width: width), nil)
    }

    /// The height of a line of typed text: the font's ascent, descent and leading.
    public static func lineHeight(width: Int) -> CGFloat {
        let font = font(width: width)
        return CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
    }

    /// The box the text takes when each line is as long as it is typed, whole points up.
    static func size(of text: String, style: CaptureAnnotationStyle) -> CGSize {
        measure(framesetter(for: text, style: style))
    }

    /// Draws text so that its top-left corner is at `origin`; its lines run down from there. The context's y axis
    /// points up, as the overlay's points do.
    static func draw(_ text: String, at origin: CGPoint, style: CaptureAnnotationStyle, in context: CGContext) {
        let framesetter = framesetter(for: text, style: style)
        let size = measure(framesetter)
        guard size.width > 0, size.height > 0 else { return }
        // A frame a point larger than the text lays out every line and wraps none.
        let box = CGRect(x: origin.x, y: origin.y - size.height - 1, width: size.width + 1, height: size.height + 1)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), CGPath(rect: box, transform: nil), nil)
        context.saveGState()
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
        context.restoreGState()
    }

    /// Draws a number's digits, bold and white, centred on `center`: horizontally on the digits' width, vertically
    /// on the height of a capital, which is as high as a digit, so that the digits sit in the middle of the circle.
    static func drawDigits(_ number: Int, centeredOn center: CGPoint, radius: CGFloat, in context: CGContext) {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, radius * 1.1, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, radius * 1.1, nil)
        let line = CTLineCreateWithAttributedString(attributed(
            String(number), font: font, color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), lineHeight: nil
        ))
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: center.x - width / 2, y: center.y - CTFontGetCapHeight(font) / 2)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private static func framesetter(for text: String, style: CaptureAnnotationStyle) -> CTFramesetter {
        CTFramesetterCreateWithAttributedString(attributed(
            text, font: font(width: style.width), color: style.color.cgColor, lineHeight: lineHeight(width: style.width)
        ))
    }

    private static func measure(_ framesetter: CTFramesetter) -> CGSize {
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter, CFRange(location: 0, length: 0), nil, CGSize(width: 100_000, height: 100_000), nil
        )
        return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }

    /// `lineHeight` fixes every line's height, so that CoreText and the text input lay lines out alike.
    private static func attributed(_ text: String, font: CTFont, color: CGColor, lineHeight: CGFloat?) -> CFAttributedString {
        // The attributes are set one by one on a Core Foundation string, so no value passes through a Swift dictionary.
        let string = CFAttributedStringCreateMutable(nil, 0)!
        CFAttributedStringReplaceString(string, CFRange(location: 0, length: 0), text as CFString)
        let range = CFRange(location: 0, length: CFAttributedStringGetLength(string))
        CFAttributedStringSetAttribute(string, range, kCTFontAttributeName, font)
        CFAttributedStringSetAttribute(string, range, kCTForegroundColorAttributeName, color)
        if var height = lineHeight {
            withUnsafeMutablePointer(to: &height) { pointer in
                let settings = [
                    CTParagraphStyleSetting(spec: .minimumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: pointer),
                    CTParagraphStyleSetting(spec: .maximumLineHeight, valueSize: MemoryLayout<CGFloat>.size, value: pointer),
                ]
                CFAttributedStringSetAttribute(
                    string, range, kCTParagraphStyleAttributeName, CTParagraphStyleCreate(settings, settings.count)
                )
            }
        }
        return string
    }
}
