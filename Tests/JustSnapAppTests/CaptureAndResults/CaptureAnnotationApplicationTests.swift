import AppKit
import Foundation
import Testing
import JustSnapCapture
import JustSnapCaptureTestSupport
import JustSnapCore
import JustSnapUI
@testable import JustSnapApp

// Annotating a capture through the whole application (capture-annotation::REQ-001–004): the toolbar's controls
// are pressed where they render, drawing is real drag events on the overlay, and what Copy, Save and the
// model receive is read from the clipboard, the saved file and the Provider's request.
// The display is the main screen at 2 pixels per point whatever this machine's scale is, as the CI
// display is not 2x. The selection is the window-local (100, 200, 200, 100) that `completeSelection`
// drags, and the rectangle drawn in it is (150, 230)-(250, 270): in the 400 × 200 pixel capture its left
// edge is at pixel column 100, its top edge at row 60, and a 2 point stroke covers 4 pixels around them.
// Not covered here, checked on the installed build: the real clipboard and save panel, and drawing
// with a physical pointer. Also not covered: the alert shown when the annotations cannot be drawn into the crop,
// because a crop that cannot be read cannot be made through the public interface.
extension ProviderApplicationTests {
    private static let red = [226, 59, 59, 255]
    private static let blue = [45, 132, 196, 255]
    private static let white = [255, 255, 255, 255]
    private static let selection = CGRect(x: 100, y: 200, width: 200, height: 100)

    /// Whether a pixel the overlay shows is the blue stroke: the layer is composited with some softness at an edge.
    private static func looksBlue(_ pixel: [Int]) -> Bool {
        pixel[3] == 255 && pixel[2] > 150 && pixel[0] < 100
    }

    /// How many pixels of a PNG in the box are the blue ink of text, which anti-aliasing leaves in every shade.
    private static func countBlueInk(in image: PNGPixels, columns: Range<Int>, rows: Range<Int>) -> Int {
        rows.reduce(0) { total, row in
            total + columns.filter { looksBlue(image.pixel(x: $0, y: row)) }.count
        }
    }

    /// Chooses the Rectangle tool and blue, and draws the rectangle described above.
    @MainActor
    private static func drawBlueRectangle(overlay: NSWindow, toolbar: NSWindow) async throws {
        try await pressAnnotationControl(.tool(.rectangle), in: toolbar)
        try await chooseColor(.blue, in: toolbar)
        try drag(overlay, from: NSPoint(x: 150, y: 230), to: NSPoint(x: 250, y: 270))
        pumpNativeEvents(overlay)
    }

