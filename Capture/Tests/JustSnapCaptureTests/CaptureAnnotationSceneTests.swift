import CoreGraphics
import Testing
@testable import JustSnapCapture

// The annotation state: what Undo and Redo reach, and which drawn shapes are kept.
@Suite("Capture annotation scene")
struct CaptureAnnotationSceneTests {
    // capture-annotation::REQ-001/AC-06
    @Test("undo removes the latest annotation and redo restores it, until there is nothing left to do")
    func undoAndRedoWalkTheHistory() {
        var scene = CaptureAnnotationScene()
        #expect(!scene.canUndo && !scene.canRedo)

        scene.add(rectangle(number: 1))
        scene.add(rectangle(number: 2))
        scene.add(rectangle(number: 3))
        #expect(scene.annotations == [rectangle(number: 1), rectangle(number: 2), rectangle(number: 3)])
        #expect(scene.canUndo && !scene.canRedo)

        scene.undo()
        scene.undo()
        #expect(scene.annotations == [rectangle(number: 1)])
        #expect(scene.canUndo && scene.canRedo)

        scene.redo()
        #expect(scene.annotations == [rectangle(number: 1), rectangle(number: 2)])
        scene.redo()
        #expect(scene.annotations == [rectangle(number: 1), rectangle(number: 2), rectangle(number: 3)])
        #expect(scene.canUndo && !scene.canRedo)

        scene.undo()
        scene.undo()
        scene.undo()
        #expect(scene.annotations.isEmpty)
        #expect(!scene.canUndo && scene.canRedo)
        scene.undo()
        #expect(scene.annotations.isEmpty, "undo with nothing to undo changes nothing")
    }

    // capture-annotation::REQ-001/AC-06
    @Test("drawing a new annotation clears what redo could restore")
    func newAnnotationClearsRedo() {
        var scene = CaptureAnnotationScene()
        scene.add(rectangle(number: 1))
        scene.add(rectangle(number: 2))
        scene.undo()
        #expect(scene.canRedo)

        scene.add(rectangle(number: 3))

        #expect(!scene.canRedo)
        scene.redo()
        #expect(scene.annotations == [rectangle(number: 1), rectangle(number: 3)])
    }

    // capture-annotation::REQ-001/AC-06
    @Test("only the latest 50 changes can be undone; older ones are dropped")
    func undoReachesBackFiftyChanges() {
        var scene = CaptureAnnotationScene()
        for number in 1...51 { scene.add(rectangle(number: number)) }
        #expect(scene.annotations.count == 51)

        for _ in 1...50 { scene.undo() }

        #expect(scene.annotations == [rectangle(number: 1)], "the first change is the one that fell out of the history")
        #expect(!scene.canUndo)
        scene.undo()
        #expect(scene.annotations == [rectangle(number: 1)])
    }

    // capture-annotation::REQ-003/AC-02
    @Test("a fresh scene keeps nothing of the previous one")
    func freshSceneIsEmpty() {
        var scene = CaptureAnnotationScene()
        scene.add(rectangle(number: 1))
        scene.undo()

        scene = CaptureAnnotationScene()

        #expect(scene.annotations.isEmpty && !scene.canUndo && !scene.canRedo)
    }
}

@Suite("Capture annotation size")
struct CaptureAnnotationSizeTests {
    // capture-annotation::REQ-002/AC-06
    @Test(
        "a rectangle under 3 points on either side is dropped",
        arguments: [
            (width: 2.9, height: 50.0, kept: false),
            (width: 50.0, height: 2.9, kept: false),
            (width: 0.0, height: 0.0, kept: false),
            (width: 3.0, height: 3.0, kept: true),
            (width: -30.0, height: -40.0, kept: true),
            (width: -2.0, height: 40.0, kept: false),
        ]
    )
    func rectangleSize(width: Double, height: Double, kept: Bool) {
        var rectangle = CaptureAnnotation(tool: .rectangle, at: CGPoint(x: 100, y: 100), style: CaptureAnnotationStyle())
        rectangle.extend(to: CGPoint(x: 100 + width, y: 100 + height))

        #expect(rectangle.hasUsableSize == kept)
    }
}

/// A rectangle whose position tells it apart from the others.
private func rectangle(number: Int) -> CaptureAnnotation {
    var annotation = CaptureAnnotation(
        tool: .rectangle,
        at: CGPoint(x: Double(number), y: 0),
        style: CaptureAnnotationStyle()
    )
    annotation.extend(to: CGPoint(x: Double(number) + 10, y: 10))
    return annotation
}
