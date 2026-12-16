import AppKit
import Foundation
import JustSnapCapture

/// One capture from start to a confirmed selection, across every display: the pending overlay shown at
/// once, the freeze, the revalidation of the frozen frames, the commit that replaces the previous capture
/// (or the rollback that keeps it), the snap regions, the crops of the selection one after another, and
/// the display changes that retire displays. The host app decides what a confirmed selection is for, when
/// a capture may replace the one on screen, and when a capture ends.
///
/// A capture that is on screen stays until `end()`. Starting another while one is on screen replaces it
/// only when the new one commits; until then the current one is kept and is shown again on any failure.
@MainActor
public final class CaptureFlow {
    /// A selection the host can act on: its display, its crop as an 8-bit sRGB PNG, and where it is on
    /// screen in global AppKit coordinates.
    public struct ConfirmedSelection {
        public let displayID: UInt32
        public let pixelRect: PixelRect
        public let png: Data
        public let screenFrame: CGRect
        public let screen: NSScreen
    }

    public enum StartResult: Equatable, Sendable {
        /// The new capture is on screen and replaced the previous one.
        case committed
        /// `end()` was called while the displays were freezing; there is nothing left to undo.
        case superseded
        /// The host's `canCommit` said no; the previous capture is shown again.
        case declined
        /// Screen recording is not allowed; the previous capture is shown again.
        case permissionRequired
        /// No display could be frozen or covered; the previous capture is shown again.
        case failed
        /// Another start is still freezing; nothing was done.
        case alreadyStarting
    }

    /// Events of one capture. Each start gets its own; an overlay a rollback shows again keeps its own.
    public struct Handlers {
        /// A selection was cropped and is the newest one.
        public var onSelection: @MainActor (ConfirmedSelection) -> Void
        /// The confirmed selection is being adjusted (its frame), or a new selection started (`nil`).
        public var onSelectionChanging: @MainActor (CGRect?, NSScreen) -> Void
        /// Escape was pressed on the overlay.
        public var onEscape: @MainActor () -> Void
        /// Every display of the capture is gone, or the confirmed selection's display changed.
        public var onDisplaysLost: @MainActor () async -> Void
        /// Cropping a selection failed for a reason other than the selection being too small or its
        /// display changing; the capture cannot go on. The crop waits for it, so `currentSelectionPNG()`
        /// returns only after the host has handled it.
        public var onSelectionFailed: @MainActor () async -> Void
        /// What Undo and Redo could do changed: an annotation was drawn, undone or redone, or a new selection
        /// started the annotations over.
        public var onAnnotationHistoryChange: @MainActor (CaptureAnnotationHistory) -> Void
        /// Asked when the confirmed selection is double-clicked: whether `onDoubleClick` is to run now. If not,
        /// the two clicks act as two clicks.
        public var acceptsDoubleClick: @MainActor () -> Bool
        /// The confirmed selection was double-clicked. The clicks changed neither it nor its annotations.
        public var onDoubleClick: @MainActor () -> Void

        public init(
            onSelection: @escaping @MainActor (ConfirmedSelection) -> Void,
            onSelectionChanging: @escaping @MainActor (CGRect?, NSScreen) -> Void = { _, _ in },
            onEscape: @escaping @MainActor () -> Void,
            onDisplaysLost: @escaping @MainActor () async -> Void,
            onSelectionFailed: @escaping @MainActor () async -> Void,
            onAnnotationHistoryChange: @escaping @MainActor (CaptureAnnotationHistory) -> Void = { _ in },
            acceptsDoubleClick: @escaping @MainActor () -> Bool = { false },
            onDoubleClick: @escaping @MainActor () -> Void = {}
        ) {
            self.onSelection = onSelection
            self.onSelectionChanging = onSelectionChanging
            self.onEscape = onEscape
            self.onDisplaysLost = onDisplaysLost
            self.onSelectionFailed = onSelectionFailed
            self.onAnnotationHistoryChange = onAnnotationHistoryChange
            self.acceptsDoubleClick = acceptsDoubleClick
            self.onDoubleClick = onDoubleClick
        }
    }

