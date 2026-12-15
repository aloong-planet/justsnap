import AppKit
import SwiftUI

/// Where a menu opened from the capture toolbar goes.
enum CaptureToolbarMenuPlacement {
    /// Centred on its button, beside the toolbar on the side away from the selection, or on the other side when
    /// the screen ends there; kept inside the screen (capture-annotation::REQ-001/AC-07).
    static func origin(
        menuSize: CGSize,
        button: CGRect,
        toolbar: CGRect,
        opensUpward: Bool,
        visibleScreenFrame: CGRect
    ) -> CGPoint {
        let below = toolbar.minY - CaptureToolbarMetrics.menuGap - menuSize.height
        let above = toolbar.maxY + CaptureToolbarMetrics.menuGap
        let fitsBelow = below >= visibleScreenFrame.minY
        let fitsAbove = above + menuSize.height <= visibleScreenFrame.maxY
        let isAbove = opensUpward ? fitsAbove || !fitsBelow : !fitsBelow && fitsAbove
        let rightmost = max(visibleScreenFrame.minX, visibleScreenFrame.maxX - menuSize.width)
        return CGPoint(
            x: min(max(button.midX - menuSize.width / 2, visibleScreenFrame.minX), rightmost),
            y: isAbove ? above : below
        )
    }
}

/// The panel of an open menu. Like the toolbar it takes presses without becoming key, so the capture keeps the
/// keyboard.
final class CaptureToolbarMenuPanel: NSPanel {
    var onClose: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

/// Shows a menu beside the toolbar and closes it on a press elsewhere or Escape.
///
/// Not an `NSPopover`: that draws its own arrow and material, and takes a press on its own button as one outside,
/// which would close and reopen it.
@MainActor
final class CaptureToolbarMenuController {
    /// Called when the user closes the menu without choosing.
    var onClose: (() -> Void)?
    private weak var anchor: NSView?
    private var panel: CaptureToolbarMenuPanel?
    private var hosting: NSHostingView<AnyView>?
    private var eventMonitor: Any?

    func present<Content: View>(_ content: Content, from anchor: NSView) {
        guard let toolbar = anchor.window else { return }
        if let hosting {
            hosting.rootView = AnyView(content)
            return
        }
        let hosting = NSHostingView(rootView: AnyView(content))
        let panel = CaptureToolbarMenuPanel()
        panel.appearance = toolbar.effectiveAppearance
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        panel.setFrameOrigin(CaptureToolbarMenuPlacement.origin(
            menuSize: panel.frame.size,
            button: toolbar.convertToScreen(anchor.convert(anchor.bounds, to: nil)),
            toolbar: toolbar.frame,
            opensUpward: (toolbar as? CaptureToolbarPanel)?.opensMenusUpward ?? false,
            visibleScreenFrame: toolbar.screen?.visibleFrame ?? toolbar.frame.insetBy(dx: -10_000, dy: -10_000)
        ))
        panel.onClose = { [weak self] in self?.close() }
        // A child window leaves the screen and moves with the toolbar. Adding it sets its level to the toolbar's,
        // so the level one above is set after.
        toolbar.addChildWindow(panel, ordered: .above)
        panel.level = NSWindow.Level(rawValue: toolbar.level.rawValue + 1)
        self.anchor = anchor
        self.hosting = hosting
        self.panel = panel
        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
        ) { [weak self] event in
            self?.takes(event) == true ? nil : event
        }
    }

    func dismiss() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        if let panel {
            panel.onClose = nil
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        panel = nil
        hosting = nil
    }

    private func close() {
        dismiss()
        onClose?()
    }

    /// Closes the menu for Escape and for a press outside it. Escape does nothing else; a press then acts as it
    /// would on its own, except that one on the menu's own button is left to the button, which closes the menu.
    private func takes(_ event: NSEvent) -> Bool {
        guard let panel, panel.isVisible else { return false }
        if event.type == .keyDown {
            guard event.keyCode == 53 else { return false }
            close()
            return true
        }
        if event.windowNumber == panel.windowNumber { return false }
        if let anchor, event.windowNumber == anchor.window?.windowNumber,
           anchor.convert(anchor.bounds, to: nil).contains(event.locationInWindow) { return false }
        close()
        return false
    }
}

/// The view a menu is opened from, behind its button.
final class CaptureToolbarMenuAnchorView: NSView {
    fileprivate weak var controller: CaptureToolbarMenuController?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { controller?.dismiss() }
    }
}

private struct CaptureToolbarMenuAnchor<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let content: Content

    func makeCoordinator() -> CaptureToolbarMenuController { CaptureToolbarMenuController() }

    func makeNSView(context: Context) -> CaptureToolbarMenuAnchorView {
        let anchor = CaptureToolbarMenuAnchorView()
        anchor.controller = context.coordinator
        return anchor
    }

    func updateNSView(_ anchor: CaptureToolbarMenuAnchorView, context: Context) {
        let isPresented = $isPresented
        context.coordinator.onClose = { isPresented.wrappedValue = false }
        if self.isPresented {
            context.coordinator.present(content, from: anchor)
        } else {
            context.coordinator.dismiss()
        }
    }

    static func dismantleNSView(_ anchor: CaptureToolbarMenuAnchorView, coordinator: CaptureToolbarMenuController) {
        coordinator.onClose = nil
        coordinator.dismiss()
    }
}

extension View {
    /// Opens `content` as a menu of the capture toolbar, beside the toolbar and centred on this view.
    func captureToolbarMenu<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        background(CaptureToolbarMenuAnchor(isPresented: isPresented, content: content()))
    }
}
