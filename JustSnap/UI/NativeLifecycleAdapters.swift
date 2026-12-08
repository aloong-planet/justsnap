import AppKit
import Foundation
import ServiceManagement
import JustSnapCore

public final class SMAppServiceLoginItemAdapter: LoginItemServicing, @unchecked Sendable {
    private let service: SMAppService

    public init(service: SMAppService = .mainApp) {
        self.service = service
    }

    public func status() async -> LoginItemState {
        await MainActor.run { LoginItemState(service.status) }
    }

    public func register() async throws {
        try await MainActor.run { try service.register() }
    }

    public func unregister() async throws {
        try await service.unregister()
    }

    public func openSystemSettings() async {
        await MainActor.run {
            guard let url = URL(
                string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
            ) else { return }
            NSWorkspace.shared.open(url)
        }
    }
}

extension LoginItemState {
    init(_ status: SMAppService.Status) {
        switch status {
        case .enabled:
            self = .enabled
        // The system answers .notFound for a main app it holds no record of,
        // which is every install that has not registered yet; register()
        // succeeds from it just as from .notRegistered.
        case .notRegistered, .notFound:
            self = .disabled
        case .requiresApproval:
            self = .requiresApproval
        @unknown default:
            self = .unavailable
        }
    }
}

public final class DistributedPrimaryInstanceMessaging: PrimaryInstanceMessaging, @unchecked Sendable {
    private let notificationCenter: DistributedNotificationCenter
    private let notificationName: Notification.Name
    private let bundleIdentifier: String?
    private let observerLock = NSLock()
    private var observer: NSObjectProtocol?

    public init(
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        notificationCenter: DistributedNotificationCenter = .default()
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.notificationCenter = notificationCenter
        notificationName = Notification.Name(
            "com.justsnap.activation.\(bundleIdentifier ?? "application")"
        )
    }

    deinit {
        observerLock.lock()
        let observer = observer
        observerLock.unlock()
        if let observer { notificationCenter.removeObserver(observer) }
    }

    public func beginObserving(
        _ handler: @escaping @Sendable () async -> Void
    ) async {
        installObserverIfNeeded(handler)
    }

    private func installObserverIfNeeded(
        _ handler: @escaping @Sendable () async -> Void
    ) {
        observerLock.lock()
        defer { observerLock.unlock() }
        guard observer == nil else { return }
        observer = notificationCenter.addObserver(
            forName: notificationName,
            object: nil,
            queue: Foundation.OperationQueue.main
        ) { _ in
            Task { await handler() }
        }
    }

    public func requestActivation() async {
        notificationCenter.postNotificationName(
            notificationName,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        guard let bundleIdentifier else { return }
        _ = await MainActor.run {
            NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleIdentifier
            )
            .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }?
            .activate(options: [.activateAllWindows])
        }
    }
}