    private let freezer: CaptureFreezeCoordinator
    private let windowListing: any CaptureWindowListing
    private let displayMonitor: CaptureDisplayMonitor
    private let overlay: FrozenCaptureOverlayController
    private let excludedProcessID: Int32

    /// The start still freezing, if any.
    private var pendingAttempt: UUID?
    /// The capture on screen, if any.
    private var activeAttempt: UUID?
    private var activeHandlers: Handlers?
    private var session: CaptureSelectionSession?
    private var geometries: [UInt32: CaptureDisplayGeometry] = [:]
    /// The newest selection of the capture on screen; `nil` until the user selects on it.
    public private(set) var confirmedSelection: ConfirmedSelection?
    /// Selections are cropped one after another: the session takes no new selection while it crops, so a
    /// release during a crop waits for it, and only the newest selection's crop is kept.
    private var cropTask: Task<Void, Never>?
    private var selectionCount = 0

    /// `excludedProcessID` is the process whose windows give no snap region (the host's own windows).
    public init(
        freezer: CaptureFreezeCoordinator,
        windowListing: any CaptureWindowListing,
        displayMonitor: CaptureDisplayMonitor,
        overlay: FrozenCaptureOverlayController = FrozenCaptureOverlayController(),
        excludedProcessID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) {
        self.freezer = freezer
        self.windowListing = windowListing
        self.displayMonitor = displayMonitor
        self.overlay = overlay
        self.excludedProcessID = excludedProcessID
    }

    /// Whether a capture is on screen.
    public var isActive: Bool { activeAttempt != nil }

    /// Starts a capture. The pending overlay covers every display before this returns its first
    /// suspension; `onPresented` runs then. `canCommit` is asked once the frames are frozen and still
    /// valid; `onCommitted` runs as soon as the new capture replaced the previous one, before anything
    /// can run in between, so the host can retire what belonged to the previous capture.
    public func start(
        handlers: Handlers,
        onPresented: () -> Void = {},
        canCommit: () -> Bool = { true },
        onCommitted: () -> Void = {}
    ) async -> StartResult {
        guard pendingAttempt == nil else { return .alreadyStarting }
        let attempt = UUID()
        pendingAttempt = attempt
        // Cover the displays now; the freeze below excludes this process's windows.
        if overlay.presentPending(
            onSelection: { [weak self] selection in self?.enqueueCrop(of: selection, attempt: attempt, handlers: handlers) },
            onCancel: handlers.onEscape,
            onSelectionChanging: handlers.onSelectionChanging,
            onAnnotationHistoryChange: handlers.onAnnotationHistoryChange,
            acceptsDoubleClick: handlers.acceptsDoubleClick,
            onDoubleClick: handlers.onDoubleClick
        ) {
            onPresented()
            attachSnapRegions(for: attempt)
        }
        let result = await freezer.startCapture()
        guard pendingAttempt == attempt else {
            // The `end()` that cleared this start withdrew its overlay.
            if case let .ready(session, _, _) = result { Task { await session.cancel() } }
            return .superseded
        }
        switch result {
        case let .ready(session, frozenDisplays, _):
            // Revalidate the frozen frames before showing them.
            let invalidated = await session.applyCurrentDisplayGeometries(displayMonitor.currentGeometries())
            guard pendingAttempt == attempt else {
                Task { await session.cancel() }
                return .superseded
            }
            guard canCommit() else {
                withdrawPending(cancelling: session)
                return .declined
            }
            let validDisplays = frozenDisplays.filter { !invalidated.contains($0.geometry.displayID) }
            guard overlay.commit(displays: validDisplays) else {
                withdrawPending(cancelling: session)
                return .failed
            }
            let retiredSession = self.session
            pendingAttempt = nil
            activeAttempt = attempt
            activeHandlers = handlers
            self.session = session
            // The previous capture's selection went with it (v1-core::REQ-001/AC-07).
            confirmedSelection = nil
            geometries = Dictionary(uniqueKeysWithValues: validDisplays
                .filter { overlay.presentedDisplayIDs.contains($0.geometry.displayID) }
                .map { ($0.geometry.displayID, $0.geometry) })
            onCommitted()
            displayMonitor.start { [weak self] geometries in self?.displaysChanged(geometries) }
            // Registration follows an actor hop. Read again while subscribed, before yielding, so a
            // change in that gap cannot leave a stale overlay.
            displaysChanged(displayMonitor.currentGeometries())
            if let retiredSession { Task { await retiredSession.cancel() } }
            return .committed
        case .permissionRequired:
            withdrawPending(cancelling: nil)
            return .permissionRequired
        case .allDisplaysFailed:
            withdrawPending(cancelling: nil)
            return .failed
        }
    }

