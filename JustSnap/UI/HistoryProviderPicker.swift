import AppKit
import SwiftUI

// The history Provider filter is an AppKit popup button, like ProviderModelPicker.
// On macOS 27 a SwiftUI menu Picker is no longer backed by NSPopUpButton, so an
// in-process test could reach it only by opening its real menu. A test process that
// opened one and ended it from code kept the system keyboard focus until it was
// killed. With NSPopUpButton, tests choose an item through its menu without opening it.
struct HistoryProviderPicker: NSViewRepresentable {
    /// Provider IDs in menu order, after "All Providers"; a nil selection is all Providers.
    let providerIDs: [String]
    let providerName: (String) -> String
    @Binding var selection: String?

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let picker = NSPopUpButton(frame: .zero, pullsDown: false)
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.select(_:))
        return picker
    }

    func updateNSView(_ picker: NSPopUpButton, context: Context) {
        context.coordinator.selection = $selection
        // Set on every update so a language change reaches VoiceOver.
        picker.setAccessibilityLabel(JustSnapStrings.historyProviderSettings)
        let titles = [JustSnapStrings.historyAllProviders] + providerIDs.map(providerName)
        if picker.itemTitles != titles {
            picker.removeAllItems()
            picker.addItems(withTitles: titles)
        }
        for (index, item) in picker.itemArray.enumerated() {
            item.representedObject = index == 0 ? nil : providerIDs[index - 1]
        }
        picker.selectItem(at: selection.flatMap { providerIDs.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
    }

    // NSPopUpButton's own width fits its widest item whichever is selected; the caller's frame keeps the toolbar slot.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        let fitting = nsView.intrinsicContentSize
        return CGSize(width: min(fitting.width, proposal.width ?? fitting.width), height: fitting.height)
    }

    @MainActor
    final class Coordinator: NSObject {
        var selection: Binding<String?>
        init(selection: Binding<String?>) { self.selection = selection }
        @objc func select(_ sender: NSPopUpButton) {
            selection.wrappedValue = sender.selectedItem?.representedObject as? String
        }
    }
}
