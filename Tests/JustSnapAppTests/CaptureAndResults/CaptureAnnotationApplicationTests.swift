import AppKit
import Foundation
import Testing
import JustSnapCapture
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
// with a physical pointer.
extension ProviderApplicationTests {
    private static let blue = [45, 132, 196, 255]
    private static let white = [255, 255, 255, 255]
    private static let selection = CGRect(x: 100, y: 200, width: 200, height: 100)

    /// Chooses the Rectangle tool and blue, and draws the rectangle described above.
    @MainActor
    private static func drawBlueRectangle(overlay: NSWindow, toolbar: NSWindow) async throws {
        try await pressAnnotationControl(.tool(.rectangle), in: toolbar)
        try await pressAnnotationControl(.color(.blue), in: toolbar)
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

            let png = try #require(fixture.clipboard.written.last)
            #expect(try pngSize(png) == (400, 200), "200 × 100 points at 2 pixels per point")
            #expect(try pngPixel(png, x: 100, y: 100) == Self.blue, "the left edge")
            // The 2 point stroke is 4 pixels wide: columns 98 to 101.
            #expect(try pngPixel(png, x: 98, y: 100) == Self.blue)
            #expect(try pngPixel(png, x: 97, y: 100) == Self.white)
            #expect(try pngPixel(png, x: 102, y: 100) == Self.white)
            #expect(try pngPixel(png, x: 200, y: 60) == Self.blue, "the top edge")
            #expect(try pngPixel(png, x: 200, y: 100) == Self.white, "inside the outline")
            #expect(try pngPixel(png, x: 350, y: 100) == Self.white)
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

            let png = try Data(contentsOf: target)
            #expect(try pngSize(png) == (400, 200))
            #expect(try pngPixel(png, x: 100, y: 100) == Self.blue)
            #expect(try pngPixel(png, x: 200, y: 100) == Self.white)
            #expect(fixture.imageSaver.requests.last?.png == png, "the panel was given the annotated picture")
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
    @Test("the model, the managed capture file and both reruns get the Capture without the rectangle")
    func annotationsNeverReachTheModelOrHistory() async throws {
        try await withAnnotationFixture { fixture, model, display in
            let capture = try await expectedCapture(of: Self.selection, on: display)
            let (overlay, toolbar) = try await completeSelection(fixture)
            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)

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
            let png = try #require(fixture.clipboard.written.last)
            #expect(try pngPixel(png, x: 100, y: 100) == Self.blue, "the first rectangle is still there")
            // A second rectangle would have its left edge 20 points into the selection, at column 40.
            #expect(try pngPixel(png, x: 40, y: 100) == Self.white)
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

            try await Self.drawBlueRectangle(overlay: overlay, toolbar: toolbar)
            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 1))
            #expect(fixture.clipboard.written.isEmpty && fixture.imageSaver.requests.isEmpty, "Copy and Save are disabled")

            try await pressAnnotationControl(.undo, in: toolbar)
            try await pressAnnotationControl(.redo, in: toolbar)

            try await fixture.http.finishImage(source: "Extracted")
            try await waitForResultIdle(model)
            try click(toolbar, at: try toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { fixture.clipboard.written.count == 1 }
            let png = try #require(fixture.clipboard.written.last)
            #expect(try pngPixel(png, x: 100, y: 100) == Self.blue, "the rectangle came back with Redo")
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
