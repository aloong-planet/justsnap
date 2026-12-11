import AppKit
import SwiftUI
import Testing
import JustSnapCapture
import JustSnapCaptureUI
import JustSnapCore
@testable import JustSnapUI

// The annotation group of the capture toolbar (capture-annotation::REQ-001, v1-core::REQ-013/AC-01).
// Positions come from the toolbar's fixed geometry counted from its right end, as the icon button tests do;
// the group's own controls are counted from `CaptureAnnotationToolbarItem.group`.
// Not covered here, checked on the installed build: dragging the stroke width slider, which tracks the
// pointer in a loop that synthetic events cannot drive, and the tooltips, which only a real pointer shows. The
// SwiftUI accessibility tree is not built in a test process, so the labels are read from the list the view
// is drawn from, and the order of the controls on screen is proven by pressing at each one's position.
private let englishLabels: [String?] = [
    "Rectangle", "Ellipse", "Arrow", "Line", "Pen", "Mosaic", "Blur", "Text", "Number", nil, "Red", "Orange", "Green", "Blue", "Purple", "Black", "White", "Stroke Width", nil, "Undo", "Redo",
]
private let chineseLabels: [String?] = [
    "矩形", "椭圆", "箭头", "直线", "画笔", "马赛克", "模糊", "文字", "序号", nil, "红色", "橙色", "绿色", "蓝色", "紫色", "黑色", "白色", "粗细", nil, "撤销", "重做",
]

@Suite("Capture annotation toolbar", .serialized)
@MainActor
struct CaptureAnnotationToolbarTests {
    // capture-annotation::REQ-001/AC-01
    @Test(
        "the group lists the nine tools, a divider, the seven colours, the stroke width, a divider, Undo and Redo, each named in the UI language",
        arguments: [
            (language: EffectiveApplicationLanguage.english, labels: englishLabels),
            (language: EffectiveApplicationLanguage.simplifiedChinese, labels: chineseLabels),
        ]
    )
    func groupReadsLeftToRight(language: EffectiveApplicationLanguage, labels: [String?]) {
        LocalizationTestCoordinator.withExclusiveAccess {
            JustSnapLocalization.configure(effectiveLanguage: language)

            #expect(CaptureAnnotationToolbarItem.group.map(\.label) == labels)
        }
    }

