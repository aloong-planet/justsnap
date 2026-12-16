import AppKit
import QuartzCore
import JustSnapCapture

/// Selection overlays shown in two phases: a pending overlay covers every
/// display as soon as a capture starts, and `commit` shows each display's frozen
/// frame in that same panel once the freeze finishes. The freeze filter excludes
/// JustSnap's own windows, which keeps the pending overlay out of the frame.
///
/// The pending overlay takes the keyboard but lets the mouse through, so the app
/// under the pointer keeps its hover content until the frame is taken; its snap
/// region follows pointer moves observed outside it, and it takes the keyboard back
/// after a press passed through. `commit` takes the mouse
/// (v1-core::REQ-005/AC-03, ADR-0013).
@MainActor
public final class FrozenCaptureOverlayController {
    /// A pointer event a pending overlay lets through to the window under it.
    public enum PassedPointerEvent: Sendable {
        case moved
        /// A button pressed or released.
        case pressed
    }

    /// Starts observing pointer events that the overlay itself does not receive and returns the call
    /// that stops observing them.
    public typealias PointerEventObservation = @MainActor (
        _ onEvent: @escaping @MainActor (PassedPointerEvent) -> Void
    ) -> @MainActor () -> Void

    public struct Selection {
        public let displayID: UInt32
        public let start: CapturePoint
        public let end: CapturePoint
        public let screenFrame: CGRect
        public let screen: NSScreen
    }

    private var panels: [CaptureOverlayPanel] = []

    private weak var keyPanelBeforePause: CaptureOverlayPanel?
    private var pendingPanels: [CaptureOverlayPanel] = []
    private let pointerLocation: @MainActor () -> CGPoint
    private let observePointerEvents: PointerEventObservation
    private var stopObservingPointerEvents: (@MainActor () -> Void)?
    /// The annotations of the capture on screen, and of the pending one until it replaces it (a rollback
    /// keeps the first), so a capture draws on its own annotations and settings.
    private var annotations = CaptureAnnotationSession()
    private var pendingAnnotations: CaptureAnnotationSession?

    /// Displays covered by the current frozen overlay; a pending overlay does
    /// not change this until it is committed.
    public var presentedDisplayIDs: Set<UInt32> {
        Set(panels.map(\.displayID))
    }

    /// `pointerLocation` reads the pointer in global AppKit coordinates; the overlay opens with
    /// the snap region under it before the pointer moves. `observePointerEvents` reports the pointer
    /// events a pending overlay lets through.
    public init(
        pointerLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
        observePointerEvents: @escaping PointerEventObservation = FrozenCaptureOverlayController.observeMonitoredPointerEvents
    ) {
        self.pointerLocation = pointerLocation
        self.observePointerEvents = observePointerEvents
    }

    /// Pointer events seen through event monitors: a global one for events that reach other apps, which
    /// needs no Accessibility access for mouse events, and a local one for JustSnap's own windows under
    /// the overlay. Both only observe; the events still reach their windows.
    public static func observeMonitoredPointerEvents(
        _ onEvent: @escaping @MainActor (PassedPointerEvent) -> Void
    ) -> @MainActor () -> Void {
        let presses: NSEvent.EventTypeMask = [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
        ]
        let kind = { (event: NSEvent) -> PassedPointerEvent in event.type == .mouseMoved ? .moved : .pressed }
        let global = NSEvent.addGlobalMonitorForEvents(matching: presses.union(.mouseMoved)) { event in
            let passed = kind(event)
            Task { @MainActor in onEvent(passed) }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: presses.union(.mouseMoved)) { event in
            let passed = kind(event)
            Task { @MainActor in onEvent(passed) }
            return event
        }
        return {
            if let global { NSEvent.removeMonitor(global) }
            if let local { NSEvent.removeMonitor(local) }
        }
    }

