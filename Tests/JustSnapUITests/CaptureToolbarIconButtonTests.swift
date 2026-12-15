import AppKit
import SwiftUI
import Testing
import JustSnapCore
@testable import JustSnapUI

// The toolbar's icon buttons (v1-core::REQ-008, REQ-009): Copy, Save and Close. Positions come from the
// toolbar's fixed geometry (`CaptureToolbarMetrics`), counted from the right end.
// Not covered here, checked on the installed build: what a control shows under the pointer, with the line between
// the parts of the combined button (v1-core::REQ-013/AC-02), which only a real pointer brings up.
@Suite("Capture toolbar icon buttons", .serialized)
@MainActor
struct CaptureToolbarIconButtonTests {
    @Test("an icon button answers a press anywhere in its box, not only on the icon's strokes")
    func iconButtonsAnswerAnywhereInTheirBox() throws {
        let presses = PressLog()
        let window = try toolbarWindow(presses)
        defer { window.orderOut(nil) }
        for (index, name) in ["close", "save", "copy"].enumerated() {
            let center = boxCenter(window, fromEnd: index)
            // Inside the 28 pt box, clear of the 13 pt icon.
            try press(window, at: NSPoint(x: center.x + 10, y: center.y + 10))
            #expect(presses.names.last == name, "\(name)")
        }
        #expect(presses.names == ["close", "save", "copy"])
    }

    @Test("an operation button that is not selected answers a press in its padding")
    func unselectedOperationButtonAnswersInPadding() throws {
        let presses = PressLog()
        let state = CaptureToolbarState(targetLanguageCode: "en")
        state.currentOperation = .translate
        let window = try toolbarWindow(presses, state: state)
        defer { window.orderOut(nil) }
        // Extract is the first control: 4 pt toolbar padding, then 7 pt of the button's own padding.
        let midY = try #require(window.contentView).bounds.midY
        try press(window, at: NSPoint(x: 6, y: midY))
        #expect(presses.names == ["extract"])
    }

