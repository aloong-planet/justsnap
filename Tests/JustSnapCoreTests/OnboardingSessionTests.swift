import JustSnapCapture
import Testing
@testable import JustSnapCore

@Suite("Onboarding readiness")
struct OnboardingSessionTests {
    private static let readyProvider = ProviderReadiness.ready(
        provider: .deepSeek,
        modelID: "deepseek-v4-flash-vision-exp"
    )

    // v1-core §2: only Screen Recording permission blocks Start Using; the Provider and Selected Model are not
    // a condition, whatever state they are in.
    @Test(
        "a ready permission enables Start whatever the Provider state is",
        arguments: [
            ProviderReadiness.missing,
            .pendingModel(.gemini),
            readyProvider,
        ]
    )
    func readyPermissionEnablesStart(provider: ProviderReadiness) {
        let snapshot = OnboardingSession(permission: .ready, provider: provider).snapshot

        #expect(snapshot.blocker == nil)
        #expect(snapshot.canStart)
        #expect(snapshot.canFinishLater)
    }

    // v1-core §2: a permission that is not ready blocks Start Using, also when the Provider is ready, and Later
    // stays available.
    @Test(
        "a permission that is not ready blocks Start and Later is always available",
        arguments: [
            (ScreenCapturePermissionReadiness.notRequested, ProviderReadiness.missing),
            (.unavailable, readyProvider),
            (.restartRequired, .pendingModel(.openAI)),
            (.notRequested, readyProvider),
        ]
    )
    func missingPermissionBlocksStart(
        permission: ScreenCapturePermissionReadiness,
        provider: ProviderReadiness
    ) {
        let snapshot = OnboardingSession(permission: permission, provider: provider).snapshot

        #expect(snapshot.blocker == .screenCapturePermission)
        #expect(!snapshot.canStart)
        #expect(snapshot.canFinishLater)
    }
}