    /// Covers every connected display before frozen frames exist. The current
    /// overlay is hidden but kept until `commit` retires it or `rollback`
    /// shows it again.
    @discardableResult
    public func presentPending(
        onSelection: @escaping @MainActor (Selection) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onSelectionChanging: @escaping @MainActor (CGRect?, NSScreen) -> Void = { _, _ in },
        onAnnotationHistoryChange: @escaping @MainActor (CaptureAnnotationHistory) -> Void = { _ in },
        acceptsDoubleClick: @escaping @MainActor () -> Bool = { false },
        onDoubleClick: @escaping @MainActor () -> Void = {}
    ) -> Bool {
        stopPointerEvents()
        retire(pendingPanels)
        let session = CaptureAnnotationSession(onHistoryChange: onAnnotationHistoryChange)
        session.onChange = { [weak self, weak session] in
            guard let self, let session else { return }
            refreshAnnotations(of: session)
        }
        pendingAnnotations = session
        pendingPanels = NSScreen.screens.compactMap { screen in
            guard let displayID = screen.displayID else { return nil }
            let panel = CaptureOverlayPanel(displayID: displayID, screen: screen)
            panel.contentView = CaptureOverlayView(
                annotations: session,
                onSelection: { [weak panel] start, end, localFrame in
                    guard let panel else { return }
                    let globalFrame = CGRect(
                        x: panel.frame.minX + localFrame.minX,
                        y: panel.frame.minY + localFrame.minY,
                        width: localFrame.width,
                        height: localFrame.height
                    )
                    onSelection(
                        Selection(
                            displayID: panel.displayID,
                            start: start,
                            end: end,
                            screenFrame: globalFrame,
                            screen: panel.overlayScreen
                        )
                    )
                },
                onCancel: onCancel,
                onSelectionChanging: { [weak panel] localFrame in
                    guard let panel else { return }
                    onSelectionChanging(
                        localFrame.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY),
                        panel.overlayScreen
                    )
                },
                onSelectionStarting: { [weak self, weak panel] in
                    // A new selection on any display withdraws the settled one and its toolbar
                    // (v1-core::REQ-007/AC-04). Only a press on a current panel counts: while a
                    // replacement is pending, the current panels belong to the previous capture,
                    // which a rollback shows again.
                    guard let self, let panel, panels.contains(where: { $0 === panel }) else { return }
                    // A new selection starts the annotations over (capture-annotation::REQ-003/AC-02).
                    annotations.discardAnnotations()
                    let discarded = panels.filter { $0.overlayView?.discardSettledSelection() == true }
                    if let screen = discarded.first?.overlayScreen {
                        onSelectionChanging(nil, screen)
                    }
                },
                acceptsDoubleClick: acceptsDoubleClick,
                onDoubleClick: onDoubleClick
            )
            return panel
        }.sorted { $0.displayID < $1.displayID }
        guard !pendingPanels.isEmpty else {
            pendingAnnotations = nil
            return false
        }
        // Order the new panels in before hiding the old ones so the desktop never flashes.
        for panel in pendingPanels {
            panel.orderFrontRegardless()
        }
        pendingPanels.last?.makeKey()
        for panel in panels {
            panel.orderOut(nil)
        }
        stopObservingPointerEvents = observePointerEvents { [weak self] event in self?.pointerPassed(event) }
        return true
    }

    /// Shows each frozen frame in its pending panel and retires the previous
    /// overlay. Pending panels without a frame are withdrawn. Returns `false`
    /// and changes nothing when no frame matches a pending panel.
    @discardableResult
    public func commit(displays: [FrozenCaptureDisplay]) -> Bool {
        let screens = Dictionary(
            NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen) } },
            uniquingKeysWith: { first, _ in first }
        )
        let framesByDisplayID = Dictionary(
            displays.map { ($0.geometry.displayID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let framed = pendingPanels.filter {
            framesByDisplayID[$0.displayID] != nil && screens[$0.displayID] != nil
        }
        guard !framed.isEmpty else { return false }
        let framedIDs = Set(framed.map(ObjectIdentifier.init))
        let withdrawn = pendingPanels.filter { !framedIDs.contains(ObjectIdentifier($0)) }
        let retired = panels
        pendingPanels.removeAll()
        panels = framed
        if let pendingAnnotations { annotations = pendingAnnotations }
        pendingAnnotations = nil
        retire(withdrawn + retired)
        for panel in framed {
            guard let display = framesByDisplayID[panel.displayID],
                  let screen = screens[panel.displayID] else { continue }
            panel.place(on: screen)
            panel.overlayView?.attach(display)
            // The frame is taken, so hover content under the pointer no longer matters.
            panel.ignoresMouseEvents = false
        }
        stopPointerEvents()
        // The pointer may have moved since the last move observed.
        hover(framed)
        if !framed.contains(where: \.isKeyWindow) {
            framed.last?.makeKey()
        }
        return true
    }

    /// Gives the newest overlay its snap regions: the pending one while frames are freezing,
    /// otherwise the current one. An overlay a rollback may restore keeps the list taken with its
    /// own frozen frame. `nil` means the window list could not be read, so a click selects nothing
    /// while dragging still works.
    public func attachSnapRegions(_ resolver: CaptureSnapRegionResolver?) {
        let pointer = pointerLocation()
        for panel in pendingPanels.isEmpty ? panels : pendingPanels {
            guard let resolver else {
                panel.overlayView?.attachSnapRegions(nil, pointer: nil)
                continue
            }
            panel.overlayView?.attachSnapRegions(
                { [weak panel] point in panel?.snapRegion(at: point, resolver: resolver) ?? .zero },
                pointer: panel.localPoint(fromGlobal: pointer)
            )
        }
    }

    /// Withdraws the pending overlay and shows the previous overlay again.
    public func rollback() {
        guard !pendingPanels.isEmpty else { return }
        let withdrawn = pendingPanels
        pendingPanels.removeAll()
        pendingAnnotations = nil
        stopPointerEvents()
        for panel in panels {
            panel.orderFrontRegardless()
        }
        panels.last?.makeKey()
        retire(withdrawn)
    }

    public func invalidateDisplays(_ invalidated: [UInt32]) {
        let invalidatedIDs = Set(invalidated)
        let retired = panels.filter { invalidatedIDs.contains($0.displayID) }
        panels.removeAll { invalidatedIDs.contains($0.displayID) }
        let lostKeyWindow = retired.contains { $0.isKeyWindow }
        retire(retired)
        if lostKeyWindow { panels.last?.makeKey() }
    }

    /// Withdraws every overlay, pending or frozen.
    public func close() {
        let retired = pendingPanels + panels
        pendingPanels.removeAll()
        panels.removeAll()
        // Annotations end with the capture and are not kept (capture-annotation::REQ-003/AC-03).
        annotations = CaptureAnnotationSession()
        pendingAnnotations = nil
        stopPointerEvents()
        retire(retired)
    }

    /// Shows an alert over the overlay as a sheet of its key panel. A modal session would put the
    /// alert at the modal-panel level, under the overlay at the screen saver level (measured
    /// 2026-10-29 in a sandboxed app: layer 8 under 1000). No overlay takes a selection while the
    /// alert is shown. Without an overlay the alert runs modally.
    public func presentAlert(_ alert: NSAlert, onDisplay displayID: UInt32? = nil) async -> NSApplication.ModalResponse {
        // Keep the overlay that has the keyboard; the sheet goes on it. When a result box has the
        // keyboard, the sheet goes on the overlay of the box's display.
        guard let window = panels.first(where: \.isKeyWindow)
            ?? panels.first(where: { $0.displayID == displayID })
            ?? panels.last else {
            return alert.runModal()
        }
        setSelectionEnabled(false)
        defer { setSelectionEnabled(true) }
        return await alert.beginSheetModal(for: window)
    }

    /// While `false`, presses on the overlays start no selection or adjustment: the save panel or an
    /// alert is shown above them (v1-core::REQ-009/AC-04). Turning it back on returns the keyboard to
    /// the overlay that had it, which the panel or alert took, so Esc and the next press reach it again.
    public func setSelectionEnabled(_ enabled: Bool) {
        if !enabled {
            keyPanelBeforePause = panels.first(where: \.isKeyWindow) ?? panels.last
        }
        for panel in pendingPanels + panels {
            panel.overlayView?.selectionEnabled = enabled
        }
        if enabled, let panel = keyPanelBeforePause, panels.contains(where: { $0 === panel }) {
            panel.makeKey()
        }
        if enabled { keyPanelBeforePause = nil }
    }

    /// Fixes the selection once an operation has started: from here presses, hovering and handles do
    /// nothing, on every display (v1-core::REQ-012/AC-01). A later capture has its own overlay.
    public func lockSelection() {
        for panel in panels {
            panel.overlayView?.lockSelection()
        }
    }

    /// The tool, colour and width of the capture on screen. A capture starts with the defaults; the host
    /// sets them as the user chooses (capture-annotation::REQ-001/AC-05).
    public var annotationSettings: CaptureAnnotationSettings {
        get { annotations.settings }
        set { annotations.settings = newValue }
    }

    /// Whether Undo and Redo have anything to do for the capture on screen.
    public var annotationHistory: CaptureAnnotationHistory { annotations.history }

    /// Adds the text typed into an open text input, if there is one, as an annotation and closes the input, as a press
    /// on the overlay does. Copy and Save call it before they take the image, so the typed text is in it
    /// (capture-annotation::REQ-002/AC-05).
    public func commitOpenText() { annotations.commitOpenText?() }

    public func undoAnnotation() { annotations.undo() }

    public func redoAnnotation() { annotations.redo() }

    /// The annotations of the selection on screen, in the order they were drawn.
    var currentAnnotations: [CaptureAnnotation] { annotations.scene.annotations }

    /// The frozen frame shown on the overlay of a display.
    func frozenFrame(ofDisplay displayID: UInt32) -> CGImage? {
        panels.first { $0.displayID == displayID }?.overlayView?.backdrop?.frame
    }

    private func refreshAnnotations(of session: CaptureAnnotationSession) {
        guard session === annotations || session === pendingAnnotations else { return }
        for panel in pendingPanels + panels {
            panel.overlayView?.annotationsChanged()
        }
    }

    private func pointerPassed(_ event: PassedPointerEvent) {
        switch event {
        case .moved:
            hover(pendingPanels)
        case .pressed:
            // The press may have activated the app under the overlay, which then takes the keyboard;
            // take it back so `Esc` still reaches the capture.
            pendingPanels.last?.makeKey()
        }
    }

    private func hover(_ panels: [CaptureOverlayPanel]) {
        let pointer = pointerLocation()
        for panel in panels {
            panel.overlayView?.hover(at: panel.localPoint(fromGlobal: pointer))
        }
    }

    private func stopPointerEvents() {
        stopObservingPointerEvents?()
        stopObservingPointerEvents = nil
    }

    private func retire(_ panels: [CaptureOverlayPanel]) {
        for panel in panels {
            // An alert shown as a sheet ends with its overlay.
            if let sheet = panel.attachedSheet { panel.endSheet(sheet) }
            panel.orderOut(nil)
            panel.contentView = nil
        }
    }
}

private extension NSScreen {
    var displayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
            .uint32Value
    }
}

