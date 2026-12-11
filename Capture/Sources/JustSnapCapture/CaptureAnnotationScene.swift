/// The annotations of one selection and the history Undo and Redo walk (capture-annotation::REQ-001/AC-06).
///
/// Each change keeps the annotations as they were before it, so Undo and Redo swap whole lists; the history
/// holds at most `undoLimit` changes and drops the oldest first.
public struct CaptureAnnotationScene: Equatable, Sendable {
    public static let undoLimit = 50

    /// The annotations in the order they were drawn, the latest on top.
    public private(set) var annotations: [CaptureAnnotation] = []
    private var undoStack: [[CaptureAnnotation]] = []
    private var redoStack: [[CaptureAnnotation]] = []

    public init() {}

    /// The number the next Number annotation shows: one more than the largest number among the annotations kept,
    /// so a number removed by Undo is used again (capture-annotation::REQ-002/AC-04). An annotation outside the
    /// selection is kept, so its number counts.
    public var nextNumber: Int {
        let numbers = annotations.compactMap { annotation -> Int? in
            if case let .number(_, number) = annotation.shape { number } else { nil }
        }
        return (numbers.max() ?? 0) + 1
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Adds an annotation as a change of its own, which clears what Redo could restore.
    public mutating func add(_ annotation: CaptureAnnotation) {
        undoStack.append(annotations)
        if undoStack.count > Self.undoLimit { undoStack.removeFirst() }
        redoStack.removeAll()
        annotations.append(annotation)
    }

    public mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(annotations)
        annotations = next
    }
}
