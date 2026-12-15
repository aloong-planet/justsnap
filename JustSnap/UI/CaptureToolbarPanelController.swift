import AppKit
import SwiftUI

enum CaptureToolbarPlacement {
    static func origin(
        selectionFrame: CGRect,
        toolbarSize: CGSize,
        visibleScreenFrame: CGRect,
        avoiding resultBox: CGRect? = nil
    ) -> CGPoint {
        let origin = baseOrigin(
            selectionFrame: selectionFrame,
            toolbarSize: toolbarSize,
            visibleScreenFrame: visibleScreenFrame
        )
        // Every button stays reachable next to an open result box (v1-core::REQ-013/AC-06).
        guard let resultBox, CGRect(origin: origin, size: toolbarSize).intersects(resultBox) else { return origin }
        return CGPoint(
            x: max(
                resultBox.minX - JustSnapUIConstants.toolbarResultBoxGap - toolbarSize.width,
                visibleScreenFrame.minX
            ),
            y: origin.y
        )
    }

    private static func baseOrigin(
        selectionFrame: CGRect,
        toolbarSize: CGSize,
        visibleScreenFrame: CGRect
    ) -> CGPoint {
        let gap = JustSnapUIConstants.toolbarSelectionGap
        let belowY = selectionFrame.minY - gap - toolbarSize.height
        let aboveY = selectionFrame.maxY + gap
        guard belowY >= visibleScreenFrame.minY
            || aboveY + toolbarSize.height <= visibleScreenFrame.maxY else {
            // No room below or above, as for a whole display: inside the selection's bottom-right corner.
            let x = min(selectionFrame.maxX, visibleScreenFrame.maxX) - gap - toolbarSize.width
            let y = max(selectionFrame.minY, visibleScreenFrame.minY) + gap
            return CGPoint(
                x: max(x, visibleScreenFrame.minX),
                y: min(y, visibleScreenFrame.maxY - toolbarSize.height)
            )
        }
        let rightmostVisibleX = max(
            visibleScreenFrame.minX,
            visibleScreenFrame.maxX - toolbarSize.width
        )
        let x = min(
            max(selectionFrame.minX, visibleScreenFrame.minX),
            rightmostVisibleX
        )
        return CGPoint(x: x, y: belowY >= visibleScreenFrame.minY ? belowY : aboveY)
    }
}

/// The toolbar's window.
final class CaptureToolbarPanel: NSPanel {
    /// Whether the selection is below the toolbar, so that its menus open above it.
    var opensMenusUpward = false
}

@MainActor
public final class CaptureToolbarPanelController {
    private let toolbarPanel: CaptureToolbarPanel
    public var panel: NSPanel { toolbarPanel }
    private var isSuspended = false

    public init() {
        toolbarPanel = CaptureToolbarPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(
            rawValue: NSWindow.Level.screenSaver.rawValue + 1
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The window draws the toolbar's shadow: the window is as big as the toolbar, so one drawn by the view would
        // be cut off at its edge.
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    public func show<Content: View>(
        content: Content,
        below selectionFrame: CGRect,
        on screen: NSScreen
    ) {
        let hostingView = NSHostingView(rootView: content)
        // Text and symbols round to the pixels of the display they are on, so the toolbar is measured in its window
        // there: outside one it comes out some points wider, and would sit off the selection's edge.
        panel.setFrameOrigin(selectionFrame.origin)
        panel.contentView = hostingView
        panel.setContentSize(hostingView.fittingSize)
        place(below: selectionFrame, on: screen, avoiding: nil)
        panel.orderFrontRegardless()
    }

    /// Moves the visible toolbar to follow a selection or a result box, without rebuilding it.
    public func reposition(below selectionFrame: CGRect, on screen: NSScreen, avoiding resultBox: CGRect? = nil) {
        guard panel.isVisible else { return }
        // The toolbar's width follows the target language's abbreviation.
        if let content = panel.contentView {
            panel.setContentSize(content.fittingSize)
        }
        place(below: selectionFrame, on: screen, avoiding: resultBox)
    }

    private func place(below selectionFrame: CGRect, on screen: NSScreen, avoiding resultBox: CGRect?) {
        let origin = CaptureToolbarPlacement.origin(
            selectionFrame: selectionFrame,
            toolbarSize: panel.frame.size,
            visibleScreenFrame: screen.visibleFrame,
            avoiding: resultBox
        )
        panel.setFrameOrigin(origin)
        toolbarPanel.opensMenusUpward = origin.y >= selectionFrame.maxY
        panel.invalidateShadow()
    }

    /// Keeps the toolbar in front of a result box at the same level.
    public func orderFront() {
        guard panel.isVisible else { return }
        panel.orderFrontRegardless()
    }

    /// Hides a visible toolbar but keeps it for `resume`, while a new capture may still fail.
    public func suspend() {
        guard panel.isVisible else { return }
        isSuspended = true
        // An open menu would come back with the toolbar.
        for case let menu as CaptureToolbarMenuPanel in panel.childWindows ?? [] { menu.onClose?() }
        panel.orderOut(nil)
    }

    /// Shows a suspended toolbar again; does nothing after `hide()`.
    public func resume() {
        guard isSuspended else { return }
        isSuspended = false
        panel.orderFrontRegardless()
    }

    public func hide() {
        isSuspended = false
        panel.orderOut(nil)
        panel.contentView = nil
    }
}