    /// Ends the capture on screen and any start still freezing: every overlay closes, the frozen frames
    /// are released and display changes are no longer watched. A start still freezing returns
    /// `.superseded`.
    public func end() async {
        let ended = session
        pendingAttempt = nil
        activeAttempt = nil
        activeHandlers = nil
        session = nil
        geometries.removeAll()
        confirmedSelection = nil
        cropTask = nil
        displayMonitor.stop()
        overlay.close()
        await ended?.cancel()
    }

    /// The crop of the confirmed selection as it is now, after any adjustment still being cropped.
    public func currentSelectionPNG() async -> Data? {
        await cropTask?.value
        return confirmedSelection?.png
    }

    /// The crop of the confirmed selection with its annotations drawn in at physical pixel size, as Copy and
    /// Save produce it; the crop itself when there are none (capture-annotation::REQ-004/AC-01). Text Extraction
    /// and Screenshot Translation take `currentSelectionPNG()` instead, which never carries annotations
    /// (ADR-0022). `nil` when nothing is selected or the annotations cannot be drawn into the crop.
    public func currentAnnotatedSelectionPNG() async -> Data? {
        // Text still being typed is added first, so the image has it (capture-annotation::REQ-002/AC-05).
        overlay.commitOpenText()
        guard let png = await currentSelectionPNG(), let selection = confirmedSelection,
              let geometry = geometries[selection.displayID] else { return nil }
        // The overlay's panel is the screen's frame, so the selection's points are its global ones less the origin.
        let local = selection.screenFrame.offsetBy(dx: -selection.screen.frame.minX, dy: -selection.screen.frame.minY)
        return try? CaptureAnnotationRenderer.annotatedPNG(
            capture: png,
            annotations: overlay.currentAnnotations,
            frame: overlay.frozenFrame(ofDisplay: selection.displayID),
            geometry: geometry,
            pixelRect: selection.pixelRect,
            selection: local
        )
    }

    /// The tool, colour and width of the capture on screen. Each capture starts from the defaults; a new
    /// selection keeps them (capture-annotation::REQ-001/AC-05).
    public var annotationSettings: CaptureAnnotationSettings {
        get { overlay.annotationSettings }
        set { overlay.annotationSettings = newValue }
    }

    public func undoAnnotation() { overlay.undoAnnotation() }

    public func redoAnnotation() { overlay.redoAnnotation() }

    /// Shows an alert as a sheet of the overlay, on the given display's overlay when no overlay has the
    /// keyboard; selections wait until it ends.
    public func presentAlert(_ alert: NSAlert, onDisplay displayID: UInt32? = nil) async -> NSApplication.ModalResponse {
        await overlay.presentAlert(alert, onDisplay: displayID)
    }

    /// While `false`, presses on the overlays start no selection or adjustment (a panel is shown above them).
    public func setSelectionEnabled(_ enabled: Bool) {
        overlay.setSelectionEnabled(enabled)
    }

