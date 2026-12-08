// Coverage gap: the live SMAppService wiring (the adapter reading
// SMAppService.mainApp.status and registering with the system) is not driven
// here, because tests must not touch the real login item. It is checked on an
// installed build: after launch, backgroundtaskmanagementd finds a record for
// /Applications/JustSnap.app instead of answering "record not found".
import ServiceManagement
import Testing
import JustSnapCore
@testable import JustSnapUI

@Suite("Login item status mapping")
struct LoginItemStatusMappingTests {
    // A main app the system holds no record for reports .notFound, not
    // .notRegistered; register() succeeds from that state, so it means the same
    // thing to the app: not a login item yet.
    @Test("each system login item status reads as the app's login item state", arguments: [
        (SMAppService.Status.notFound, LoginItemState.disabled),
        (.notRegistered, .disabled),
        (.enabled, .enabled),
        (.requiresApproval, .requiresApproval),
    ])
    func systemStatusMapsToState(status: SMAppService.Status, expected: LoginItemState) {
        #expect(LoginItemState(status) == expected)
    }
}