private final class CaptureOverlayPanel: NSPanel {
    let displayID: UInt32
    private(set) var overlayScreen: NSScreen

    init(displayID: UInt32, screen: NSScreen) {
        self.displayID = displayID
        overlayScreen = screen
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        // Transparent until the frozen frame arrives: the pending overlay dims
        // the live screen, then the frozen frame covers it at native resolution.
        isOpaque = false
        backgroundColor = .clear
        // Until its frozen frame is attached the overlay lets the mouse through: a window
        // taking the mouse under the pointer makes the app there drop its hover content
        // before the frame is taken. `commit` takes the mouse, clear areas included.
        ignoresMouseEvents = true
        // The default window-open animation starts the panel slightly smaller than
        // the screen and grows it over several frames; the overlay must cover at once.
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }

    var overlayView: CaptureOverlayView? {
        contentView as? CaptureOverlayView
    }

    func place(on screen: NSScreen) {
        overlayScreen = screen
        if frame != screen.frame {
            setFrame(screen.frame, display: false)
        }
    }

    /// The snap region under a point of this panel's view, both in view coordinates. The
    /// resolver works in global top-left coordinates, flipped against the primary display.
    func snapRegion(at point: CGPoint, resolver: CaptureSnapRegionResolver) -> CGRect {
        let flipHeight = NSScreen.screens.first?.frame.height ?? frame.height
        func topLeft(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: flipHeight - rect.maxY, width: rect.width, height: rect.height)
        }
        let display = CaptureSnapDisplay(
            frame: topLeft(overlayScreen.frame),
            visibleFrame: topLeft(overlayScreen.visibleFrame),
            pointPixelScale: Double(overlayScreen.backingScaleFactor)
        )
        let global = CGPoint(x: frame.minX + point.x, y: flipHeight - (frame.minY + point.y))
        let region = resolver.region(at: global, on: display)
        return CGRect(
            x: region.minX - frame.minX,
            y: flipHeight - region.maxY - frame.minY,
            width: region.width,
            height: region.height
        )
    }

    func localPoint(fromGlobal point: CGPoint) -> CGPoint? {
        guard frame.contains(point) else { return nil }
        return CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
    }
}

