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
// Not covered here, checked on the installed build: the tooltips, which only a real pointer shows. The
// SwiftUI accessibility tree is not built in a test process, so the labels are read from the list the view
// is drawn from, and the order of the controls on screen is proven by pressing at each one's position.
private let englishLabels: [String?] = [
    "Rectangle", "Ellipse", "Arrow", "Line", "Pen", "Mosaic", "Blur", "Text", "Number", nil, "Color: Red", "Stroke Width: 2", nil, "Undo", "Redo",
]
private let chineseLabels: [String?] = [
    "矩形", "椭圆", "箭头", "直线", "画笔", "马赛克", "模糊", "文字", "序号", nil, "颜色：红色", "粗细：2", nil, "撤销", "重做",
]

@Suite("Capture annotation toolbar", .serialized)
@MainActor
struct CaptureAnnotationToolbarTests {
    // capture-annotation::REQ-001/AC-01
    @Test(
        "the group lists the nine tools, a divider, the colour, the stroke width, a divider, Undo and Redo, each named in the UI language with the colour and width in use",
        arguments: [
            (language: EffectiveApplicationLanguage.english, labels: englishLabels),
            (language: EffectiveApplicationLanguage.simplifiedChinese, labels: chineseLabels),
        ]
    )
    func groupReadsLeftToRight(language: EffectiveApplicationLanguage, labels: [String?]) {
        LocalizationTestCoordinator.withExclusiveAccess {
            JustSnapLocalization.configure(effectiveLanguage: language)

            #expect(CaptureAnnotationToolbarItem.group.map { $0.label(for: CaptureAnnotationSettings()) } == labels)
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

        // Extract is the first control: 4 pt toolbar padding, then 7 pt of the button's own padding.
        try press(window, at: NSPoint(x: 6, y: midY))
        for (index, item) in CaptureAnnotationToolbarItem.group.enumerated() {
            switch item {
            case .tool, .undo, .redo:
                try press(window, at: center(of: index, in: window))
            case .color, .strokeWidth, .divider:
                break
            }
        }
        for fromEnd in [2, 1, 0] {
            try press(window, at: boxCenter(window, fromEnd: fromEnd))
        }

        #expect(log.actions == ["extract", "undo", "redo", "copy", "save", "close"])
        // Each tool in turn replaced the one before it (capture-annotation::REQ-001/AC-03), in the order of
        // capture-annotation::REQ-001/AC-01.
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

        try press(window, at: tool)
        #expect(state.settings.tool == .rectangle)
        try press(window, at: tool)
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
        // The edge of the tool's box, clear of its icon: the selected state fills the whole box.
        let box = boxRect(of: 0, in: window)
        let edge = NSPoint(x: box.minX + 2, y: box.midY)
        let plain = try renderedColor(view, at: edge)

        state.toggle(.rectangle)
        try waitUntil { (try? renderedColor(view, at: edge)) != plain }
        state.toggle(.rectangle)
        try waitUntil { (try? renderedColor(view, at: edge)) == plain }
    }

    // capture-annotation::REQ-001/AC-04
    @Test("each colour in the menu is its colour, and the one in use is ringed and no other")
    func colourMenuShowsTheColoursAndRing() throws {
        let hexes: [UInt32] = [0xE23B3B, 0xF59E0B, 0x22C55E, 0x2D84C4, 0x7C3AED, 0x111111, 0xFFFFFF]
        #expect(CaptureAnnotationColor.allCases.count == hexes.count)
        for (selected, color) in CaptureAnnotationColor.allCases.enumerated() {
            let view = NSHostingView(rootView: CaptureAnnotationColorMenu(selected: color) { _ in })
            let window = try lightWindow(view)
            defer { window.orderOut(nil) }
            for (index, hex) in hexes.enumerated() {
                let swatch = menuPoint(index, itemWidth: CaptureAnnotationToolbarMetrics.swatchWidth, in: view)
                let rendered = try renderedColor(view, at: swatch)
                // Rendering converts colours between the display's profile and sRGB, so the colour is compared with a
                // plain block of the same sRGB colour rendered the same way, not with the number.
                let expected = try referenceColor(hex)
                #expect(zip(rendered, expected).allSatisfy { abs($0 - $1) < 0.02 }, "colour \(index): \(rendered) vs \(expected)")
                // The ring runs along the edge of the colour's own box; the surface is nearly white there.
                let edge = try renderedColor(view, at: NSPoint(x: swatch.x - CaptureAnnotationToolbarMetrics.swatchWidth / 2 + 0.75, y: swatch.y))
                #expect((edge.min()! < 0.9) == (index == selected), "ring at \(index) with \(selected) selected: \(edge)")
            }
        }
    }

    // capture-annotation::REQ-001/AC-04, capture-annotation::REQ-001/AC-07
    @Test("pressing a colour or a width in its menu chooses it and closes the menu")
    func menusChooseAndClose() throws {
        let log = ActionLog()
        let state = CaptureAnnotationToolbarState()
        state.onSettingsChange = { log.settings.append($0) }
        let window = try toolbarWindow(annotation: state, log: log)
        defer { window.orderOut(nil) }

        for (item, count, width) in [
            (CaptureAnnotationToolbarItem.color, 7, CaptureAnnotationToolbarMetrics.swatchWidth),
            (.strokeWidth, 6, CaptureToolbarMetrics.controlHeight),
        ] {
            for index in 0..<count {
                let menu = try openMenu(item, in: window)
                try press(menu, at: menuPoint(index, itemWidth: width, in: try #require(menu.contentView)))
                try waitUntil { openMenus(of: window).isEmpty }
            }
        }

        // Red and the width 2 were already in use when they were pressed, so choosing red changed nothing; the
        // width had been set to 1 before 2 was pressed.
        #expect(log.settings.map(\.color) == [.orange, .green, .blue, .purple, .black, .white] + Array(repeating: .white, count: 6))
        #expect(log.settings.map(\.width) == Array(repeating: 2, count: 6) + [1, 2, 3, 4, 5, 6])
    }

    // capture-annotation::REQ-001/AC-07
    @Test("an open menu closes on its own button, on a press elsewhere in the toolbar, which still acts, and on another menu's button")
    func menuClosesOnOtherPresses() throws {
        let log = ActionLog()
        let state = CaptureAnnotationToolbarState()
        let window = try toolbarWindow(annotation: state, log: log)
        defer { window.orderOut(nil) }
        let colour = center(of: try index(of: .color), in: window)
        let width = center(of: try index(of: .strokeWidth), in: window)

        let first = try openMenu(.color, in: window)
        try pressThroughApplication(window, at: colour)
        try waitUntil { !first.isVisible }
        settle()
        #expect(openMenus(of: window).isEmpty, "the press on the button did not open it again")

        let second = try openMenu(.color, in: window)
        try pressThroughApplication(window, at: center(of: 0, in: window))
        try waitUntil { !second.isVisible }
        #expect(state.settings.tool == .rectangle)

        let third = try openMenu(.color, in: window)
        try pressThroughApplication(window, at: width)
        try waitUntil { !third.isVisible && openMenus(of: window).count == 1 }
        // The six widths of 28 points and their gaps, in the menu's padding.
        let menu = try #require(openMenus(of: window).first)
        #expect(menu.frame.width == 186)
    }

    // capture-annotation::REQ-001/AC-07
    @Test("a menu does not come back with a toolbar that was hidden while a new capture started")
    func suspendingTheToolbarClosesTheMenu() throws {
        let screen = try #require(NSScreen.main)
        let controller = CaptureToolbarPanelController()
        defer { controller.hide() }
        controller.show(
            content: annotationToolbar(CaptureAnnotationToolbarState(), log: ActionLog()),
            below: CGRect(x: screen.visibleFrame.minX + 50, y: screen.visibleFrame.midY, width: 200, height: 100),
            on: screen
        )
        controller.panel.contentView?.layoutSubtreeIfNeeded()
        let menu = try openMenu(.color, in: controller.panel)
        #expect(menu.level.rawValue > controller.panel.level.rawValue)
        #expect(menu.frame.maxY == controller.panel.frame.minY - 4, "below a toolbar that is below the selection")
        // A window's size is whole points, the toolbar's is whole pixels.
        let toolbarWidth = try #require(controller.panel.contentView).fittingSize.width
        #expect(abs(controller.panel.frame.width - toolbarWidth) < 1, "the window is as wide as the toolbar")
        #expect(controller.panel.hasShadow, "the toolbar's shadow is its window's (v1-core::REQ-013/AC-08)")

        controller.suspend()
        controller.resume()
        settle()

        #expect(controller.panel.isVisible)
        #expect(!menu.isVisible && openMenus(of: controller.panel).isEmpty)
    }

    // capture-annotation::REQ-001/AC-07: a toolbar of 700 by 36 points at (100, 400), its button centred on x 600, and
    // a menu of 188 by 36.
    @Test("a menu is centred on its button on the side away from the selection, flips when the screen ends there, and stays on screen", arguments: [
        (upward: false, screen: CGRect(x: 0, y: 0, width: 1000, height: 800), origin: CGPoint(x: 506, y: 360)),
        (upward: true, screen: CGRect(x: 0, y: 0, width: 1000, height: 800), origin: CGPoint(x: 506, y: 440)),
        (upward: false, screen: CGRect(x: 0, y: 396, width: 1000, height: 404), origin: CGPoint(x: 506, y: 440)),
        (upward: true, screen: CGRect(x: 0, y: 0, width: 1000, height: 440), origin: CGPoint(x: 506, y: 360)),
        (upward: false, screen: CGRect(x: 0, y: 0, width: 640, height: 800), origin: CGPoint(x: 452, y: 360)),
        (upward: false, screen: CGRect(x: 550, y: 0, width: 640, height: 800), origin: CGPoint(x: 550, y: 360)),
    ])
    func menuPlacement(upward: Bool, screen: CGRect, origin: CGPoint) {
        #expect(CaptureToolbarMenuPlacement.origin(
            menuSize: CGSize(width: 188, height: 36),
            button: CGRect(x: 578, y: 404, width: 44, height: 28),
            toolbar: CGRect(x: 100, y: 400, width: 700, height: 36),
            opensUpward: upward,
            visibleScreenFrame: screen
        ) == origin)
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

        try press(window, at: undo)
        try press(window, at: redo)
        #expect(log.actions.isEmpty)

        state.history = CaptureAnnotationHistory(canUndo: true, canRedo: false)
        settle()
        try press(window, at: undo)
        try press(window, at: redo)
        #expect(log.actions == ["undo"], "Redo stays disabled until there is something to redo")

        state.history = CaptureAnnotationHistory(canUndo: false, canRedo: true)
        settle()
        try press(window, at: undo)
        try press(window, at: redo)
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
private func annotationToolbar(_ annotation: CaptureAnnotationToolbarState, log: ActionLog) -> CaptureOperationToolbar {
    CaptureOperationToolbar(
        state: CaptureToolbarState(targetLanguageCode: "en"),
        annotation: annotation,
        targetLanguages: [TargetLanguageOption(code: "en", name: "English")],
        onStart: { log.actions.append($0 == .extract ? "extract" : "translate") },
        onTargetLanguageChange: { _ in },
        onCopy: { log.actions.append("copy") },
        onSave: { log.actions.append("save") },
        onCancel: { log.actions.append("close") }
    )
}

@MainActor
private func toolbarWindow(annotation: CaptureAnnotationToolbarState, log: ActionLog) throws -> NSWindow {
    try lightWindow(NSHostingView(rootView: annotationToolbar(annotation, log: log)))
}

/// A window as big as the view, in the light appearance.
@MainActor
private func lightWindow<Content: View>(_ hosting: NSHostingView<Content>) throws -> NSWindow {
    hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.appearance = NSAppearance(named: .aqua)
    window.orderFrontRegardless()
    // Measured again in the window, where text rounds to the display's pixels.
    window.setContentSize(hosting.fittingSize)
    hosting.layoutSubtreeIfNeeded()
    return window
}

@MainActor
private func index(of item: CaptureAnnotationToolbarItem) throws -> Int {
    try #require(CaptureAnnotationToolbarItem.group.firstIndex(of: item))
}

@MainActor
private func openMenus(of window: NSWindow) -> [NSWindow] {
    (window.childWindows ?? []).filter { $0 is CaptureToolbarMenuPanel && $0.isVisible }
}

/// Presses the item's button and returns the menu it opens.
@MainActor
private func openMenu(_ item: CaptureAnnotationToolbarItem, in window: NSWindow) throws -> NSWindow {
    // A menu closed by the last press is gone from the view after a turn of the run loop.
    settle()
    try press(window, at: center(of: try index(of: item), in: window))
    try waitUntil { openMenus(of: window).count == 1 }
    let menu = try #require(openMenus(of: window).first)
    menu.contentView?.layoutSubtreeIfNeeded()
    return menu
}

/// The centre of a menu's item, counted from its left end.
@MainActor
private func menuPoint(_ index: Int, itemWidth: CGFloat, in view: NSView) -> NSPoint {
    let x = CaptureToolbarMetrics.padding + (CGFloat(index) + 0.5) * itemWidth
        + CGFloat(index) * CaptureToolbarMetrics.controlGap
    return NSPoint(x: x, y: view.bounds.midY)
}

/// A press delivered as the application delivers it, past its event monitors; `press` goes to the window alone.
@MainActor
private func pressThroughApplication(_ window: NSWindow, at point: NSPoint) throws {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        NSApplication.shared.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1
        )))
    }
}

