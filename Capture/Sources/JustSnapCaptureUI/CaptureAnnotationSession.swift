import Foundation
import JustSnapCapture

/// Whether Undo and Redo have anything to do; the host's toolbar enables its two buttons from it
/// (capture-annotation::REQ-001/AC-06).
public struct CaptureAnnotationHistory: Equatable, Sendable {
    public var canUndo: Bool
    public var canRedo: Bool

    public init(canUndo: Bool = false, canRedo: Bool = false) {
        self.canUndo = canUndo
        self.canRedo = canRedo
    }
}

/// The annotations of one capture: the tool, colour and width in use, and the annotations of the selection on
/// screen with their history. A new capture gets a new session, so it starts from the defaults
/// (capture-annotation::REQ-001/AC-05); a new selection keeps the settings and starts the annotations over
/// (capture-annotation::REQ-003/AC-02).
@MainActor
final class CaptureAnnotationSession {
    private(set) var scene = CaptureAnnotationScene()
    /// Set by the owner; the overlays redraw and the host hears of the history.
    var onChange: () -> Void = {}
    /// Adds the text typed into the text input that is open on one of the overlays, if any, and closes the input
    /// (capture-annotation::REQ-002/AC-05). The overlay that has the input sets it, so that a press on another
    /// display's overlay, or Copy and Save, can add the text.
    var commitOpenText: (() -> Void)?
    private let onHistoryChange: (CaptureAnnotationHistory) -> Void
    private var reportedHistory = CaptureAnnotationHistory()

    var settings = CaptureAnnotationSettings() {
        didSet { if settings != oldValue { onChange() } }
    }

    init(onHistoryChange: @escaping (CaptureAnnotationHistory) -> Void = { _ in }) {
        self.onHistoryChange = onHistoryChange
    }

    var history: CaptureAnnotationHistory {
        CaptureAnnotationHistory(canUndo: scene.canUndo, canRedo: scene.canRedo)
    }

    func add(_ annotation: CaptureAnnotation) {
        scene.add(annotation)
        changed()
    }

    func undo() {
        scene.undo()
        changed()
    }

    func redo() {
        scene.redo()
        changed()
    }

    /// Goes back to the annotations, and the history, of an earlier moment.
    func restore(_ earlier: CaptureAnnotationScene) {
        guard scene != earlier else { return }
        scene = earlier
        changed()
    }

    /// Drops the annotations and their history, as a new selection does.
    func discardAnnotations() {
        guard scene != CaptureAnnotationScene() else { return }
        scene = CaptureAnnotationScene()
        changed()
    }

    private func changed() {
        onChange()
        guard history != reportedHistory else { return }
        reportedHistory = history
        onHistoryChange(history)
    }
}