    // capture-annotation::REQ-004/AC-01, v1-core::REQ-008/AC-01
    @Test("Copy puts the selection on the clipboard with the rectangle drawn in at the display's pixel scale")
    func copyIncludesAnnotationsAtPhysicalSize() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }

            let png = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            #expect(png.width == 400 && png.height == 200, "200 × 100 points at 2 pixels per point")
            #expect(png.pixel(x: 100, y: 100) == Self.blue, "the left edge")
            // The 2 point stroke is 4 pixels wide: columns 98 to 101.
            #expect(png.columns(at: 100, matching: Self.blue, in: 90..<110) == [98, 99, 100, 101])
            #expect(png.pixel(x: 200, y: 60) == Self.blue, "the top edge")
            #expect(png.pixel(x: 200, y: 100) == Self.white, "inside the outline")
            #expect(png.pixel(x: 350, y: 100) == Self.white)
        }
    }

    // v1-core::REQ-008/AC-03: the Rectangle tool is still selected, as it is after drawing.
    @Test("a double-click inside the selection copies it with the rectangle drawn in and ends the capture")
    func doubleClickCopiesTheAnnotatedSelection() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

            try doubleClick(overlay, at: NSPoint(x: 200, y: 250))
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }

            #expect(fixture.clipboard.written.count == 1)
            let png = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            #expect(png.width == 400 && png.height == 200)
            #expect(png.pixel(x: 100, y: 100) == Self.blue, "the left edge")
        }
    }

    // capture-annotation::REQ-004/AC-01, v1-core::REQ-009/AC-02
    @Test("Save writes the selection to the chosen file with the rectangle drawn in")
    func saveIncludesAnnotations() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let target = FileManager.default.temporaryDirectory
                .appendingPathComponent("justsnap-annotated-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: target) }
            fixture.imageSaver.answer = .saveTo(target)
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 1))
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }

            let saved = try Data(contentsOf: target)
            let png = try PNGPixels(png: saved)
            #expect(png.width == 400 && png.height == 200)
            #expect(png.pixel(x: 100, y: 100) == Self.blue)
            #expect(png.pixel(x: 200, y: 100) == Self.white)
            #expect(fixture.imageSaver.requests.last?.png == saved, "the panel was given the annotated picture")
        }
    }

    // The failure mode "Copy or Save is pressed while a text input is open".
    @Test("Copy adds the text still being typed first, and the image on the clipboard has it")
    func copyTakesTheTextBeingTyped() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await pressAnnotationControl(.tool(.text), in: toolbar)
            try await chooseColor(.blue, in: toolbar)
            // The input opens at (120, 290), 20 points in and 10 down from the selection's top left; a T of 16 points
            // (the default width) is 22 pixels across and 23 tall at 2 pixels per point.
            try click(overlay, at: NSPoint(x: 120, y: 290))
            let input = try requireFixture(overlay.firstResponder as? NSTextInputClient)
            input.insertText("T", replacementRange: NSRange(location: NSNotFound, length: 0))
            pumpNativeEvents(overlay)

            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }

            let copied = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            #expect(Self.countBlueInk(in: copied, columns: 36..<72, rows: 20..<80) >= 20, "Copy has the typed T")
            #expect(Self.countBlueInk(in: copied, columns: 36..<72, rows: 0..<19) == 0, "and nothing above where it hangs from")
            #expect(!(overlay.firstResponder is NSTextView), "the input was closed by taking the image")
        }
    }

    // capture-annotation::REQ-004/AC-01
    @Test("with nothing drawn Copy puts the Capture itself on the clipboard, byte for byte")
    func copyWithoutAnnotationsIsTheCapture() async throws {
        try await withAnnotationFixture { fixture, _, display in
            let (_, toolbar) = try await completeSelection(fixture)
            // A tool chosen but nothing drawn: still no annotation.
            try await pressAnnotationControl(.tool(.rectangle), in: toolbar)

            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }

            #expect(fixture.clipboard.written.last == (try await expectedCapture(of: Self.selection, on: display)))
        }
    }

    // capture-annotation::REQ-004/AC-02, capture-annotation::REQ-004/AC-03
    @Test("the model, the managed capture file and both reruns get the Capture without a rectangle, a mosaic and a blur")
    func annotationsNeverReachTheModelOrHistory() async throws {
        try await withAnnotationFixture(stripes: true) { fixture, model, display in
            let capture = try await expectedCapture(of: Self.selection, on: display)
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)
            // The frame is striped, so a mosaic and a blur change its pixels: a Capture that carried them would not be
            // the plain one. The overlay shows they are on screen: the mosaic's block is the average of its stripes, the
            // blur the middle of them, where the frame itself is black at the mosaic's point and white at the blur's.
            try await pressAnnotationControl(.tool(.mosaic), in: toolbar)
            try drag(overlay, from: NSPoint(x: 110, y: 210), to: NSPoint(x: 190, y: 270))
            try await pressAnnotationControl(.tool(.blur), in: toolbar)
            try drag(overlay, from: NSPoint(x: 200, y: 255), to: NSPoint(x: 290, y: 290))
            pumpNativeEvents(overlay)
            #expect((150...190).contains(try overlayPixel(overlay, at: NSPoint(x: 113, y: 215))[0]), "the mosaic shows")
            #expect((100...160).contains(try overlayPixel(overlay, at: NSPoint(x: 215, y: 275))[0]), "the blur shows")

            // Extract: the request carries the Capture, and the managed capture file is the Capture.
            try await clickExtract(toolbar)
            try await eventually { await fixture.http.imageRequests.count == 1 }
            #expect(sentPNG(try #require(await fixture.http.imageRequests.first)) == capture)
            try await fixture.http.finishImage(source: "Extracted")
            try await waitForResultIdle(model)
            try await eventually { model.historyRecords.count == 1 }
            let files = try managedFiles(in: fixture)
            #expect(files.count == 1, "one managed capture file and nothing else on disk")
            #expect(try Data(contentsOf: try #require(files.first)) == capture)

            // Translate takes the same Capture, though the rectangle is still on screen.
            try await clickTranslate(toolbar)
            try await eventually { await fixture.http.imageRequests.count == 2 }
            #expect(sentPNG(try #require(await fixture.http.imageRequests.dropFirst().first)) == capture)
            try await fixture.http.finishImage(source: "Source", translation: "Translated")
            try await waitForResultIdle(model)

            // The Current Result Rerun and the Historical Operation Rerun send the stored Capture again.
            try await eventually { resultBox() != nil }
            try clickResultBoxButton(try #require(resultBox()), fromEnd: 1)
            try await eventually { await fixture.http.imageRequests.count == 3 }
            #expect(sentPNG(try #require(await fixture.http.imageRequests.dropFirst(2).first)) == capture)
            try await fixture.http.finishImage(source: "Source", translation: "Translated again")
            try await waitForResultIdle(model)

            // A history rerun starts once the capture is closed.
            try pressEscape(overlay)
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }
            try await eventually { model.historyRetry.allowsStart }
            let recordID = try #require(model.historyRecords.first?.operation.id)
            model.managementCallbacks().onRetryRecord(recordID)
            try await eventually { await fixture.http.imageRequests.count == 4 }
            #expect(sentPNG(try #require(await fixture.http.imageRequests.dropFirst(3).first)) == capture)
            try await fixture.http.finishImage(source: "Source", translation: "Translated again")
            try await eventually { !model.historyRetry.isRunning }

            // Whatever the operations stored, it is the Capture; nothing is stored for the annotations.
            for file in try managedFiles(in: fixture) {
                #expect(try Data(contentsOf: file) == capture)
            }
        }
    }

    // capture-annotation::REQ-003/AC-03
    @Test("Esc leaves the capture without asking about the annotations, and a new capture has none")
    func escapeDiscardsAnnotationsWithoutAsking() async throws {
        try await withAnnotationFixture { fixture, _, display in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

            try pressEscape(overlay)

            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }
            #expect(overlay.attachedSheet == nil, "no confirmation")

            let (_, next) = try await completeSelection(fixture)
            try click(next, at: try toolbarIconCenter(next, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }
            #expect(fixture.clipboard.written.last == (try await expectedCapture(of: Self.selection, on: display)))
        }
    }

    // The failure mode "the save panel or an alert is open over the overlay".
    @Test("while the save panel is open pressing the overlay draws nothing and ⌘Z leaves the rectangle")
    func savePanelHoldsTheAnnotations() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            fixture.imageSaver.answer = .hold
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)
            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 1))
            try await eventually { fixture.imageSaver.requests.count == 1 }

            try drag(overlay, from: NSPoint(x: 120, y: 210), to: NSPoint(x: 140, y: 290))
            try pressCommandKey("z", in: overlay)
            pumpNativeEvents(overlay)
            fixture.imageSaver.release(.cancelled)

            try await eventually {
                if fixture.clipboard.written.isEmpty {
                    try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
                }
                return !fixture.clipboard.written.isEmpty
            }
            let png = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            #expect(png.pixel(x: 100, y: 100) == Self.blue, "the first rectangle is still there")
            // A second rectangle would have its left edge 20 points into the selection, at column 40.
            #expect(png.pixel(x: 40, y: 100) == Self.white)
        }
    }

    // The failure mode "a request is running".
    @Test("while a request runs drawing, Undo and Redo work and Copy and Save stay disabled")
    func annotatingContinuesWhileARequestRuns() async throws {
        try await withAnnotationFixture { fixture, model, _ in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await clickExtract(toolbar)
            try await eventually { await fixture.http.imageRequests.count == 1 }
            #expect(model.isRunningResultRequest)

            // The rectangle's left edge, middle row, as the overlay shows it on screen.
            let edge = NSPoint(x: 150, y: 250)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)
            #expect(Self.looksBlue(try overlayPixel(overlay, at: edge)), "the rectangle shows while a request runs")

            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 1))
            await settleToolbarAction(toolbar)
            #expect(fixture.clipboard.written.isEmpty && fixture.imageSaver.requests.isEmpty, "Copy and Save are disabled")

            try await pressAnnotationControl(.undo, in: toolbar)
            #expect(try overlayPixel(overlay, at: edge) == Self.white, "the Undo button removed the rectangle")
            try await pressAnnotationControl(.redo, in: toolbar)
            #expect(Self.looksBlue(try overlayPixel(overlay, at: edge)), "the Redo button brought it back")

            try await fixture.http.finishImage(source: "Extracted")
            try await waitForResultIdle(model)
            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }
            let png = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            #expect(png.pixel(x: 100, y: 100) == Self.blue)
        }
    }

    // capture-annotation::REQ-001/AC-05: the toolbar's side of it, which the flow's own reset does not reach.
    @Test("a new capture starts with no tool selected and the default colour: pressing Rectangle selects it and draws in red")
    func newCaptureStartsWithTheToolbarAtItsDefaults() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            // The first capture leaves the toolbar with Rectangle and blue chosen.
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)
            try pressEscape(overlay)
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }

            // In the second one a first press on Rectangle selects it, as it does on a toolbar with no tool selected: had
            // the toolbar kept the old choice, the press would deselect it and nothing would be drawn.
            let (secondOverlay, secondToolbar) = try await completeSelection(fixture)
            try await pressAnnotationControl(.tool(.rectangle), in: secondToolbar)
            try drag(secondOverlay, from: NSPoint(x: 150, y: 230), to: NSPoint(x: 250, y: 270))
            pumpNativeEvents(secondOverlay)
            try click(secondToolbar, at: try toolbarIconCenter(secondToolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }

            let png = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            // The default red, and the default width of 2 points, which is 4 pixels at 2 pixels per point.
            #expect(png.columns(at: 100, matching: Self.red, in: 90..<110) == [98, 99, 100, 101])
        }
    }

    // capture-annotation::REQ-001/AC-04
    @Test("the width chosen in its menu is the width of the next annotation")
    func chosenWidthIsDrawn() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await chooseFromMenu(.strokeWidth, at: 5, itemWidth: CaptureToolbarMetrics.controlHeight, in: toolbar)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }

            let png = try PNGPixels(png: try #require(fixture.clipboard.written.last))
            // 6 points are 12 pixels, half of them on each side of column 100.
            #expect(png.columns(at: 100, matching: Self.blue, in: 80..<120) == Array(94...105))
        }
    }

    // capture-annotation::REQ-001/AC-07
    @Test("Esc with a menu open closes the menu and keeps the capture; the next Esc leaves it")
    func escapeClosesAnOpenMenuFirst() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let (_, toolbar) = try await completeSelection(fixture)
            try await pressAnnotationControl(.color, in: toolbar)
            let menu = try #require(toolbar.childWindows?.first { $0.isVisible })

            try pressEscapeThroughApplication()
            try await eventually { !menu.isVisible }
            await settleToolbarAction(toolbar)
            #expect(try mainScreenOverlay() != nil && captureToolbar() != nil, "the capture is still there")

            try pressEscapeThroughApplication()
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }
        }
    }

    // The failure mode "Extract or Translate is pressed while a text input is open".
    @Test("Extract and Translate leave an open text input open with its text, and the model gets the Capture", arguments: ["Extract", "Translate"])
    func operationsLeaveAnOpenTextInputOpen(operation: String) async throws {
        try await withAnnotationFixture { fixture, model, display in
            let capture = try await expectedCapture(of: Self.selection, on: display)
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await pressAnnotationControl(.tool(.text), in: toolbar)
            try click(overlay, at: NSPoint(x: 120, y: 290))
            let input = try requireFixture(overlay.firstResponder as? NSTextView)
            try requireFixture(input as? NSTextInputClient).insertText("T", replacementRange: NSRange(location: NSNotFound, length: 0))
            pumpNativeEvents(overlay)

            if operation == "Extract" {
                try await clickExtract(toolbar)
            } else {
                try await clickTranslate(toolbar)
            }
            try await eventually { await fixture.http.imageRequests.count == 1 }

            #expect(sentPNG(try #require(await fixture.http.imageRequests.first)) == capture, "the request carries the Capture")
            #expect(overlay.firstResponder === input && input.string == "T", "the input is open with its text")
            // Each operation's own answer: an extraction is a source text, a translation is segments.
            if operation == "Extract" {
                try await fixture.http.finishImage(source: "Extracted")
            } else {
                try await fixture.http.finishImage(source: "Source", translation: "Translated")
            }
            try await waitForResultIdle(model)
            #expect(resultBoxShowsAResult(), "the operation ended with a result, not an error")
            #expect(overlay.firstResponder === input && input.string == "T", "and stays so after the result is in")
        }
    }

    // The failure mode "The toolbar's Undo or Redo is pressed while a text input is open".
    @Test("the toolbar's Undo and Redo act on the annotations and leave an open text input open with its text")
    func toolbarUndoAndRedoLeaveAnOpenTextInputOpen() async throws {
        try await withAnnotationFixture { fixture, _, _ in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)
            // The rectangle's left edge, middle row; the input opens at (120, 290), well away from it.
            let edge = NSPoint(x: 150, y: 250)
            #expect(Self.looksBlue(try overlayPixel(overlay, at: edge)), "the rectangle is there")
            try await pressAnnotationControl(.tool(.text), in: toolbar)
            try click(overlay, at: NSPoint(x: 120, y: 290))
            let input = try requireFixture(overlay.firstResponder as? NSTextView)
            try requireFixture(input as? NSTextInputClient).insertText("T", replacementRange: NSRange(location: NSNotFound, length: 0))
            pumpNativeEvents(overlay)

            try await pressAnnotationControl(.undo, in: toolbar)
            #expect(try overlayPixel(overlay, at: edge) == Self.white, "the Undo button removed the rectangle")
            #expect(overlay.firstResponder === input && input.string == "T", "and the input is open with its text")

            try await pressAnnotationControl(.redo, in: toolbar)
            #expect(Self.looksBlue(try overlayPixel(overlay, at: edge)), "the Redo button brought it back")
            #expect(overlay.firstResponder === input && input.string == "T", "and the input is still open with its text")
        }
    }

    // The failure mode "the selected display stops being valid".
    @Test("when the selected display changes the capture ends and the annotations go with it")
    func displayChangeDiscardsAnnotations() async throws {
        try await withAnnotationFixture { fixture, _, display in
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

            fixture.displayGeometries = [changedGeometry(display.geometry, scale: true)]
            fixture.displayNotifications.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }

            fixture.displayGeometries = [display.geometry]
            let (_, next) = try await completeSelection(fixture)
            try click(next, at: try toolbarIconCenter(next, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }
            #expect(fixture.clipboard.written.last == (try await expectedCapture(of: Self.selection, on: display)))
        }
    }
}

