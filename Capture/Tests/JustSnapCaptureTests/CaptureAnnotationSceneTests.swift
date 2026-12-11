import CoreGraphics
import Foundation
import Testing
@testable import JustSnapCapture

// The annotation state: what Undo and Redo reach, which drawn shapes are kept, and the arrow head's geometry.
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

    // capture-annotation::REQ-002/AC-04: the numbers are worked out by hand, not read back from the scene.
    @Test("the next number is one more than the largest present, and a number that Undo removed is used again")
    func nextNumberIsOneMoreThanTheLargestPresent() {
        var scene = CaptureAnnotationScene()
        #expect(scene.nextNumber == 1, "the first number in a selection")

        scene.add(rectangle(number: 4))
        #expect(scene.nextNumber == 1, "only numbers count, not other annotations")

        scene.add(numbered(1))
        scene.add(numbered(2))
        #expect(scene.nextNumber == 3)

        scene.undo()
        #expect(scene.nextNumber == 2, "2 was removed by Undo and is used again")
        scene.redo()
        #expect(scene.nextNumber == 3)

        scene.add(numbered(7))
        #expect(scene.nextNumber == 8, "one more than the largest, not one more than how many there are")
        scene.undo()
        scene.undo()
        #expect(scene.nextNumber == 2, "the largest left is 1")
    }
}

@Suite("Capture annotation size")
struct CaptureAnnotationSizeTests {
    // capture-annotation::REQ-002/AC-06
    @Test(
        "a rectangle, ellipse, mosaic or blur under 3 points on either side is dropped",
        arguments: [CaptureAnnotationTool.rectangle, .ellipse, .mosaic, .blur],
        [
            (width: 2.9, height: 50.0, kept: false),
            (width: 50.0, height: 2.9, kept: false),
            (width: 0.0, height: 0.0, kept: false),
            (width: 3.0, height: 3.0, kept: true),
            (width: -30.0, height: -40.0, kept: true),
            (width: -2.0, height: 40.0, kept: false),
        ]
    )
    func boxSize(tool: CaptureAnnotationTool, size: (width: Double, height: Double, kept: Bool)) {
        var shape = CaptureAnnotation(tool: tool, at: CGPoint(x: 100, y: 100), style: CaptureAnnotationStyle())
        shape.extend(to: CGPoint(x: 100 + size.width, y: 100 + size.height))

        #expect(shape.hasUsableSize == size.kept)
    }

    // capture-annotation::REQ-002/AC-06: the length counts, not each side: (2.2, 2.2) is 3.11 long and (2, 2) is 2.83,
    // while (3, 0) has one side of nothing and is 3 long.
    @Test(
        "a line or arrow under 3 points long is dropped",
        arguments: [CaptureAnnotationTool.line, .arrow],
        [
            (dx: 2.0, dy: 2.0, kept: false),
            (dx: 2.2, dy: 2.2, kept: true),
            (dx: 3.0, dy: 0.0, kept: true),
            (dx: 0.0, dy: -3.0, kept: true),
            (dx: -2.9, dy: 0.0, kept: false),
            (dx: 0.0, dy: 0.0, kept: false),
        ]
    )
    func lineLength(tool: CaptureAnnotationTool, offset: (dx: Double, dy: Double, kept: Bool)) {
        var shape = CaptureAnnotation(tool: tool, at: CGPoint(x: 100, y: 100), style: CaptureAnnotationStyle())
        shape.extend(to: CGPoint(x: 100 + offset.dx, y: 100 + offset.dy))

        #expect(shape.hasUsableSize == offset.kept)
    }

    // capture-annotation::REQ-002/AC-05
    @Test(
        "text that is empty or only spaces and line breaks is dropped",
        arguments: [
            ("", false),
            ("   ", false),
            ("\n \t\n", false),
            ("a", true),
            ("  a\n", true),
            ("第一行\n第二行", true),
        ]
    )
    func textNeedsSomethingToShow(text: String, kept: Bool) {
        let annotation = CaptureAnnotation(text: text, at: CGPoint(x: 100, y: 100), style: CaptureAnnotationStyle())

        #expect(annotation.hasUsableSize == kept)
    }

