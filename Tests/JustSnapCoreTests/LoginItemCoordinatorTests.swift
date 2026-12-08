import Testing
@testable import JustSnapCore

@Suite("Login item")
struct LoginItemCoordinatorTests {
    @Test("Default enablement rereads approval state")
    func defaultEnablementRereadsStatus() async {
        let service = LoginItemServiceProbe(
            statuses: [.disabled, .requiresApproval]
        )
        let preference = LoginItemPreferenceProbe(value: nil)
        let coordinator = LoginItemCoordinator(service: service, preference: preference)

        let state = await coordinator.configureAtPrimaryLaunch()

        #expect(state == .requiresApproval)
        #expect(await service.registerCalls == 1)
        #expect(await preference.value == true)
    }

    @Test("Disabled user preference survives the next launch")
    func disabledPreferenceSurvivesLaunch() async throws {
        let service = LoginItemServiceProbe(
            statuses: [.enabled, .disabled, .disabled]
        )
        let preference = LoginItemPreferenceProbe(value: true)
        let coordinator = LoginItemCoordinator(service: service, preference: preference)

        #expect(try await coordinator.setEnabled(false) == .disabled)
        #expect(await preference.value == false)

        let nextCoordinator = LoginItemCoordinator(service: service, preference: preference)
        #expect(await nextCoordinator.configureAtPrimaryLaunch() == .disabled)
        #expect(await service.registerCalls == 0)
        #expect(await service.unregisterCalls == 1)
    }

    @Test("Turning the setting on registers the app")
    func turningOnRegisters() async throws {
        let service = LoginItemServiceProbe(statuses: [.disabled, .enabled])
        let preference = LoginItemPreferenceProbe(value: false)
        let coordinator = LoginItemCoordinator(service: service, preference: preference)

        #expect(try await coordinator.setEnabled(true) == .enabled)
        #expect(await service.registerCalls == 1)
        #expect(await preference.value == true)
    }

    @Test("Launch at Login reads off only while the app is not registered", arguments: [
        (LoginItemState.disabled, false),
        (.enabled, true),
        (.requiresApproval, true),
    ])
    func switchReadsRegistration(state: LoginItemState, on: Bool) {
        #expect(state.showsLaunchAtLoginOn == on)
    }

    @Test("A login item failure at launch leaves startup running with the system's state", arguments: [
        (true, LoginItemState.disabled),
        (false, LoginItemState.enabled),
    ])
    func launchFailureKeepsSystemState(preferenceEnabled: Bool, systemState: LoginItemState) async {
        let service = LoginItemServiceProbe(statuses: [systemState], failure: LoginItemServiceFailure())
        let preference = LoginItemPreferenceProbe(value: preferenceEnabled)
        let coordinator = LoginItemCoordinator(service: service, preference: preference)

        let state = await coordinator.configureAtPrimaryLaunch()

        #expect(state == systemState)
        #expect(await preference.value == preferenceEnabled)
    }
}

private struct LoginItemServiceFailure: Error {}

private actor LoginItemServiceProbe: LoginItemServicing {
    private var statuses: [LoginItemState]
    private let failure: (any Error)?
    private(set) var registerCalls = 0
    private(set) var unregisterCalls = 0

    init(statuses: [LoginItemState], failure: (any Error)? = nil) {
        self.statuses = statuses
        self.failure = failure
    }

    func status() -> LoginItemState {
        statuses.count > 1 ? statuses.removeFirst() : statuses[0]
    }

    func register() throws {
        registerCalls += 1
        if let failure { throw failure }
    }

    func unregister() throws {
        unregisterCalls += 1
        if let failure { throw failure }
    }

    func openSystemSettings() {}
}

private actor LoginItemPreferenceProbe: LoginItemPreferenceStoring {
    var value: Bool?

    init(value: Bool?) {
        self.value = value
    }

    func load() -> Bool? { value }
    func save(_ value: Bool) { self.value = value }
}