/// Renders with layers: the frozen frame is a layer's contents, so dragging only
/// rebuilds two small paths instead of redrawing a full-resolution frame.
private final class CaptureOverlayView: NSView {
    private enum SnapRegions {
        case awaiting
        case ready((CGPoint) -> CGRect)
        case unavailable
    }

    private let onSelection: @MainActor (CapturePoint, CapturePoint, CGRect) -> Void
    private let onCancel: @MainActor () -> Void
    /// The confirmed selection while it is adjusted.
    private let onSelectionChanging: @MainActor (CGRect) -> Void
    /// A press that starts a new selection rather than adjusting the confirmed one.
    private let onSelectionStarting: @MainActor () -> Void
    /// Whether a double-click inside the selection means something to the host now; if not, its clicks are two clicks.
    private let acceptsDoubleClick: @MainActor () -> Bool
    private let onDoubleClick: @MainActor () -> Void
    private let annotations: CaptureAnnotationSession
    private let frameLayer = CALayer()
    private let annotationLayer = CaptureAnnotationLayer()
    private let dimLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()
    private let handleLayer = CAShapeLayer()
    /// A resize or move of the confirmed selection in progress (v1-core::REQ-007).
    private var adjustment: (edges: Set<Edge>?, start: CGPoint, original: CGRect)?

    /// The sides a handle moves; `nil` edges in `adjustment` means a move.
    private enum Edge { case left, right, top, bottom }
    private static let handleSize: CGFloat = 7
    private static let handleHitSize: CGFloat = 12
    private var geometry: CaptureDisplayGeometry?
    /// Presses start nothing while the save panel or an alert is shown above the overlay.
    var selectionEnabled = true
    private var selectionLocked = false
    private var snapRegions = SnapRegions.awaiting
    private var press: CGPoint?
    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?
    /// The snap region shown while no drag is in progress, or the region a click selected.
    private var snapped: CGRect?
    /// A click made before the window list arrived; resolved when it does.
    private var clickBeforeSnapRegions: CGPoint?
    private var selectionSettled = false
    /// The annotation being drawn, from the press to the release.
    private var draft: CaptureAnnotation?
    /// The text input open on this overlay, from the press of the Text tool until the text is added or dropped.
    private var textInput: CaptureTextInput?
    /// The press under way, while it can still be a click inside the settled selection.
    private var clickPress: CaptureOverlayClick?
    /// The click before the press under way, when the two are near enough in time and place for a double-click.
    private var firstClick: CaptureOverlayClick?
    /// The latest press that was released as a click.
    private var latestClick: CaptureOverlayClick?

