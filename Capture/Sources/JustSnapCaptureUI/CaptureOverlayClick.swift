import Foundation
import JustSnapCapture

/// A press inside the settled selection, with what was on screen before it, so that a double-click can leave the
/// selection and the annotations as they were before its first click (v1-core::REQ-008/AC-03).
struct CaptureOverlayClick {
    /// A press that moves this many points or less before its release is a click, and a drag beyond
    /// (v1-core::REQ-006/AC-07, v1-core::REQ-008/AC-03).
    static let dragThreshold: CGFloat = 3

    /// Where the press went down, in the overlay's points.
    let point: CGPoint
    let selection: CGRect
    let annotations: CaptureAnnotationScene

    static func isClick(from press: CGPoint, to point: CGPoint) -> Bool {
        hypot(point.x - press.x, point.y - press.y) <= dragThreshold
    }
}