    /// Fixes the selection: presses, hovering and handles do nothing until the capture ends.
    public func lockSelection() {
        overlay.lockSelection()
    }

    /// A start that cannot commit leaves the previous capture exactly as it was.
    private func withdrawPending(cancelling session: CaptureSelectionSession?) {
        pendingAttempt = nil
        overlay.rollback()
        if let session { Task { await session.cancel() } }
    }

    /// Reads the window list alongside the freeze and hands it to this start's overlay only while that
    /// overlay is the newest: pending for this start, or committed with no newer start pending.
    private func attachSnapRegions(for attempt: UUID) {
        let listing = windowListing
        let excludedProcessID = excludedProcessID
        Task { [weak self] in
            let snapshot = await listing.captureWindowSnapshot()
            guard let self else { return }
            let ownsNewestOverlay = pendingAttempt.map { $0 == attempt } ?? (activeAttempt == attempt)
            guard ownsNewestOverlay else { return }
            overlay.attachSnapRegions(snapshot.map {
                CaptureSnapRegionResolver(snapshot: $0, excludedProcessID: excludedProcessID)
            })
        }
    }

    private func enqueueCrop(
        of selection: FrozenCaptureOverlayController.Selection,
        attempt: UUID,
        handlers: Handlers
    ) {
        let previous = cropTask
        selectionCount += 1
        let number = selectionCount
        cropTask = Task {
            await previous?.value
            await self.crop(selection, number: number, attempt: attempt, handlers: handlers)
        }
    }

    private func crop(
        _ selection: FrozenCaptureOverlayController.Selection,
        number: Int,
        attempt: UUID,
        handlers: Handlers
    ) async {
        guard activeAttempt == attempt,
              let session,
              geometries[selection.displayID] != nil else { return }
        displaysChanged(displayMonitor.currentGeometries())
        guard let currentGeometry = geometries[selection.displayID] else { return }
        do {
            try await session.beginSelection(on: selection.displayID, at: selection.start)
            try await session.updateSelection(to: selection.end)
            let selected = try await session.finishSelection(currentGeometry: currentGeometry)
            guard activeAttempt == attempt,
                  self.session === session,
                  geometries[selection.displayID] != nil,
                  selectionCount == number else { return }
            // Displays stay monitored: the selection can still be adjusted until the host locks it.
            let confirmed = ConfirmedSelection(
                displayID: selection.displayID,
                pixelRect: selected.pixelRect,
                png: selected.originalPNG,
                screenFrame: selection.screenFrame,
                screen: selection.screen
            )
            confirmedSelection = confirmed
            handlers.onSelection(confirmed)
        } catch CaptureSelectionError.selectionTooSmall {
            return
        } catch let error as CaptureSelectionError
            where error == .displayUnavailable || error == .displayGeometryChanged || error == .inactiveSession {
            // A display change or a replacement may have retired this drag. The remaining displays and a
            // newer capture belong to their own session.
            return
        } catch {
            guard activeAttempt == attempt else { return }
            await handlers.onSelectionFailed()
        }
    }

    private func displaysChanged(_ current: [CaptureDisplayGeometry]) {
        guard let attempt = activeAttempt,
              let session,
              !geometries.isEmpty else { return }
        let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.displayID, $0) })
        let invalidated = geometries.compactMap { id, frozen in currentByID[id] == frozen ? nil : id }
        guard !invalidated.isEmpty else { return }
        for id in invalidated { geometries.removeValue(forKey: id) }
        // Remove stale native hit targets before yielding to the session actor.
        overlay.invalidateDisplays(invalidated)
        Task { [weak self] in
            _ = await session.applyCurrentDisplayGeometries(current)
            guard let self, activeAttempt == attempt, self.session === session else { return }
            let confirmedDisplayChanged = confirmedSelection.map { invalidated.contains($0.displayID) } ?? false
            if geometries.isEmpty || confirmedDisplayChanged {
                await activeHandlers?.onDisplaysLost()
            }
        }
    }
}