    init(
        annotations: CaptureAnnotationSession,
        onSelection: @escaping @MainActor (CapturePoint, CapturePoint, CGRect) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onSelectionChanging: @escaping @MainActor (CGRect) -> Void,
        onSelectionStarting: @escaping @MainActor () -> Void,
        acceptsDoubleClick: @escaping @MainActor () -> Bool,
        onDoubleClick: @escaping @MainActor () -> Void
    ) {
        self.annotations = annotations
        self.onSelection = onSelection
        self.onCancel = onCancel
        self.onSelectionChanging = onSelectionChanging
        self.onSelectionStarting = onSelectionStarting
        self.acceptsDoubleClick = acceptsDoubleClick
        self.onDoubleClick = onDoubleClick
        super.init(frame: .zero)
        wantsLayer = true
        frameLayer.contentsGravity = .resize
        frameLayer.magnificationFilter = .nearest
        frameLayer.minificationFilter = .nearest
        dimLayer.fillRule = .evenOdd
        borderLayer.fillColor = nil
        borderLayer.lineWidth = 1
        handleLayer.lineWidth = 1
        annotationLayer.masksToBounds = true
        annotationLayer.isHidden = true
        for sublayer in [frameLayer, annotationLayer, dimLayer, borderLayer, handleLayer] {
            layer?.addSublayer(sublayer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable")
    }

    override var acceptsFirstResponder: Bool { true }

    func attach(_ display: FrozenCaptureDisplay) {
        geometry = display.geometry
        backdrop = CaptureAnnotationBackdrop(frame: display.frame.image, geometry: display.geometry)
        annotationLayer.backdrop = backdrop
        updateLayers { frameLayer.contents = display.frame.image }
    }

    /// The frozen frame this overlay shows, which a mosaic or blur takes its pixels from.
    private(set) var backdrop: CaptureAnnotationBackdrop?

    /// `pointer` is where the pointer is in this view, or `nil` when it is on another display.
    func attachSnapRegions(_ region: ((CGPoint) -> CGRect)?, pointer: CGPoint?) {
        guard let region else {
            snapRegions = .unavailable
            if let click = clickBeforeSnapRegions {
                clickBeforeSnapRegions = nil
                complete(CGRect(origin: click, size: .zero))
            }
            return
        }
        snapRegions = .ready(region)
        if let click = clickBeforeSnapRegions {
            clickBeforeSnapRegions = nil
            let selection = region(click)
            snapped = selection
            complete(selection)
        } else if press == nil, !selectionSettled, !selectionLocked {
            snapped = pointer.map(region)
            updateLayers()
        }
    }

    func lockSelection() {
        selectionLocked = true
        press = nil
        adjustment = nil
        if !selectionSettled { snapped = nil }
        updateLayers()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        // Mouse movement reaches every display's overlay, not only the key one.
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateLayers()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 1
        updateLayers {
            for sublayer in [frameLayer, annotationLayer, dimLayer, borderLayer, handleLayer] {
                sublayer.contentsScale = scale
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayers()
    }

    override func mouseMoved(with event: NSEvent) {
        hover(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        hover(at: nil)
    }

    /// Shows the snap region under `point`, in view coordinates, or none when the pointer is not
    /// over this view.
    func hover(at point: CGPoint?) {
        guard press == nil, !selectionSettled, !selectionLocked, case .ready(let region) = snapRegions else { return }
        snapped = point.map(region)
        updateLayers()
    }

    override func mouseDown(with event: NSEvent) {
        guard selectionEnabled else { return }
        // A press anywhere on an overlay adds the text of an open input, and then acts as it would on its own
        // (capture-annotation::REQ-002/AC-05, capture-annotation::REQ-002/AC-01).
        annotations.commitOpenText?()
        window?.makeKey()
        let point = convert(event.locationInWindow, from: nil)
        firstClick = event.clickCount > 1 ? latestClick : nil
        latestClick = nil
        clickPress = settledSelection.flatMap { selection in
            selection.contains(point)
                ? CaptureOverlayClick(point: point, selection: selection, annotations: annotations.scene) : nil
        }
        // With a tool selected a press draws inside the selection and does nothing elsewhere, so it never
        // moves or resizes the selection or starts another one (capture-annotation::REQ-002/AC-01).
        if let tool = annotations.settings.tool {
            guard let region = settledSelection, region.contains(point) else { return }
            if tool == .text {
                openTextInput(at: point)
                return
            }
            draft = CaptureAnnotation(
                tool: tool, at: point, style: annotations.settings.style, number: annotations.scene.nextNumber
            )
            updateLayers()
            return
        }
        guard !selectionLocked else { return }
        if let confirmed = confirmedSelection {
            if let edges = Self.handles(of: confirmed).first(where: { $0.hitRect.contains(point) })?.edges {
                adjustment = (edges, point, confirmed)
                return
            }
            if confirmed.contains(point) {
                adjustment = (nil, point, confirmed)
                return
            }
        }
        onSelectionStarting()
        press = point
        dragStart = nil
        dragCurrent = nil
        clickBeforeSnapRegions = nil
        selectionSettled = false
        if case .ready(let region) = snapRegions { snapped = region(point) }
        updateLayers()
    }

    override func mouseDragged(with event: NSEvent) {
        if let press = clickPress,
           !CaptureOverlayClick.isClick(from: press.point, to: convert(event.locationInWindow, from: nil)) {
            clickPress = nil
        }
        if draft != nil {
            draft?.extend(to: convert(event.locationInWindow, from: nil))
            updateLayers()
            return
        }
        if let adjustment {
            let rect = adjusted(adjustment, to: convert(event.locationInWindow, from: nil))
            snapped = rect
            updateLayers()
            onSelectionChanging(rect)
            return
        }
        guard let press else { return }
        let point = convert(event.locationInWindow, from: nil)
        if dragStart == nil {
            guard !CaptureOverlayClick.isClick(from: press, to: point) else { return }
            dragStart = press
        }
        dragCurrent = point
        updateLayers()
    }

    override func mouseUp(with event: NSEvent) {
        if let click = clickPress {
            clickPress = nil
            if CaptureOverlayClick.isClick(from: click.point, to: convert(event.locationInWindow, from: nil)) {
                if let firstClick, acceptsDoubleClick() {
                    completeDoubleClick(startedBy: firstClick)
                    return
                }
                latestClick = click
            }
        }
        if var finished = draft {
            finished.extend(to: convert(event.locationInWindow, from: nil))
            draft = nil
            // The session redraws every overlay when it takes the annotation; a dropped one only clears the draft.
            if finished.hasUsableSize { annotations.add(finished) }
            updateLayers()
            return
        }
        if let adjustment {
            self.adjustment = nil
            let rect = adjusted(adjustment, to: convert(event.locationInWindow, from: nil))
            guard coversTwoPixels(rect) else {
                // Under two physical pixels: back to the selection before the adjustment.
                snapped = adjustment.original
                updateLayers()
                onSelectionChanging(adjustment.original)
                return
            }
            snapped = rect
            complete(rect)
            return
        }
        guard let press else { return }
        self.press = nil
        let end = convert(event.locationInWindow, from: nil)
        // A release far from the press is a drag even when no drag event arrived in between.
        if dragStart == nil, !CaptureOverlayClick.isClick(from: press, to: end) {
            dragStart = press
        }
        if dragStart != nil {
            dragCurrent = end
            if let rect = selectionRect { complete(rect) }
            return
        }
        switch snapRegions {
        case .ready(let region):
            let selection = region(press)
            snapped = selection
            complete(selection)
        case .awaiting:
            clickBeforeSnapRegions = press
        case .unavailable:
            // Without snap regions a click is an empty selection, as before snapping existed.
            complete(CGRect(origin: press, size: .zero))
        }
    }

    /// Takes back what the two clicks did on their own, such as a number placed or a selection moved by a point, and
    /// tells the host (v1-core::REQ-008/AC-03, capture-annotation::REQ-002/AC-08).
    private func completeDoubleClick(startedBy click: CaptureOverlayClick) {
        firstClick = nil
        draft = nil
        adjustment = nil
        closeTextInput()
        annotations.restore(click.annotations)
        if snapped != click.selection {
            onSelectionChanging(click.selection)
            complete(click.selection)
        } else {
            updateLayers()
        }
        onDoubleClick()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel()
        } else {
            super.keyDown(with: event)
        }
    }

    /// ⌘Z undoes, ⇧⌘Z and ⌘Y redo (capture-annotation::REQ-001/AC-06). They do nothing while the overlay is
    /// held still for the save panel or an alert, or while an annotation is being drawn. While a text input is open
    /// they are the input's, which edits the typed text, so they are passed down to it.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if textInput != nil { return super.performKeyEquivalent(with: event) }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers.contains(.command), !modifiers.contains(.option), !modifiers.contains(.control),
              let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        switch (key, modifiers.contains(.shift)) {
        case ("z", false):
            if selectionEnabled, draft == nil { annotations.undo() }
        case ("z", true), ("y", false):
            if selectionEnabled, draft == nil { annotations.redo() }
        default:
            return super.performKeyEquivalent(with: event)
        }
        return true
    }

    /// The tool, the settings or the annotations changed: handles, cursor and drawing follow. An open text input
    /// follows the chosen colour and width, and is added once the tool is no longer Text.
    func annotationsChanged() {
        if let textInput {
            if annotations.settings.tool == .text {
                textInput.apply(annotations.settings.style)
            } else {
                commitTextInput()
            }
        }
        updateLayers()
    }

    private func openTextInput(at point: CGPoint) {
        let input = CaptureTextInput(anchor: point, style: annotations.settings.style)
        input.onCommit = { [weak self] in self?.commitTextInput() }
        input.onCancel = { [weak self] in self?.closeTextInput() }
        input.takesDoubleClick = { [weak self] event in
            guard let self, selectionEnabled, let selection = settledSelection else { return false }
            return selection.contains(convert(event.locationInWindow, from: nil)) && acceptsDoubleClick()
        }
        input.onDoubleClick = { [weak self] in
            // The first click changed nothing but to open this input.
            self?.closeTextInput()
            self?.onDoubleClick()
        }
        textInput = input
        addSubview(input)
        annotations.commitOpenText = { [weak self] in self?.commitTextInput() }
        window?.makeFirstResponder(input)
    }

    /// Adds the typed text as an annotation, unless it is empty or only spaces, and closes the input.
    private func commitTextInput() {
        guard let input = textInput else { return }
        closeTextInput()
        let annotation = CaptureAnnotation(text: input.string, at: input.anchor, style: input.style)
        if annotation.hasUsableSize { annotations.add(annotation) }
    }

    /// Takes the input away and gives the keyboard back to the overlay, so that the next `Esc` exits the capture.
    private func closeTextInput() {
        guard let input = textInput else { return }
        textInput = nil
        annotations.commitOpenText = nil
        input.removeFromSuperview()
        window?.makeFirstResponder(self)
    }

    private func complete(_ selection: CGRect) {
        selectionSettled = true
        // The confirmed selection is kept as one rectangle so it can be adjusted.
        dragStart = nil
        dragCurrent = nil
        snapped = selection
        updateLayers()
        // Presses reach the overlay only once its frame is attached (ADR-0013).
        guard let geometry else { return }
        onSelection(
            CaptureCoordinateMapper.pixelPoint(
                fromLocalAppKitPoint: CapturePoint(x: selection.minX, y: selection.minY),
                geometry: geometry
            ),
            CaptureCoordinateMapper.pixelPoint(
                fromLocalAppKitPoint: CapturePoint(x: selection.maxX, y: selection.maxY),
                geometry: geometry
            ),
            selection
        )
    }

    /// The selection the toolbar belongs to, once the frozen frame is shown. One under two
    /// physical pixels never gets a toolbar, so it gets no handles either (v1-core::REQ-007/AC-01).
    private var confirmedSelection: CGRect? {
        selectionLocked ? nil : settledSelection
    }

    /// The selection once it is settled, locked or not: annotations are drawn and shown inside it, and a
    /// tool does not adjust it.
    private var settledSelection: CGRect? {
        guard selectionSettled, geometry != nil, press == nil,
              let snapped, coversTwoPixels(snapped) else { return nil }
        return snapped
    }

    /// Withdraws a settled selection when a new one starts; returns whether there was one.
    func discardSettledSelection() -> Bool {
        guard selectionSettled, geometry != nil, press == nil else { return false }
        selectionSettled = false
        snapped = nil
        adjustment = nil
        draft = nil
        updateLayers()
        return true
    }

    private func adjusted(
        _ adjustment: (edges: Set<Edge>?, start: CGPoint, original: CGRect),
        to point: CGPoint
    ) -> CGRect {
        let dx = point.x - adjustment.start.x
        let dy = point.y - adjustment.start.y
        let original = adjustment.original
        guard let edges = adjustment.edges else {
            return CGRect(
                x: min(max(original.minX + dx, bounds.minX), bounds.maxX - original.width),
                y: min(max(original.minY + dy, bounds.minY), bounds.maxY - original.height),
                width: original.width,
                height: original.height
            )
        }
        var minX = original.minX, maxX = original.maxX
        var minY = original.minY, maxY = original.maxY
        if edges.contains(.left) { minX += dx }
        if edges.contains(.right) { maxX += dx }
        if edges.contains(.bottom) { minY += dy }
        if edges.contains(.top) { maxY += dy }
        // Dragging past the opposite side flips the rectangle instead of inverting it.
        let left = max(min(minX, maxX), bounds.minX), right = min(max(minX, maxX), bounds.maxX)
        let bottom = max(min(minY, maxY), bounds.minY), top = min(max(minY, maxY), bounds.maxY)
        return CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }

    /// Whether the crop of the rectangle is at least 2 × 2 pixels, rounded as the session crops it.
    private func coversTwoPixels(_ rect: CGRect) -> Bool {
        guard let geometry else { return false }
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)].map {
            CaptureCoordinateMapper.pixelPoint(
                fromLocalAppKitPoint: CapturePoint(x: Double($0.x), y: Double($0.y)),
                geometry: geometry
            )
        }
        let pixels = CaptureSelectionSession.integralRect(from: corners[0], to: corners[1], geometry: geometry)
        return pixels.width >= 2 && pixels.height >= 2
    }

    private static func handles(of rect: CGRect) -> [(center: CGPoint, edges: Set<Edge>, hitRect: CGRect)] {
        let points: [(CGPoint, Set<Edge>)] = [
            (CGPoint(x: rect.minX, y: rect.maxY), [.left, .top]),
            (CGPoint(x: rect.midX, y: rect.maxY), [.top]),
            (CGPoint(x: rect.maxX, y: rect.maxY), [.right, .top]),
            (CGPoint(x: rect.maxX, y: rect.midY), [.right]),
            (CGPoint(x: rect.maxX, y: rect.minY), [.right, .bottom]),
            (CGPoint(x: rect.midX, y: rect.minY), [.bottom]),
            (CGPoint(x: rect.minX, y: rect.minY), [.left, .bottom]),
            (CGPoint(x: rect.minX, y: rect.midY), [.left]),
        ]
        return points.map { center, edges in
            let hit = CGRect(x: center.x - handleHitSize / 2, y: center.y - handleHitSize / 2,
                             width: handleHitSize, height: handleHitSize)
            return (center, edges, hit)
        }
    }

    override func resetCursorRects() {
        if annotations.settings.tool != nil {
            // Drawing, not moving: the selection takes a crosshair and no handle shows.
            if let settled = settledSelection { addCursorRect(settled, cursor: .crosshair) }
            return
        }
        guard let confirmed = confirmedSelection else { return }
        addCursorRect(confirmed, cursor: .openHand)
        for handle in Self.handles(of: confirmed) {
            addCursorRect(handle.hitRect, cursor: Self.cursor(for: handle.edges))
        }
    }

    private static func cursor(for edges: Set<Edge>) -> NSCursor {
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition
            switch (edges.contains(.left), edges.contains(.right), edges.contains(.top), edges.contains(.bottom)) {
            case (true, _, true, _): position = .topLeft
            case (_, true, true, _): position = .topRight
            case (true, _, _, true): position = .bottomLeft
            case (_, true, _, true): position = .bottomRight
            case (true, _, _, _): position = .left
            case (_, true, _, _): position = .right
            case (_, _, true, _): position = .top
            default: position = .bottom
            }
            return .frameResize(position: position, directions: .all)
        }
        if edges == [.left] || edges == [.right] { return .resizeLeftRight }
        if edges == [.top] || edges == [.bottom] { return .resizeUpDown }
        return .crosshair
    }

