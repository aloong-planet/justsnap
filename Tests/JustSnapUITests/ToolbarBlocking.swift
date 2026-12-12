import JustSnapCore
@testable import JustSnapUI

/// What keeps Extract from starting, for the toolbar and result box tests that hold for each.
enum ToolbarBlock: CaseIterable {
    case unsavedResult
    case noProvider

    /// Blocks Extract in the way this case does; `.noProvider` blocks Translate as well.
    @MainActor
    func apply(to state: CaptureToolbarState) {
        switch self {
        case .unsavedResult: state.unavailableOperations = [.extract]
        case .noProvider: state.providerRequiredOperations = [.extract, .translate]
        }
    }
}