// MARK: - Helpers of these tests

/// Runs a capture-ready model that may make image requests, on a synthetic display of `pixelScale` pixels per
/// point, and hands the display to the test so it can compute what a crop of it must be.
@MainActor
private func withAnnotationFixture(
    pixelScale: CGFloat = 2,
    stripes: Bool = false,
    _ body: @MainActor (ApplicationFixture, JustSnapApplicationModel, FrozenCaptureDisplay) async throws -> Void
) async throws {
    try await withFixture { fixture in
        fixture.permissionGranted = true
        let display = try syntheticDisplay(pixelScale: pixelScale, stripes: stripes)
        await fixture.capture.provide(display)
        fixture.displayGeometries = [display.geometry]
        await fixture.http.allowImageRequests()
        try await fixture.withModel { model in
            try await makeCaptureReady(model, key: "fixture-annotation-key")
            try await body(fixture, model, display)
        }
    }
}

/// The Capture of a selection given in the overlay's points: the display's frozen frame cropped as the app crops it.
private func expectedCapture(of selection: CGRect, on display: FrozenCaptureDisplay) async throws -> Data {
    let corners = [CGPoint(x: selection.minX, y: selection.minY), CGPoint(x: selection.maxX, y: selection.maxY)].map {
        CaptureCoordinateMapper.pixelPoint(
            fromLocalAppKitPoint: CapturePoint(x: $0.x, y: $0.y), geometry: display.geometry
        )
    }
    let pixels = CaptureSelectionSession.integralRect(from: corners[0], to: corners[1], geometry: display.geometry)
    return try await SRGBPNGCropper().cropPNG(frame: display.frame, displayID: display.geometry.displayID, pixelRect: pixels)
}