    private func updateLayers(_ changes: () -> Void = {}) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        frameLayer.frame = bounds
        dimLayer.frame = bounds
        borderLayer.frame = bounds
        dimLayer.fillColor = NSColor.black.withAlphaComponent(0.48).cgColor
        let dimmed = CGMutablePath()
        dimmed.addRect(bounds)
        if let selectionRect {
            dimmed.addRect(selectionRect)
            borderLayer.path = CGPath(
                rect: selectionRect.insetBy(dx: 0.5, dy: 0.5),
                transform: nil
            )
            effectiveAppearance.performAsCurrentDrawingAppearance {
                borderLayer.strokeColor = NSColor.controlAccentColor.cgColor
                handleLayer.strokeColor = NSColor.controlAccentColor.cgColor
                handleLayer.fillColor = NSColor.controlBackgroundColor.cgColor
            }
        } else {
            borderLayer.path = nil
        }
        if let confirmed = confirmedSelection, annotations.settings.tool == nil {
            let handles = CGMutablePath()
            for handle in Self.handles(of: confirmed) {
                handles.addRect(CGRect(
                    x: handle.center.x - Self.handleSize / 2,
                    y: handle.center.y - Self.handleSize / 2,
                    width: Self.handleSize,
                    height: Self.handleSize
                ))
            }
            handleLayer.path = handles
        } else {
            handleLayer.path = nil
        }
        handleLayer.frame = bounds
        showAnnotations()
        window?.invalidateCursorRects(for: self)
        dimLayer.path = dimmed
        CATransaction.commit()
    }

    /// Shows the annotations, and the one being drawn, inside the selection and nowhere else
    /// (capture-annotation::REQ-002/AC-07). The layer is as big as the selection and clips what lies outside.
    private func showAnnotations() {
        guard let region = settledSelection else {
            annotationLayer.isHidden = true
            return
        }
        annotationLayer.isHidden = false
        annotationLayer.frame = region
        annotationLayer.show(annotations.scene.annotations + (draft.map { [$0] } ?? []), origin: region.origin)
    }

    /// The dragged rectangle while dragging; otherwise the snap region.
    private var selectionRect: CGRect? {
        guard let dragStart, let dragCurrent else { return snapped }
        return CGRect(
            x: min(dragStart.x, dragCurrent.x),
            y: min(dragStart.y, dragCurrent.y),
            width: abs(dragCurrent.x - dragStart.x),
            height: abs(dragCurrent.y - dragStart.y)
        )
    }
}

/// Draws the annotations in the overlay's points, translated so that the layer, which is as big as the
/// selection, shows the part of them inside it.
private final class CaptureAnnotationLayer: CALayer {
    private var annotations: [CaptureAnnotation] = []
    private var origin = CGPoint.zero
    /// The frozen frame that a mosaic or blur takes its pixels from.
    var backdrop: CaptureAnnotationBackdrop? {
        didSet { setNeedsDisplay() }
    }

    override init() {
        super.init()
        needsDisplayOnBoundsChange = true
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable")
    }

    /// Redraws only when what is shown changed.
    func show(_ annotations: [CaptureAnnotation], origin: CGPoint) {
        guard annotations != self.annotations || origin != self.origin else { return }
        self.annotations = annotations
        self.origin = origin
        setNeedsDisplay()
    }

    override func draw(in context: CGContext) {
        context.translateBy(x: -origin.x, y: -origin.y)
        // The layer is as big as the selection, so an annotation off it shows nothing, and a mosaic or blur
        // that far off is not worth computing.
        for annotation in annotations where annotation.bounds.intersects(frame) {
            CaptureAnnotationRenderer.draw(annotation, in: context, backdrop: backdrop)
        }
    }
}