    // capture-annotation::REQ-001/AC-01, v1-core::REQ-013/AC-01
    @Test("the controls sit on screen in the order of the list, between Extract and Translate on the left and Copy, Save and Close on the right")
    func controlsSitInListOrder() throws {
        let log = ActionLog()
        let state = CaptureAnnotationToolbarState()
        state.history = CaptureAnnotationHistory(canUndo: true, canRedo: true)
        state.onSettingsChange = { log.settings.append($0) }
        state.onUndo = { log.actions.append("undo") }
        state.onRedo = { log.actions.append("redo") }
        let window = try toolbarWindow(annotation: state, log: log)
        defer { window.orderOut(nil) }
        let midY = try #require(window.contentView).bounds.midY

        // Extract is the first control: 3 pt toolbar padding, then 9 pt of the button's own padding.
        try pressToolbar(window, at: NSPoint(x: 6, y: midY))
        for (index, item) in CaptureAnnotationToolbarItem.group.enumerated() {
            switch item {
            case .tool, .color, .undo, .redo:
                try pressToolbar(window, at: center(of: index, in: window))
            case .strokeWidth, .divider:
                break
            }
        }
        for fromEnd in [2, 1, 0] {
            try pressToolbar(window, at: boxCenter(window, fromEnd: fromEnd))
        }

        #expect(log.actions == ["extract", "undo", "redo", "copy", "save", "close"])
        // Each tool in turn replaced the one before it (capture-annotation::REQ-001/AC-03), in the order of
        // capture-annotation::REQ-001/AC-01; then each colour, with the last tool still selected. Red was already
        // the colour, so pressing it changed nothing.
        #expect(log.settings == [
            CaptureAnnotationSettings(tool: .rectangle, color: .red),
            CaptureAnnotationSettings(tool: .ellipse, color: .red),
            CaptureAnnotationSettings(tool: .arrow, color: .red),
            CaptureAnnotationSettings(tool: .line, color: .red),
            CaptureAnnotationSettings(tool: .pen, color: .red),
            CaptureAnnotationSettings(tool: .mosaic, color: .red),
            CaptureAnnotationSettings(tool: .blur, color: .red),
            CaptureAnnotationSettings(tool: .text, color: .red),
            CaptureAnnotationSettings(tool: .number, color: .red),
            CaptureAnnotationSettings(tool: .number, color: .orange),
            CaptureAnnotationSettings(tool: .number, color: .green),
            CaptureAnnotationSettings(tool: .number, color: .blue),
            CaptureAnnotationSettings(tool: .number, color: .purple),
            CaptureAnnotationSettings(tool: .number, color: .black),
            CaptureAnnotationSettings(tool: .number, color: .white),
        ])
    }

    // capture-annotation::REQ-001/AC-03
    @Test("no tool is selected at first; pressing the tool selects it, and pressing it again deselects it")
    func toolSelectsAndDeselects() throws {
        let log = ActionLog()
        let state = CaptureAnnotationToolbarState()
        state.onSettingsChange = { log.settings.append($0) }
        #expect(state.settings.tool == nil)
        let window = try toolbarWindow(annotation: state, log: log)
        defer { window.orderOut(nil) }
        let tool = center(of: 0, in: window)

        try pressToolbar(window, at: tool)
        #expect(state.settings.tool == .rectangle)
        try pressToolbar(window, at: tool)
        #expect(state.settings.tool == nil)

        #expect(log.settings == [CaptureAnnotationSettings(tool: .rectangle), CaptureAnnotationSettings()])
    }

    // capture-annotation::REQ-001/AC-03: the selected tool shows in the selected state.
    @Test("the selected tool looks selected, and only while it is")
    func selectedToolLooksSelected() throws {
        let state = CaptureAnnotationToolbarState()
        let window = try toolbarWindow(annotation: state, log: ActionLog())
        defer { window.orderOut(nil) }
        let view = try #require(window.contentView)
        // The corner of the tool's box, clear of its icon: the selected state tints the whole box.
        let box = boxRect(of: 0, in: window)
        let corner = NSPoint(x: box.minX + 2, y: box.maxY - 2)
        let plain = try renderedColor(view, at: corner)

        state.toggle(.rectangle)
        try waitUntil { (try? renderedColor(view, at: corner)) != plain }
        state.toggle(.rectangle)
        try waitUntil { (try? renderedColor(view, at: corner)) == plain }
    }

    // capture-annotation::REQ-001/AC-04
    @Test("each swatch is its colour, and the default red is ringed and no other")
    func swatchesShowTheirColoursAndRing() throws {
        let state = CaptureAnnotationToolbarState()
        let window = try toolbarWindow(annotation: state, log: ActionLog())
        defer { window.orderOut(nil) }
        let view = try #require(window.contentView)
        let hexes: [UInt32] = [0xE23B3B, 0xF59E0B, 0x22C55E, 0x2D84C4, 0x7C3AED, 0x111111, 0xFFFFFF]
        let first = try #require(CaptureAnnotationToolbarItem.group.firstIndex(of: .color(.red)))

        for (offset, hex) in hexes.enumerated() {
            let swatch = center(of: first + offset, in: window)
            let rendered = try renderedColor(view, at: swatch)
            // Rendering converts colours between the display's profile and sRGB, so the swatch is compared with a
            // plain block of the same sRGB colour rendered the same way, not with the number.
            let expected = try referenceColor(hex)
            #expect(zip(rendered, expected).allSatisfy { abs($0 - $1) < 0.02 }, "swatch \(offset): \(rendered) vs \(expected)")
        }
        #expect(Set(try (0..<hexes.count).map { try renderedColor(view, at: center(of: first + $0, in: window)) }).count == hexes.count,
                "the seven swatches are seven different colours")

        // The ring is the accent colour at the swatch's left edge; the next swatch has none.
        func ring(_ offset: Int) throws -> [CGFloat] {
            let swatch = center(of: first + offset, in: window)
            return try renderedColor(view, at: NSPoint(x: swatch.x - CaptureAnnotationToolbarMetrics.swatchWidth / 2 + 0.75, y: swatch.y))
        }
        let ringed = try ring(0)
        let plain = try ring(1)
        #expect(ringed != plain)
        #expect(ringed[2] > ringed[0], "the accent is blue-ish, not the swatch or the background")

        state.choose(.orange)
        try waitUntil { (try? ring(0)) == plain }
        try waitUntil { (try? ring(1)) == ringed }
    }

    // capture-annotation::REQ-001/AC-04
    @Test("the stroke width starts at 2 and stays within 1 to 6, and each change of width or colour is passed on")
    func widthAndColourSettings() {
        let log = ActionLog()
        let state = CaptureAnnotationToolbarState()
        state.onSettingsChange = { log.settings.append($0) }
        #expect(state.settings == CaptureAnnotationSettings(tool: nil, color: .red, width: 2))

        state.setWidth(5)
        state.setWidth(9)
        state.setWidth(0)
        state.setWidth(1)
        state.choose(.blue)

        #expect(log.settings.map(\.width) == [5, 6, 1, 1])
        #expect(log.settings.last == CaptureAnnotationSettings(tool: nil, color: .blue, width: 1))
    }

    // capture-annotation::REQ-001/AC-06
    @Test("Undo and Redo are disabled while there is nothing to undo or redo")
    func undoAndRedoFollowTheHistory() throws {
        let log = ActionLog()
        let state = CaptureAnnotationToolbarState()
        state.onUndo = { log.actions.append("undo") }
        state.onRedo = { log.actions.append("redo") }
        let window = try toolbarWindow(annotation: state, log: log)
        defer { window.orderOut(nil) }
        let undo = center(of: try #require(CaptureAnnotationToolbarItem.group.firstIndex(of: .undo)), in: window)
        let redo = center(of: try #require(CaptureAnnotationToolbarItem.group.firstIndex(of: .redo)), in: window)

        try pressToolbar(window, at: undo)
        try pressToolbar(window, at: redo)
        #expect(log.actions.isEmpty)

        state.history = CaptureAnnotationHistory(canUndo: true, canRedo: false)
        settle()
        try pressToolbar(window, at: undo)
        try pressToolbar(window, at: redo)
        #expect(log.actions == ["undo"], "Redo stays disabled until there is something to redo")

        state.history = CaptureAnnotationHistory(canUndo: false, canRedo: true)
        settle()
        try pressToolbar(window, at: undo)
        try pressToolbar(window, at: redo)
        #expect(log.actions == ["undo", "redo"])
    }

    // capture-annotation::REQ-001/AC-05: the toolbar's side of it.
    @Test("a new capture puts the toolbar back to no tool, the default colour and width, and nothing to undo")
    func resetReturnsToTheDefaults() {
        let state = CaptureAnnotationToolbarState()
        state.toggle(.rectangle)
        state.choose(.purple)
        state.setWidth(6)
        state.history = CaptureAnnotationHistory(canUndo: true, canRedo: true)

        state.reset()

        #expect(state.settings == CaptureAnnotationSettings())
        #expect(state.history == CaptureAnnotationHistory())
    }

    // capture-annotation::REQ-001/AC-02
    @Test("the icons are drawn at the size of the box they are given, strokes included")
    func iconsScaleWithTheirBox() {
        // Lucide rectangle-horizontal: x 2...22 and y 6...18 on the 24 grid, 2 units of stroke around it.
        let large = LibraryIconShape(icon: .rectangleHorizontal).path(in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect
        let small = LibraryIconShape(icon: .rectangleHorizontal).path(in: CGRect(x: 0, y: 0, width: 12, height: 12)).boundingRect
        #expect(large.isClose(to: CGRect(x: 1, y: 5, width: 22, height: 14)), "\(large)")
        #expect(small.isClose(to: CGRect(x: 0.5, y: 2.5, width: 11, height: 7)), "\(small)")

        // Lucide undo-2 and redo-2 mirror each other across the grid's middle.
        let undo = LibraryIconShape(icon: .undo2).path(in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect
        let redo = LibraryIconShape(icon: .redo2).path(in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect
        #expect(undo.isClose(to: CGRect(x: 3, y: 3, width: 18, height: 18)), "\(undo)")
        #expect(redo.isClose(to: CGRect(x: 3, y: 3, width: 18, height: 18)), "\(redo)")
    }

    // capture-annotation::REQ-001/AC-02: the tools' icons are drawn from their libraries' data. The expected boxes come
    // from that data, with the 2 unit round stroke around an outline's lines, not from the shape code.
    @Test(
        "the tools' icons span the cells of their library drawings, an outline with its stroke and a filled icon without",
        arguments: [
            // circle: centre (12, 12), radius 10.
            (icon: LibraryIcon.circle, box: CGRect(x: 1, y: 1, width: 22, height: 22)),
            // arrow-up-right: the corner (7, 7) to (17, 7) to (17, 17), and the shaft from (7, 17) to (17, 7).
            (icon: LibraryIcon.arrowUpRight, box: CGRect(x: 6, y: 6, width: 12, height: 12)),
            // slash: from (22, 2) to (2, 22), the ends rounded.
            (icon: LibraryIcon.slash, box: CGRect(x: 1, y: 1, width: 22, height: 22)),
            // pencil: its tip at the bottom left reaches 2 and its eraser end at the top right reaches 22 each way, the
            // end of the body a half circle whose radius the reader must scale up to reach its end point.
            (icon: LibraryIcon.pencil, box: CGRect(x: 1, y: 1, width: 22, height: 22)),
            // texture (Tabler): the seven slashes' ends lie on 3 and 21 both ways, and the stroke adds 1 around them.
            (icon: LibraryIcon.texture, box: CGRect(x: 2, y: 2, width: 20, height: 20)),
            // blur_on (Material Symbols, filled, on a 960 unit grid whose top is -960): its dots reach 100 and 860 unit
            // across and 100 and 860 down, which are 2.5 and 21.5 of 24, and there is no stroke to add.
            (icon: LibraryIcon.blurOn, box: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)),
            // type (Lucide): the bar from (4, 4) to (20, 4) with its ends turned down to y 7, the stem from (12, 4) to
            // (12, 20) and the foot from (9, 20) to (15, 20), so the drawing spans 4 to 20 both ways, plus the stroke.
            (icon: LibraryIcon.type, box: CGRect(x: 3, y: 3, width: 18, height: 18)),
            // circle-number-1 (Tabler): the circle of radius 9 round (12, 12), with a 1 inside it.
            (icon: LibraryIcon.circleNumber1, box: CGRect(x: 2, y: 2, width: 20, height: 20)),
        ]
    )
    func shapeIconsSpanTheirDrawing(icon: LibraryIcon, box: CGRect) {
        let drawn = LibraryIconShape(icon: icon).path(in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect

        #expect(drawn.isClose(to: box), "\(drawn)")
    }

    // capture-annotation::REQ-001/AC-01, capture-annotation::REQ-001/AC-02
    @Test("each tool shows the icon the spec names for it, in the order of the toolbar")
    func toolsShowTheirIcons() {
        #expect(
            CaptureAnnotationTool.allCases.map(\.icon)
                == [.rectangleHorizontal, .circle, .arrowUpRight, .slash, .pencil, .texture, .blurOn, .type, .circleNumber1]
        )
    }
}

@MainActor
private final class ActionLog {
    var settings: [CaptureAnnotationSettings] = []
    var actions: [String] = []
}

@MainActor
private func toolbarWindow(annotation: CaptureAnnotationToolbarState, log: ActionLog) throws -> NSWindow {
    let hosting = NSHostingView(rootView: CaptureOperationToolbar(
        state: CaptureToolbarState(targetLanguageCode: "en"),
        annotation: annotation,
        targetLanguages: [TargetLanguageOption(code: "en", name: "English")],
        onStart: { log.actions.append($0 == .extract ? "extract" : "translate") },
        onTargetLanguageChange: { _ in },
        onCopy: { log.actions.append("copy") },
        onSave: { log.actions.append("save") },
        onCancel: { log.actions.append("close") }
    ))
    hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.appearance = NSAppearance(named: .aqua)
    window.orderFrontRegardless()
    hosting.layoutSubtreeIfNeeded()
    return window
}

/// Where the annotation group starts: past the operation controls, their gap, the divider and its gap.
@MainActor
private func groupLeft(of window: NSWindow) -> CGFloat {
    let gap = JustSnapUIConstants.toolbarControlGap
    let size = JustSnapUIConstants.toolbarControlHeight
    let bounds = window.contentView?.bounds ?? .zero
    // Counted from the right end: padding, Copy, Save and Close with their gaps, the divider, the group.
    return bounds.maxX - JustSnapUIConstants.toolbarPadding - 3 * size - 3 * gap - 1 - gap
        - CaptureAnnotationToolbarMetrics.width()
}

@MainActor
private func boxRect(of index: Int, in window: NSWindow) -> CGRect {
    let items = CaptureAnnotationToolbarItem.group
    let gap = JustSnapUIConstants.toolbarControlGap
    let before = items[..<index].map { CaptureAnnotationToolbarMetrics.width(of: $0) + gap }.reduce(0, +)
    let width = CaptureAnnotationToolbarMetrics.width(of: items[index])
    let bounds = window.contentView?.bounds ?? .zero
    return CGRect(
        x: groupLeft(of: window) + before, y: bounds.midY - JustSnapUIConstants.toolbarControlHeight / 2,
        width: width, height: JustSnapUIConstants.toolbarControlHeight
    )
}

/// Centre of the toolbar's icon button `fromEnd` places before its last one (0 is Close, 1 Save, 2 Copy).
@MainActor
private func boxCenter(_ window: NSWindow, fromEnd index: Int) -> NSPoint {
    let bounds = window.contentView?.bounds ?? .zero
    let size = JustSnapUIConstants.toolbarControlHeight
    let last = bounds.maxX - JustSnapUIConstants.toolbarPadding - size / 2
    return NSPoint(x: last - CGFloat(index) * (size + JustSnapUIConstants.toolbarControlGap), y: bounds.midY)
}

@MainActor
private func center(of index: Int, in window: NSWindow) -> NSPoint {
    let box = boxRect(of: index, in: window)
    return NSPoint(x: box.midX, y: box.midY)
}

/// Lets the toolbar take a state change: the hosting view updates on the next turns of the run loop.
@MainActor
private func settle() {
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
}

/// What a plain block of the sRGB colour renders as in the same way, for comparing rendered fills.
@MainActor
private func referenceColor(_ hex: UInt32) throws -> [CGFloat] {
    let color = Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                      blue: Double(hex & 0xFF) / 255, opacity: 1)
    let hosting = NSHostingView(rootView: color.frame(width: 20, height: 20))
    hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.appearance = NSAppearance(named: .aqua)
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    return try renderedColor(hosting, at: NSPoint(x: 10, y: 10))
}

@MainActor
private func pressToolbar(_ window: NSWindow, at point: NSPoint) throws {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1
        )))
    }
}

@MainActor
private func renderedColor(_ view: NSView, at point: NSPoint) throws -> [CGFloat] {
    view.layoutSubtreeIfNeeded()
    let representation = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: representation)
    let scale = CGFloat(representation.pixelsWide) / view.bounds.width
    let color = try #require(representation.colorAt(
        x: Int(point.x * scale),
        y: Int((view.bounds.height - point.y) * scale)
    )?.usingColorSpace(.sRGB))
    return [color.redComponent, color.greenComponent, color.blueComponent]
}

private extension CGRect {
    func isClose(to other: CGRect, tolerance: CGFloat = 0.05) -> Bool {
        abs(minX - other.minX) < tolerance && abs(minY - other.minY) < tolerance
            && abs(width - other.width) < tolerance && abs(height - other.height) < tolerance
    }
}