/// Presses a control of the toolbar's annotation group, where it renders: counted from the toolbar's right end.
@MainActor
private func pressAnnotationControl(_ item: CaptureAnnotationToolbarItem, in toolbar: NSWindow) async throws {
    pumpNativeEvents(toolbar)
    let bounds = try requireFixture(toolbar.contentView).bounds
    let gap = CaptureToolbarMetrics.controlGap
    let items = CaptureAnnotationToolbarItem.group
    let index = try requireFixture(items.firstIndex(of: item))
    let groupLeft = operationsRightEdge(in: bounds) + gap + CaptureToolbarMetrics.separatorWidth + gap
    let before = items[..<index].map { CaptureAnnotationToolbarMetrics.width(of: $0) + gap }.reduce(0, +)
    try click(toolbar, at: NSPoint(
        x: groupLeft + before + CaptureAnnotationToolbarMetrics.width(of: item) / 2,
        y: bounds.midY
    ))
    await settleToolbarAction(toolbar)
}

/// Opens the colour menu and presses a colour where it renders.
@MainActor
private func chooseColor(_ color: CaptureAnnotationColor, in toolbar: NSWindow) async throws {
    let index = try requireFixture(CaptureAnnotationColor.allCases.firstIndex(of: color))
    try await chooseFromMenu(.color, at: index, itemWidth: CaptureAnnotationToolbarMetrics.swatchWidth, in: toolbar)
}