    // capture-annotation::REQ-002/AC-04: a number is a click, which has no size; it stays where it was pressed.
    @Test("a number is kept on a press alone, and does not follow the pointer")
    func numberStaysWhereItWasPressed() {
        var number = CaptureAnnotation(
            tool: .number, at: CGPoint(x: 100, y: 100), style: CaptureAnnotationStyle(width: 2), number: 5
        )
        #expect(number.hasUsableSize)
        let pressed = number.bounds

        number.extend(to: CGPoint(x: 160, y: 40))

        #expect(number.bounds == pressed)
        #expect(number.shape == .number(center: CGPoint(x: 100, y: 100), number: 5))
        // Radius 10 + width.
        #expect(pressed == CGRect(x: 88, y: 88, width: 24, height: 24))
    }

    // capture-annotation::REQ-002/AC-06
    @Test("a pen stroke is dropped unless the pointer moved, even if it came back to where it started")
    func penNeedsMovement() {
        let start = CGPoint(x: 100, y: 100)
        var pressOnly = CaptureAnnotation(tool: .pen, at: start, style: CaptureAnnotationStyle())
        #expect(!pressOnly.hasUsableSize, "a press with nothing after it")

        pressOnly.extend(to: start)
        pressOnly.extend(to: start)
        #expect(!pressOnly.hasUsableSize, "the pointer was seen again where it was pressed")

        var moved = pressOnly
        moved.extend(to: CGPoint(x: 100.5, y: 100))
        #expect(moved.hasUsableSize)

        var returned = moved
        returned.extend(to: start)
        #expect(returned.hasUsableSize, "the path went out and back")
    }
}

// The head of an arrow (capture-annotation::REQ-002/AC-02): two strokes from the pointer end, each 8 + 2 × width
// points long, turned π/7 away from the line. The expected points are worked out by hand from cos(π/7) = 0.9009689
// and sin(π/7) = 0.4338837, not from the code.
@Suite("Capture annotation arrow head")
struct CaptureAnnotationArrowHeadTests {
    @Test("a line to the right gets strokes 12 points long at width 2, one above and one below its tip")
    func rightwardLine() {
        let (first, second) = CaptureAnnotation.arrowHead(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 100, y: 0), width: 2)

        // 12 × cos(π/7) = 10.8116 back from the tip, and 12 × sin(π/7) = 5.2066 to each side.
        #expect(Set([first, second].map(Rounded.init)) == Set([
            Rounded(CGPoint(x: 89.188374, y: 5.206605)), Rounded(CGPoint(x: 89.188374, y: -5.206605)),
        ]))
    }

    @Test("a line pointing up gets strokes 14 points long at width 3, to the left and right of the line below its tip")
    func upwardLine() {
        let (first, second) = CaptureAnnotation.arrowHead(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: 100), width: 3)

        // 14 × sin(π/7) = 6.0744 to each side, and 14 × cos(π/7) = 12.6136 back from the tip.
        #expect(Set([first, second].map(Rounded.init)) == Set([
            Rounded(CGPoint(x: -6.074372, y: 87.386436)), Rounded(CGPoint(x: 6.074372, y: 87.386436)),
        ]))
    }

    @Test("the head follows a line pointing left and down, wherever it starts")
    func diagonalLine() {
        // The line runs from (50, 50) to (20, 20), so the way back along it from the tip points at 45 degrees. Each
        // stroke is 12 long and leaves that way by π/7, whatever the line's direction.
        let tip = CGPoint(x: 20, y: 20)
        let (first, second) = CaptureAnnotation.arrowHead(from: CGPoint(x: 50, y: 50), to: tip, width: 2)

        for end in [first, second] {
            #expect(abs(hypot(end.x - tip.x, end.y - tip.y) - 12) < 1e-9)
            // The angle between the stroke and the way back along the line (towards (50, 50), 45 degrees) is π/7.
            let stroke = atan2(end.y - tip.y, end.x - tip.x)
            #expect(abs(abs(stroke - .pi / 4) - .pi / 7) < 1e-9)
        }
        #expect(first != second)
    }
}

/// A point rounded to 6 places, so that points compare as the hand-worked values do.
private struct Rounded: Hashable {
    let x: Int
    let y: Int

    init(_ point: CGPoint) {
        x = Int((point.x * 1_000_000).rounded())
        y = Int((point.y * 1_000_000).rounded())
    }
}

/// A Number annotation showing `number`.
private func numbered(_ number: Int) -> CaptureAnnotation {
    CaptureAnnotation(tool: .number, at: CGPoint(x: Double(number) * 20, y: 50), style: CaptureAnnotationStyle(), number: number)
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
