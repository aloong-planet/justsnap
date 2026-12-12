import JustSnapCapture

public enum ProviderReadiness: Equatable, Sendable {
    case missing
    case pendingModel(ProviderID)
    case ready(provider: ProviderID, modelID: String)
}

/// What keeps Start Using disabled. Only Screen Recording permission does; the Provider and Selected Model are
/// what Extract and Translate need, not a condition for starting (v1-core §2).
public enum OnboardingBlocker: Equatable, Sendable {
    case screenCapturePermission
}

public struct OnboardingSnapshot: Equatable, Sendable {
    public let permission: ScreenCapturePermissionReadiness
    public let provider: ProviderReadiness
    public let blocker: OnboardingBlocker?
    public let canStart: Bool
    public let canFinishLater: Bool

    public init(
        permission: ScreenCapturePermissionReadiness,
        provider: ProviderReadiness,
        blocker: OnboardingBlocker?,
        canStart: Bool,
        canFinishLater: Bool
    ) {
        self.permission = permission
        self.provider = provider
        self.blocker = blocker
        self.canStart = canStart
        self.canFinishLater = canFinishLater
    }
}

public struct OnboardingSession: Equatable, Sendable {
    public var permission: ScreenCapturePermissionReadiness
    public var provider: ProviderReadiness

    public init(
        permission: ScreenCapturePermissionReadiness,
        provider: ProviderReadiness
    ) {
        self.permission = permission
        self.provider = provider
    }

    public var snapshot: OnboardingSnapshot {
        let blocker: OnboardingBlocker? = permission == .ready ? nil : .screenCapturePermission
        return OnboardingSnapshot(
            permission: permission,
            provider: provider,
            blocker: blocker,
            canStart: blocker == nil,
            canFinishLater: true
        )
    }
}