/// Where the annotation group starts: past the operation controls, their gap, the divider and its gap.
@MainActor
private func groupLeft(of window: NSWindow) -> CGFloat {
    let gap = CaptureToolbarMetrics.controlGap
    let size = CaptureToolbarMetrics.controlHeight
    let bounds = window.contentView?.bounds ?? .zero
    // Counted from the right end: padding, Copy, Save and Close with their gaps, the divider, the group.
    return bounds.maxX - CaptureToolbarMetrics.padding - 3 * size - 3 * gap - CaptureToolbarMetrics.separatorWidth - gap
        - CaptureAnnotationToolbarMetrics.width()
}

@MainActor
private func boxRect(of index: Int, in window: NSWindow) -> CGRect {
    let items = CaptureAnnotationToolbarItem.group
    let gap = CaptureToolbarMetrics.controlGap
    let before = items[..<index].map { CaptureAnnotationToolbarMetrics.width(of: $0) + gap }.reduce(0, +)
    let width = CaptureAnnotationToolbarMetrics.width(of: items[index])
    let bounds = window.contentView?.bounds ?? .zero
    return CGRect(
        x: groupLeft(of: window) + before, y: bounds.midY - CaptureToolbarMetrics.controlHeight / 2,
        width: width, height: CaptureToolbarMetrics.controlHeight
    )
}

/// Centre of the toolbar's icon button `fromEnd` places before its last one (0 is Close, 1 Save, 2 Copy).
@MainActor
private func boxCenter(_ window: NSWindow, fromEnd index: Int) -> NSPoint {
    let bounds = window.contentView?.bounds ?? .zero
    let size = CaptureToolbarMetrics.controlHeight
    let last = bounds.maxX - CaptureToolbarMetrics.padding - size / 2
    return NSPoint(x: last - CGFloat(index) * (size + CaptureToolbarMetrics.controlGap), y: bounds.midY)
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
