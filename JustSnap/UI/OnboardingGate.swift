import JustSnapCapture
import JustSnapCore

/// What the onboarding window's readiness gate says (v1-core §2). Only Screen Recording permission keeps
/// Start Using disabled; without a usable Provider and model the gate says what works now and what waits for it.
struct OnboardingGate: Equatable {
    let title: String
    let detail: String

    init(snapshot: OnboardingSnapshot) {
        let providerIsReady = if case .ready = snapshot.provider { true } else { false }
        switch (snapshot.canStart, providerIsReady) {
        case (true, true):
            title = JustSnapStrings.onboardingReadyTitle
            detail = JustSnapStrings.onboardingReadyDetail
        case (true, false):
            title = JustSnapStrings.onboardingCaptureReadyTitle
            detail = Self.sentences(JustSnapStrings.onboardingCaptureReadyDetail, JustSnapStrings.onboardingProviderLater)
        case (false, true):
            title = JustSnapStrings.permissionBlocker
            detail = Self.permissionDetail(snapshot.permission)
        case (false, false):
            title = JustSnapStrings.permissionBlocker
            detail = Self.sentences(Self.permissionDetail(snapshot.permission), JustSnapStrings.onboardingProviderLater)
        }
    }

    private static func sentences(_ first: String, _ second: String) -> String {
        first + " " + second
    }

    private static func permissionDetail(_ permission: ScreenCapturePermissionReadiness) -> String {
        switch permission {
        case .notRequested: JustSnapStrings.permissionRecoveryInitial
        case .unavailable: JustSnapStrings.permissionRecoveryDenied
        case .restartRequired: JustSnapStrings.permissionRecoveryRestart
        case .ready: JustSnapStrings.permissionReady
        }
    }
}