/// Opens the menu of a toolbar button and presses its item `index`, counted from the menu's left end.
@MainActor
private func chooseFromMenu(
    _ button: CaptureAnnotationToolbarItem, at index: Int, itemWidth: CGFloat, in toolbar: NSWindow
) async throws {
    try await pressAnnotationControl(button, in: toolbar)
    let menu = try requireFixture(toolbar.childWindows?.first { $0.isVisible })
    let x = CaptureToolbarMetrics.padding + (CGFloat(index) + 0.5) * itemWidth + CGFloat(index) * CaptureToolbarMetrics.controlGap
    pumpNativeEvents(menu)
    try click(menu, at: NSPoint(x: x, y: try requireFixture(menu.contentView).bounds.midY))
    await settleToolbarAction(toolbar)
    try await eventually { !menu.isVisible }
}

/// A command-key press, delivered as the application delivers it: through `NSApp` to the key window.
@MainActor
private func pressCommandKey(_ key: String, in window: NSWindow) throws {
    NSApp.sendEvent(try requireFixture(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.command],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
        characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: key == "z" ? 6 : 16
    )))
}

/// Whether the result box shows a result, not an error.
@MainActor
private func resultBoxShowsAResult() -> Bool {
    if case .text? = resultBoxPresentation()?.body { return true }
    return false
}

/// Red, green, blue and alpha the overlay renders at one point of its window.
@MainActor
private func overlayPixel(_ overlay: NSWindow, at point: NSPoint) throws -> [Int] {
    let layer = try requireFixture(overlay.contentView?.layer)
    let space = try requireFixture(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try requireFixture(CGContext(
        data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.translateBy(x: -point.x, y: -point.y)
    layer.render(in: context)
    let data = try requireFixture(context.data)
    return (0..<4).map { Int(data.load(fromByteOffset: $0, as: UInt8.self)) }
}