    @Test("the left part of the combined button translates and the right part opens the language list")
    func translateControlHasTwoParts() throws {
        let presses = PressLog()
        let window = try toolbarWindow(presses, state: CaptureToolbarState(targetLanguageCode: "zh-Hans"))
        defer { window.orderOut(nil) }
        let right = translateControlRightEdge(window)
        let midY = try #require(window.contentView).bounds.midY
        let before = popoverCount()

        try press(window, at: NSPoint(x: right - 8, y: midY))
        #expect(presses.names.isEmpty)
        try waitUntil { popoverCount() > before }
        // The list opens and closes without animation (v1-core::REQ-013/AC-04): it goes through the unanimated presenter.
        let presenters = unanimatedPopoverControllers(in: try #require(window.contentView))
        #expect(presenters.count == 1)
        #expect(presenters.allSatisfy { $0.isShown && !$0.popover.animates })
        closePopovers()

        try press(window, at: NSPoint(x: right - 70, y: midY))
        #expect(presses.names == ["translate"])
    }

    @Test("during a request only cancel, the language and the running operation take a press")
    func requestDisablesOtherActions() throws {
        let presses = PressLog()
        let state = CaptureToolbarState(targetLanguageCode: "en")
        state.currentOperation = .translate
        state.isRequestRunning = true
        let window = try toolbarWindow(presses, state: state)
        defer { window.orderOut(nil) }
        let midY = try #require(window.contentView).bounds.midY
        let right = translateControlRightEdge(window)

        try press(window, at: NSPoint(x: 8, y: midY))
        #expect(presses.names.isEmpty)
        for index in [1, 2] {
            let center = boxCenter(window, fromEnd: index)
            try press(window, at: center)
        }
        #expect(presses.names.isEmpty)

        try press(window, at: NSPoint(x: right - 70, y: midY))
        #expect(presses.names == ["translate"], "the running operation takes it; the application then ignores it")

        let before = popoverCount()
        try press(window, at: NSPoint(x: right - 8, y: midY))
        try waitUntil { popoverCount() > before }
        closePopovers()

        let cancel = boxCenter(window, fromEnd: 0)
        try press(window, at: cancel)
        #expect(presses.names == ["translate", "close"])
    }

    @Test("a row of the language list shows its abbreviation and name, and a press sets the language and closes the list")
    func languageRowSetsLanguage() throws {
        let presses = PressLog()
        let state = CaptureToolbarState(targetLanguageCode: "en")
        let window = try toolbarWindow(presses, state: state)
        defer { window.orderOut(nil) }
        defer { closePopovers() }
        let before = popoverCount()
        try press(window, at: NSPoint(x: translateControlRightEdge(window) - 8, y: try #require(window.contentView).bounds.midY))
        try waitUntil { popoverCount() > before }
        let popover = try #require(NSApp.windows.first { $0.className.contains("Popover") && $0.isVisible })
        let rows = try recognizedListText(
            options: [
                TargetLanguageOption(code: "en", name: "English"),
                TargetLanguageOption(code: "zh-Hans", name: "Chinese"),
            ],
            selectedCode: "en"
        )
        #expect(rows.contains("EN"))
        #expect(rows.contains("English"))
        #expect(rows.contains("ZH"))

        try press(popover, at: try languageRowPoint(in: popover, row: 1))

        try waitUntil { state.targetLanguageCode == "zh-Hans" }
        #expect(presses.names == ["language zh-Hans"])
        try waitUntil { popoverCount() == before }
    }

    @Test("the language list has one row for each language and no search box")
    func languageListIsPlainRowsWithoutSearch() throws {
        let languages = TargetLanguageCatalog.standard.codes.map { TargetLanguageOption(code: $0, name: "Language \($0)") }
        let presses = PressLog()
        let state = CaptureToolbarState(targetLanguageCode: "en")
        let window = try toolbarWindow(presses, state: state, languages: languages)
        defer { window.orderOut(nil) }
        defer { closePopovers() }
        let before = popoverCount()
        try press(window, at: NSPoint(x: translateControlRightEdge(window) - 8, y: try #require(window.contentView).bounds.midY))
        try waitUntil { popoverCount() > before }
        let popover = try #require(NSApp.windows.first { $0.className.contains("Popover") && $0.isVisible })
        let list = try languageListView(in: popover)
        list.layoutSubtreeIfNeeded()

        #expect(languages.count == 11)
        let insets = list.safeAreaInsets
        #expect(list.bounds.height == insets.top + insets.bottom + 2 * TargetLanguageListMetrics.padding
            + CGFloat(languages.count) * TargetLanguageListMetrics.rowHeight)
        #expect(!allSubviews(list).contains { ($0 as? NSTextField)?.isEditable == true })
        // The last row sits where the metrics put it: a press there picks the last language.
        try press(popover, at: try languageRowPoint(in: popover, row: languages.count - 1))
        try waitUntil { state.targetLanguageCode == "ar" }
    }

    @Test("a row shows the abbreviation before the name, and only the current language has a check mark")
    func languageRowOrderAndCheckMark() throws {
        let options = [
            TargetLanguageOption(code: "en", name: "English"),
            TargetLanguageOption(code: "zh-Hans", name: "Chinese"),
        ]
        try withRenderedLanguageList(options: options, selectedCode: "en") { view in
            let lines = try recognizedLines(in: view)
            func row(_ name: String) throws -> (text: String, box: CGRect) {
                try #require(lines.first { $0.text.contains(name) }, "\(name) among \(lines.map(\.text))")
            }
            // Text recognition may read a row as one line or as two; either way the abbreviation comes first.
            let nameLine = try row("English")
            if nameLine.text == "English" {
                let abbreviation = try #require(lines.first { $0.text == "EN" }, "among \(lines.map(\.text))").box
                #expect(abbreviation.maxX <= nameLine.box.minX, "EN \(abbreviation) English \(nameLine.box)")
                #expect(abs(abbreviation.midY - nameLine.box.midY) < 4)
            } else {
                #expect(nameLine.text.hasPrefix("EN"), "row read as \(nameLine.text)")
            }

            // The check mark is an image, so it shows as ink at the right end of the row.
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
            func hasInk(rowMidY: CGFloat) -> Bool {
                let right = view.bounds.maxX - TargetLanguageListMetrics.padding
                for x in stride(from: right - 24, to: right - 2, by: 1) {
                    for y in stride(from: rowMidY - 5, to: rowMidY + 5, by: 1) {
                        guard let color = bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB) else { continue }
                        if color.redComponent + color.greenComponent + color.blueComponent < 2.7 { return true }
                    }
                }
                return false
            }
            #expect(hasInk(rowMidY: nameLine.box.midY), "the current language has a check mark")
            #expect(!hasInk(rowMidY: try row("Chinese").box.midY), "another language has none")
        }
    }

    @Test("the language list is narrow, and every language's name shows in full beside the check mark")
    func languageListIsNarrowAndNamesAreNotTruncated() throws {
        #expect(TargetLanguageListMetrics.width <= 200)
        for language in [EffectiveApplicationLanguage.english, .simplifiedChinese] {
            try LocalizationTestCoordinator.withExclusiveAccess {
                JustSnapLocalization.configure(effectiveLanguage: language)
                let options = TargetLanguageCatalog.standard.codes.map {
                    TargetLanguageOption(code: $0, name: JustSnapLocalization.localizedLanguageName(for: $0))
                }
                // The longest name carries the check mark, the row that has the least room.
                let longest = try #require(options.max { $0.name.count < $1.name.count })
                try withRenderedLanguageList(options: options, selectedCode: longest.code) { view in
                    #expect(view.bounds.width == TargetLanguageListMetrics.width)
                    // The recognizer reads Chinese only when it is listed first.
                    let languages = language == .english ? ["en-US", "zh-Hans"] : ["zh-Hans", "en-US"]
                    let lines = try recognizedLines(in: view, languages: languages).map(\.text)
                    for option in options {
                        #expect(lines.contains { $0.contains(option.name) }, "\(option.name) among \(lines) (\(language))")
                    }
                }
            }
        }
    }

    // Gap: SwiftUI's hover cannot be driven from a test (a mouse-moved or mouse-entered event sent to the list's
    // hosting view never reaches `onHover`), so the rule is tested as a function and that a row takes it from
    // the pointer is checked on the installed build.
    @Test("a row under the pointer is highlighted, and a row that cannot be chosen never is")
    func rowUnderThePointerIsHighlighted() {
        let resting = TargetLanguageListRowAppearance.background(isHovered: false, isEnabled: true)
        let hovered = TargetLanguageListRowAppearance.background(isHovered: true, isEnabled: true)
        #expect(resting == Color.clear)
        #expect(hovered != resting)
        #expect(TargetLanguageListRowAppearance.background(isHovered: true, isEnabled: false) == resting)
    }

    // The hint itself appears only under a real pointer: that is checked on the installed build.
    @Test("the language part's hint names the target language in full")
    func languageHintNamesLanguage() {
        LocalizationTestCoordinator.withExclusiveAccess {
            JustSnapLocalization.configure(effectiveLanguage: .simplifiedChinese)
            #expect(JustSnapStrings.targetLanguageHint("简体中文") == "目标语言：简体中文")
        }
    }

    @Test("an operation that cannot start takes no press, whether a result is unsaved or no Provider is usable", arguments: ToolbarBlock.allCases)
    func unavailableOperationTakesNoPress(block: ToolbarBlock) throws {
        let presses = PressLog()
        let state = CaptureToolbarState(targetLanguageCode: "en")
        state.currentOperation = .translate
        block.apply(to: state)
        let window = try toolbarWindow(presses, state: state)
        defer { window.orderOut(nil) }
        let midY = try #require(window.contentView).bounds.midY

        try press(window, at: NSPoint(x: 8, y: midY))
        #expect(presses.names.isEmpty)
        try press(window, at: boxCenter(window, fromEnd: 2))
        #expect(presses.names == ["copy"])
    }

    @Test("a Translate that would have to wait, or that no Provider could run, takes no press, though its language part still does")
    func blockedTranslateTakesNoPress() throws {
        let unsaved = CaptureToolbarState(targetLanguageCode: "en")
        unsaved.currentOperation = .extract
        unsaved.unavailableOperations = [.translate]
        let running = CaptureToolbarState(targetLanguageCode: "en")
        running.currentOperation = .extract
        running.isRequestRunning = true
        let noProvider = CaptureToolbarState(targetLanguageCode: "en")
        ToolbarBlock.noProvider.apply(to: noProvider)
        for state in [unsaved, running, noProvider] {
            let presses = PressLog()
            let window = try toolbarWindow(presses, state: state)
            defer { window.orderOut(nil) }
            let right = translateControlRightEdge(window)
            let midY = try #require(window.contentView).bounds.midY

            try press(window, at: NSPoint(x: right - 70, y: midY))
            #expect(presses.names.isEmpty)

            let before = popoverCount()
            try press(window, at: NSPoint(x: right - 8, y: midY))
            try waitUntil { popoverCount() > before }
            closePopovers()
        }
    }

    @Test("Extract, Copy and Save look unavailable during another operation's request, and Extract while it would have to wait or no Provider could run it")
    func blockedControlsLookUnavailable() throws {
        func strengths(_ state: CaptureToolbarState) throws -> (extract: CGFloat, copy: CGFloat, save: CGFloat) {
            let window = try toolbarWindow(PressLog(), state: state)
            defer { window.orderOut(nil) }
            let view = try #require(window.contentView)
            // Extract's icon and the start of its label.
            let extract = CGRect(x: 14, y: view.bounds.midY - 6, width: 26, height: 12)
            return (
                try inkContrast(in: view, box: extract),
                try inkContrast(in: view, box: boxRect(window, fromEnd: 2).insetBy(dx: 4, dy: 4)),
                try inkContrast(in: view, box: boxRect(window, fromEnd: 1).insetBy(dx: 4, dy: 4))
            )
        }
        let available = try strengths(CaptureToolbarState(targetLanguageCode: "en"))
        let running = CaptureToolbarState(targetLanguageCode: "en")
        running.currentOperation = .translate
        running.isRequestRunning = true
        let duringRequest = try strengths(running)
        let unsaved = CaptureToolbarState(targetLanguageCode: "en")
        unsaved.unavailableOperations = [.extract]
        let whileUnsaved = try strengths(unsaved)
        let noProvider = CaptureToolbarState(targetLanguageCode: "en")
        ToolbarBlock.noProvider.apply(to: noProvider)
        let withoutProvider = try strengths(noProvider)

        #expect(available.extract - duringRequest.extract > 0.2, "\(available.extract), \(duringRequest.extract)")
        #expect(available.copy - duringRequest.copy > 0.2, "\(available.copy), \(duringRequest.copy)")
        #expect(available.save - duringRequest.save > 0.2, "\(available.save), \(duringRequest.save)")
        #expect(available.extract - whileUnsaved.extract > 0.2, "\(available.extract), \(whileUnsaved.extract)")
        #expect(abs(available.copy - whileUnsaved.copy) < 0.05, "Copy stays available while a result is unsaved")
        #expect(available.extract - withoutProvider.extract > 0.2, "\(available.extract), \(withoutProvider.extract)")
        #expect(abs(available.copy - withoutProvider.copy) < 0.05, "Copy stays available without a Provider")
        #expect(abs(available.save - withoutProvider.save) < 0.05, "Save stays available without a Provider")
    }

    // The hint is carried by an AppKit view behind each blocked control, which shows it in its own panel when the
    // pointer rests there (the tests below). That the accessibility description reads the same is checked on the
    // installed build, since no test can read it without an accessibility client.
    @Test("without a usable Provider, Extract and the Translate part carry the hint over exactly their own boxes, in both languages", arguments: [
        (EffectiveApplicationLanguage.english, "Available after you configure a Provider and select a model"),
        (.simplifiedChinese, "配置模型服务商并选择模型后可用"),
    ])
    func blockedOperationsCarryTheProviderHint(language: EffectiveApplicationLanguage, hint: String) throws {
        try LocalizationTestCoordinator.withExclusiveAccess {
            JustSnapLocalization.configure(effectiveLanguage: language)
            let state = CaptureToolbarState(targetLanguageCode: "en")
            ToolbarBlock.noProvider.apply(to: state)
            let window = try toolbarWindow(PressLog(), state: state)
            defer { window.orderOut(nil) }
            let view = try #require(window.contentView)
            let midY = view.bounds.midY
            let right = translateControlRightEdge(window)

            let carriers = allSubviews(view).compactMap { $0 as? ToolTipCarrierView }
            #expect(carriers.map(\.text) == [hint, hint])
            // No AppKit tooltip as well: during a capture it would open under the toolbar, and elsewhere twice.
            #expect(carriers.allSatisfy { $0.toolTip == nil })
            let boxes = carriers.map { $0.convert($0.bounds, to: nil) }
            // Extract's padding, the Translate part's label; not the language part, Copy or Save.
            #expect(boxes.filter { $0.contains(NSPoint(x: 8, y: midY)) }.count == 1)
            #expect(boxes.filter { $0.contains(NSPoint(x: right - 70, y: midY)) }.count == 1)
            for point in [NSPoint(x: right - 8, y: midY), boxCenter(window, fromEnd: 2), boxCenter(window, fromEnd: 1)] {
                #expect(!boxes.contains { $0.contains(point) }, "\(point)")
            }
        }
    }

    @Test("an operation that only has to wait carries no Provider hint")
    func waitingOperationCarriesNoProviderHint() throws {
        let state = CaptureToolbarState(targetLanguageCode: "en")
        state.currentOperation = .translate
        state.unavailableOperations = [.extract]
        let window = try toolbarWindow(PressLog(), state: state)
        defer { window.orderOut(nil) }
        let view = try #require(window.contentView)

        #expect(allSubviews(view).compactMap { $0 as? ToolTipCarrierView }.isEmpty)
    }

    @Test("Extract and Translate take presses and lose the hint as soon as the Provider becomes usable")
    func operationsFollowTheProvider() throws {
        let presses = PressLog()
        let state = CaptureToolbarState(targetLanguageCode: "en")
        ToolbarBlock.noProvider.apply(to: state)
        let window = try toolbarWindow(presses, state: state)
        defer { window.orderOut(nil) }
        let view = try #require(window.contentView)
        let midY = view.bounds.midY
        let right = translateControlRightEdge(window)

        try press(window, at: NSPoint(x: 8, y: midY))
        try press(window, at: NSPoint(x: right - 70, y: midY))
        #expect(presses.names.isEmpty)
        #expect(allSubviews(view).compactMap { $0 as? ToolTipCarrierView }.count == 2)

        state.providerRequiredOperations = []
        try waitUntil { allSubviews(view).compactMap { $0 as? ToolTipCarrierView }.isEmpty }
        try press(window, at: NSPoint(x: 8, y: midY))
        try press(window, at: NSPoint(x: right - 70, y: midY))
        #expect(presses.names == ["extract", "translate"])
    }

    // The toolbar floats above the frozen capture at the screen saver level, over every AppKit tooltip window, so
    // the hint opens in a panel of its own above the toolbar (v1-core::REQ-013/AC-07).
    @Test("a pointer resting on blocked Extract shows the hint above the toolbar, beside the button", arguments: [
        HintPlacement.below, .above,
    ])
    func restingPointerShowsTheHint(placement: HintPlacement) throws {
        try LocalizationTestCoordinator.withExclusiveAccess {
            JustSnapLocalization.configure(effectiveLanguage: .english)
            let state = CaptureToolbarState(targetLanguageCode: "en")
            ToolbarBlock.noProvider.apply(to: state)
            let window = try captureLevelToolbarWindow(state: state, placement: placement)
            defer { window.orderOut(nil) }
            let extract = try extractCarrier(window)

            hover(extract, entering: true)
            try waitUntil { visibleHintPanels().count == 1 }
            let panel = try #require(visibleHintPanels().first)
            #expect(panel.text == "Available after you configure a Provider and select a model")
            #expect(panel.level.rawValue > window.level.rawValue)
            let button = window.convertToScreen(extract.convert(extract.bounds, to: nil))
            let screen = try #require(window.screen).frame
            switch placement {
            case .below:
                #expect(panel.frame.maxY <= button.minY && panel.frame.maxY >= button.minY - 8, "\(panel.frame) \(button)")
            case .above:
                #expect(panel.frame.minY >= button.maxY && panel.frame.minY <= button.maxY + 8, "\(panel.frame) \(button)")
            }
            #expect(screen.contains(panel.frame), "\(panel.frame) \(screen)")
        }
    }

    // The toolbar hides while a new capture starts and comes back if that capture fails (suspend and resume); the
    // pointer is not on Extract then, since a test does not move the real pointer there.
    @Test("the hint closes when the pointer leaves, when the Provider becomes usable, and when the toolbar hides and comes back", arguments: [
        HintDismissal.pointerLeaves, .providerBecomesUsable, .toolbarHidesAndComesBack,
    ])
    func hintCloses(dismissal: HintDismissal) throws {
        let state = CaptureToolbarState(targetLanguageCode: "en")
        ToolbarBlock.noProvider.apply(to: state)
        let window = try captureLevelToolbarWindow(state: state, placement: .below)
        defer { window.orderOut(nil) }
        let extract = try extractCarrier(window)

        hover(extract, entering: true)
        try waitUntil { visibleHintPanels().count == 1 }
        switch dismissal {
        case .pointerLeaves: hover(extract, entering: false)
        case .providerBecomesUsable: state.providerRequiredOperations = []
        case .toolbarHidesAndComesBack:
            window.orderOut(nil)
            // One run of the run loop returns after the first source it handles, so it is run until the time is up.
            let hiddenUntil = Date().addingTimeInterval(0.5)
            while Date() < hiddenUntil { _ = RunLoop.current.run(mode: .default, before: hiddenUntil) }
            window.orderFrontRegardless()
        }
        try waitUntil { visibleHintPanels().isEmpty }
    }

    @Test("the operation whose result box is showing looks selected, and only then")
    func currentOperationLooksSelected() throws {
        let state = CaptureToolbarState(targetLanguageCode: "en")
        let window = try toolbarWindow(PressLog(), state: state)
        defer { window.orderOut(nil) }
        let view = try #require(window.contentView)
        let point = NSPoint(x: 5, y: view.bounds.midY)
        let plain = try renderedColor(view, at: point)
        state.currentOperation = .extract
        try waitUntil { (try? renderedColor(view, at: point)) != plain }
        state.currentOperation = nil
        try waitUntil { (try? renderedColor(view, at: point)) == plain }

        // Above the labels, in both parts of the combined button.
        let right = translateControlRightEdge(window)
        let translatePart = NSPoint(x: right - 70, y: view.bounds.midY + 10)
        let languagePart = NSPoint(x: right - 4, y: view.bounds.midY + 10)
        let plainTranslate = try renderedColor(view, at: translatePart)
        let plainLanguage = try renderedColor(view, at: languagePart)
        state.currentOperation = .translate
        try waitUntil { (try? renderedColor(view, at: translatePart)) != plainTranslate }
        try waitUntil { (try? renderedColor(view, at: languagePart)) != plainLanguage }
        #expect(try renderedColor(view, at: point) == plain, "Extract does not look selected with it")
        state.currentOperation = .extract
        try waitUntil { (try? renderedColor(view, at: translatePart)) == plainTranslate }
        try waitUntil { (try? renderedColor(view, at: languagePart)) == plainLanguage }
    }

    // v1-core::REQ-013/AC-08: the captured screen under the toolbar does not change how bright it is.
    @Test("the toolbar's surface is its own colour over black and over white, in both appearances", arguments: [
        (appearance: NSAppearance.Name.aqua, red: 0xFC, green: 0xFC, blue: 0xFD),
        (appearance: .darkAqua, red: 0x41, green: 0x45, blue: 0x4D),
    ])
    func surfaceIsOpaque(appearance: NSAppearance.Name, red: Int, green: Int, blue: Int) throws {
        func rendered(_ root: some View) throws -> [CGFloat] {
            let hosting = NSHostingView(rootView: root)
            hosting.appearance = NSAppearance(named: appearance)
            hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
            // Between the toolbar's edge and its controls.
            return try renderedColor(hosting, at: NSPoint(x: hosting.bounds.midX, y: 2.5))
        }
        // Rendering converts colours to the display's profile, so the surface is compared with a plain block of the
        // sRGB colour rendered the same way.
        let plain = try rendered(
            Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: 1)
                .frame(width: 20, height: 20)
        )
        for backdrop in [Color.black, .white] {
            let surface = try rendered(
                toolbar(state: CaptureToolbarState(targetLanguageCode: "en"), presses: PressLog()).background(backdrop)
            )
            #expect(zip(surface, plain).allSatisfy { abs($0 - $1) < 0.005 }, "\(surface) vs \(plain)")
        }
    }

    // v1-core::REQ-013/AC-09. The accents are the ones System Settings offers, as macOS renders them. 4.5 and 3 are
    // WCAG's minimums for text and for icons and bold labels.
    @Test("with any system accent colour the operations' labels, the content of a selected control and the chosen colour's ring stay readable", arguments: [
        0x007AFF, 0xFFCC00, 0xFF8D28, 0x34C759, 0x8E8E93, 0xCB30E0, 0xFF2D55, 0xFF383C,
    ] as [UInt32])
    func accentedControlsStayReadable(hex: UInt32) {
        let accent = ToolbarRGB(hex: hex)
        #expect(CaptureToolbarAccent.content(on: accent).contrast(with: accent) >= 3)
        for (isDark, surface) in [(false, ToolbarRGB(hex: 0xFCFCFD)), (true, ToolbarRGB(hex: 0x41454D))] {
            let background = surface.mixed(with: accent, CaptureToolbarAccent.operationSurfaceAlpha(isDark: isDark))
            let ink = CaptureToolbarAccent.operationInk(accent, isDark: isDark)
            #expect(ink.contrast(with: background) >= 4.5, "\(isDark ? "dark" : "light")")
            #expect(CaptureToolbarAccent.ring(accent, isDark: isDark).contrast(with: surface) >= 3, "\(isDark ? "dark" : "light")")
        }
    }

    @Test("the toolbar shows no Provider or model")
    func toolbarShowsNoProviderOrModel() throws {
        let hosting = NSHostingView(rootView: toolbar(state: CaptureToolbarState(targetLanguageCode: "zh-Hans"), presses: PressLog()))
        // Extract, Translate and the abbreviation with its chevron, then Copy, Save and Close, without a model label:
        // the annotation group and its divider and gap are not part of that.
        let annotationGroup = CaptureAnnotationToolbarMetrics.width() + CaptureToolbarMetrics.separatorWidth
            + 2 * CaptureToolbarMetrics.controlGap
        #expect(hosting.fittingSize.width - annotationGroup < 300, "width \(hosting.fittingSize.width)")
    }

    // The Copy symbol is 13 pt wide and 16 pt tall at the toolbar's 13 pt symbol size; a square is
    // 11.5 pt (measured 2026-10-29). The floppy disk matches Copy's width so the two read as one size.
    // Rendered at a fixed 2 px per point, and the outline's anti-aliased edge counts as ink, so the result
    // does not depend on the machine's display scale or how its renderer shades a thin stroke's edge
    // (CI measured the 1.2 pt outline 2 pt narrower than this Mac when only dark pixels counted).
    @Test("the save icon is a square as wide as the copy icon next to it")
    func saveIconMatchesCopyIconWidth() throws {
        let window = try toolbarWindow(PressLog())
        defer { window.orderOut(nil) }
        let view = try #require(window.contentView)
        let scale: CGFloat = 2
        let representation = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(view.bounds.width * scale), pixelsHigh: Int(view.bounds.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        representation.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: representation)
        let copy = try inkBounds(representation, view: view, box: boxRect(window, fromEnd: 2))
        let save = try inkBounds(representation, view: view, box: boxRect(window, fromEnd: 1))
        #expect(abs(save.width - copy.width) <= 1, "save \(save) copy \(copy)")
        #expect(abs(save.height - save.width) <= 1, "save \(save)")
    }
}

@MainActor
private final class PressLog {
    var names: [String] = []
}

@MainActor
private func toolbar(
    state: CaptureToolbarState,
    annotation: CaptureAnnotationToolbarState = CaptureAnnotationToolbarState(),
    presses: PressLog,
    languages: [TargetLanguageOption] = [
        TargetLanguageOption(code: "en", name: "English"),
        TargetLanguageOption(code: "zh-Hans", name: "简体中文"),
    ]
) -> CaptureOperationToolbar {
    CaptureOperationToolbar(
        state: state,
        annotation: annotation,
        targetLanguages: languages,
        onStart: { presses.names.append($0 == .extract ? "extract" : "translate") },
        onTargetLanguageChange: { presses.names.append("language \($0)") },
        onCopy: { presses.names.append("copy") },
        onSave: { presses.names.append("save") },
        onCancel: { presses.names.append("close") }
    )
}

/// The combined button's right edge: padding, three icon boxes, their gaps, the separator and its gaps,
/// and before them the annotation group with its own separator.
@MainActor
private func translateControlRightEdge(_ window: NSWindow) -> CGFloat {
    let bounds = window.contentView?.bounds ?? .zero
    let size = CaptureToolbarMetrics.controlHeight
    let gap = CaptureToolbarMetrics.controlGap
    let separator = gap + CaptureToolbarMetrics.separatorWidth + gap
    return bounds.maxX - CaptureToolbarMetrics.padding - 3 * size - 2 * gap - separator
        - CaptureAnnotationToolbarMetrics.width() - separator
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

@MainActor
private func toolbarWindow(
    _ presses: PressLog,
    state: CaptureToolbarState = CaptureToolbarState(targetLanguageCode: "en"),
    languages: [TargetLanguageOption]? = nil
) throws -> NSWindow {
    let root = languages.map { toolbar(state: state, presses: presses, languages: $0) }
        ?? toolbar(state: state, presses: presses)
    let hosting = NSHostingView(rootView: root)
    hosting.frame = CGRect(origin: .zero, size: hosting.fittingSize)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.appearance = NSAppearance(named: .aqua)
    window.orderFrontRegardless()
    // Measured again in the window, where text rounds to the display's pixels.
    window.setContentSize(hosting.fittingSize)
    hosting.layoutSubtreeIfNeeded()
    return window
}

@MainActor
private func boxRect(_ window: NSWindow, fromEnd index: Int) -> CGRect {
    let bounds = window.contentView?.bounds ?? .zero
    let size = CaptureToolbarMetrics.controlHeight
    let maxX = bounds.maxX - CaptureToolbarMetrics.padding
        - CGFloat(index) * (size + CaptureToolbarMetrics.controlGap)
    return CGRect(x: maxX - size, y: bounds.midY - size / 2, width: size, height: size)
}

@MainActor
private func boxCenter(_ window: NSWindow, fromEnd index: Int) -> NSPoint {
    let box = boxRect(window, fromEnd: index)
    return NSPoint(x: box.midX, y: box.midY)
}

/// Bounds, in points, of the icon pixels inside a box of the rendered toolbar (light appearance): any pixel
/// clearly darker than the light background, so an outline's anti-aliased edge counts.
@MainActor
private func inkBounds(_ representation: NSBitmapImageRep, view: NSView, box: CGRect) throws -> CGRect {
    let scale = CGFloat(representation.pixelsWide) / view.bounds.width
    var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
    // Bitmap rows count from the top.
    let rows = Int((view.bounds.height - box.maxY) * scale)..<Int((view.bounds.height - box.minY) * scale)
    let columns = Int(box.minX * scale)..<Int(box.maxX * scale)
    for y in rows {
        for x in columns {
            guard let color = representation.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                  color.alphaComponent > 0.5,
                  (color.redComponent + color.greenComponent + color.blueComponent) / 3 < 0.8 else { continue }
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    try #require(minX <= maxX, "no icon pixels in \(box)")
    return CGRect(x: CGFloat(minX) / scale, y: CGFloat(minY) / scale,
                  width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)
}

enum HintPlacement { case below, above }
enum HintDismissal { case pointerLeaves, providerBecomesUsable, toolbarHidesAndComesBack }

/// The toolbar in a window at the capture toolbar's level, near the top of the screen (room below) or at its bottom.
@MainActor
private func captureLevelToolbarWindow(state: CaptureToolbarState, placement: HintPlacement) throws -> NSWindow {
    let window = try toolbarWindow(PressLog(), state: state)
    window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
    let screen = try #require(NSScreen.main).frame
    let y = placement == .below ? screen.maxY - 200 : screen.minY
    window.setFrameOrigin(NSPoint(x: screen.minX + 100, y: y))
    return window
}

/// The hint view over Extract, the toolbar's first control.
@MainActor
private func extractCarrier(_ window: NSWindow) throws -> ToolTipCarrierView {
    let view = try #require(window.contentView)
    let carriers = allSubviews(view).compactMap { $0 as? ToolTipCarrierView }
    return try #require(carriers.min { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX })
}

/// Delivers the pointer's entering or leaving as AppKit does, through the view's tracking area.
@MainActor
private func hover(_ view: NSView, entering: Bool) {
    let window = view.window!
    let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    let event = NSEvent.enterExitEvent(
        with: entering ? .mouseEntered : .mouseExited, location: point, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
        eventNumber: 0, trackingNumber: 0, userData: nil
    )!
    if entering { view.mouseEntered(with: event) } else { view.mouseExited(with: event) }
}

@MainActor
private func visibleHintPanels() -> [PointerHintPanel] {
    NSApp.windows.compactMap { $0 as? PointerHintPanel }.filter(\.isVisible)
}
