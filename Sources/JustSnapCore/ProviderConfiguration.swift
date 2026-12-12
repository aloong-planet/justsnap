import Foundation

public enum ProviderID: String, CaseIterable, Codable, Sendable {
    case openAI = "openai"
    case gemini
    case deepSeek = "deepseek"
}

public enum VisionCompatibility: String, Codable, Equatable, Sendable {
    case unknown
    case verified
    case incompatible
}

public enum VisionFailureEvidence: Equatable, Sendable {
    case imageInputUnsupported
    case other
}

public struct ProviderModelState: Codable, Equatable, Sendable {
    public let id: String
    public let visionCompatibility: VisionCompatibility

    public init(id: String, visionCompatibility: VisionCompatibility = .unknown) {
        self.id = id
        self.visionCompatibility = visionCompatibility
    }
}

public struct ProviderConfiguration: Codable, Equatable, Sendable {
    public let models: [ProviderModelState]
    public let fetchedAt: Date
    public let selectedModelID: String?

    public init(
        models: [ProviderModelState],
        fetchedAt: Date,
        selectedModelID: String?
    ) {
        self.models = models
        self.fetchedAt = fetchedAt
        self.selectedModelID = selectedModelID
    }

    public var isUsable: Bool {
        guard let selectedModelID else {
            return false
        }
        return models.contains {
            $0.id == selectedModelID && $0.visionCompatibility != .incompatible
        }
    }
}

public struct ProviderCredential: Codable, Equatable, Sendable {
    public let generation: UUID
    public let apiKey: String

    public init(generation: UUID, apiKey: String) {
        self.generation = generation
        self.apiKey = apiKey
    }
}

public struct PendingProviderReplacement: Codable, Equatable, Sendable {
    public let previousGeneration: UUID?
    public let nextGeneration: UUID
    public let configuration: ProviderConfiguration
    public let restoreCurrentProvider: Bool?

    public init(
        previousGeneration: UUID?,
        nextGeneration: UUID,
        configuration: ProviderConfiguration,
        restoreCurrentProvider: Bool? = nil
    ) {
        self.previousGeneration = previousGeneration
        self.nextGeneration = nextGeneration
        self.configuration = configuration
        self.restoreCurrentProvider = restoreCurrentProvider
    }
}

/// The model a Provider had selected when its key went missing, kept for the next readable key
/// (v1-core failure mode 46).
public struct KeptModelSelection: Codable, Equatable, Sendable {
    public let modelID: String
    public let wasCurrentProvider: Bool

    public init(modelID: String, wasCurrentProvider: Bool) {
        self.modelID = modelID
        self.wasCurrentProvider = wasCurrentProvider
    }
}

public struct ProviderMetadataState: Codable, Equatable, Sendable {
    public var configurations: [ProviderID: ProviderConfiguration]
    public var pendingReplacements: [ProviderID: PendingProviderReplacement]
    public var currentProvider: ProviderID?
    public var keptSelections: [ProviderID: KeptModelSelection]

    public init(
        configurations: [ProviderID: ProviderConfiguration] = [:],
        pendingReplacements: [ProviderID: PendingProviderReplacement] = [:],
        currentProvider: ProviderID? = nil,
        keptSelections: [ProviderID: KeptModelSelection] = [:]
    ) {
        self.configurations = configurations
        self.pendingReplacements = pendingReplacements
        self.currentProvider = currentProvider
        self.keptSelections = keptSelections
    }

    private enum CodingKeys: String, CodingKey {
        case configurations, pendingReplacements, currentProvider, keptSelections
    }

    /// A file written before kept selections existed has no such key and keeps none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        configurations = try container.decode([ProviderID: ProviderConfiguration].self, forKey: .configurations)
        pendingReplacements = try container.decode(
            [ProviderID: PendingProviderReplacement].self, forKey: .pendingReplacements
        )
        currentProvider = try container.decodeIfPresent(ProviderID.self, forKey: .currentProvider)
        keptSelections = try container.decodeIfPresent(
            [ProviderID: KeptModelSelection].self, forKey: .keptSelections
        ) ?? [:]
    }

    /// Makes `provider` current; a Provider whose key went missing while current no longer takes it back.
    mutating func makeCurrent(_ provider: ProviderID) {
        currentProvider = provider
        for (other, kept) in keptSelections where other != provider && kept.wasCurrentProvider {
            keptSelections[other] = KeptModelSelection(modelID: kept.modelID, wasCurrentProvider: false)
        }
    }
}

public protocol ProviderModelListing: Sendable {
    func listModels(provider: ProviderID, apiKey: String) async throws -> [String]
}

public protocol ProviderCredentialStoring: Sendable {
    func credential(for provider: ProviderID) async throws -> ProviderCredential?
    func replaceCredential(_ credential: ProviderCredential, for provider: ProviderID) async throws
    func deleteCredential(for provider: ProviderID) async throws
}

public protocol ProviderMetadataStoring: Sendable {
    func load() async throws -> ProviderMetadataState
    func save(_ state: ProviderMetadataState) async throws
}

public enum ProviderConfigurationError: Error, Equatable {
    case configurationLocked
    case configurationMutationInProgress
    case missingCredential
    case providerNotUsable
    case modelNotFound
    case incompatibleModel
    case inconsistentCredentialState
}

public enum ProviderWorkflowActivity: Equatable, Sendable {
    case capture
    case modelRequest
    case credential(ProviderID)

    public var provider: ProviderID? {
        if case let .credential(provider) = self { return provider }
        return nil
    }
}

public enum ProviderPersistenceError: Error, Equatable, Sendable {
    case metadataUnavailable
    case credentialUnavailable
}

public actor ProviderConfigurationCoordinator: ProviderSetupConfiguring, OperationActivityGating {
    private static let modelCacheLifetime: TimeInterval = 24 * 60 * 60

    private let modelLister: any ProviderModelListing
    private let credentialStore: any ProviderCredentialStoring
    private let metadataStore: any ProviderMetadataStoring
    private let now: @Sendable () -> Date
    private let makeGeneration: @Sendable () -> UUID
    private var activity: (owner: UUID, kind: ProviderWorkflowActivity)?
    private var activityObservers: [UUID: AsyncStream<ProviderWorkflowActivity?>.Continuation] = [:]
    private var recoveryWaiters: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var unavailableProviders: Set<ProviderID> = []

    public init(
        modelLister: any ProviderModelListing,
        credentialStore: any ProviderCredentialStoring,
        metadataStore: any ProviderMetadataStoring,
        now: @escaping @Sendable () -> Date = Date.init,
        makeGeneration: @escaping @Sendable () -> UUID = UUID.init
    ) {
        self.modelLister = modelLister
        self.credentialStore = credentialStore
        self.metadataStore = metadataStore
        self.now = now
        self.makeGeneration = makeGeneration
    }

    public func validateAndSaveKey(
        _ apiKey: String,
        for provider: ProviderID
    ) async throws -> ProviderConfiguration {
        if let issue = ProviderAPIKeyInput.issue(in: apiKey) { throw issue }
        try Task.checkCancellation()
        let lease = try beginConfigurationMutation(for: provider)
        defer { release(lease) }
        unavailableProviders.insert(provider)
        var state = try await loadMetadata()
        let kept = state.keptSelections[provider]
        let previousSelection = state.configurations[provider]?.selectedModelID ?? kept?.modelID
        let restoreCurrentProvider = state.currentProvider == provider
            || (kept?.wasCurrentProvider == true && state.currentProvider == nil)
        let previousGeneration = try await readCredential(for: provider)?.generation
        try Task.checkCancellation()
        let nextGeneration = makeGeneration()
        state.configurations[provider] = nil
        // Persist retirement before deletion: a failed delete must not turn the
        // old key into an apparently orphaned, recoverable credential on restart.
        state.pendingReplacements[provider] = PendingProviderReplacement(
            previousGeneration: previousGeneration, nextGeneration: nextGeneration,
            configuration: ProviderConfiguration(models: [], fetchedAt: now(), selectedModelID: nil),
            restoreCurrentProvider: restoreCurrentProvider
        )
        if restoreCurrentProvider {
            state.currentProvider = nil
        }
        try await saveMetadata(state)
        try await deleteCredential(for: provider)

        let modelIDs: [String]
        do {
            try Task.checkCancellation()
            modelIDs = try await modelLister.listModels(provider: provider, apiKey: apiKey)
            try Task.checkCancellation()
        } catch {
            state.pendingReplacements[provider] = nil
            try await saveMetadata(state)
            throw error
        }
        let models = Self.offeredModels(modelIDs, of: provider)
        let configuration = ProviderConfiguration(
            models: models,
            fetchedAt: now(),
            selectedModelID: previousSelection.flatMap { selectedModelID in
                models.contains { $0.id == selectedModelID } ? selectedModelID : nil
            }
        )
        let nextCredential = ProviderCredential(
            generation: nextGeneration,
            apiKey: apiKey
        )
        state.pendingReplacements[provider] = PendingProviderReplacement(
            previousGeneration: nil,
            nextGeneration: nextCredential.generation,
            configuration: configuration,
            restoreCurrentProvider: restoreCurrentProvider
        )
        try await saveMetadata(state)
        do {
            try Task.checkCancellation()
            try await writeCredential(nextCredential, for: provider)
        } catch {
            state.pendingReplacements[provider] = nil
            do {
                try await saveMetadata(state)
            } catch {
                throw ProviderConfigurationError.inconsistentCredentialState
            }
            throw error
        }
        try Task.checkCancellation()
        state.configurations[provider] = configuration
        state.keptSelections[provider] = nil
        if restoreCurrentProvider, configuration.isUsable {
            state.makeCurrent(provider)
        }
        state.pendingReplacements[provider] = nil
        try await saveMetadata(state)
        unavailableProviders.remove(provider)
        return configuration
    }

    public func configurationState() async throws -> ProviderMetadataState {
        var state = try await loadMetadata()
        for provider in unavailableProviders.union(state.pendingReplacements.keys) {
            state.configurations[provider] = nil
            if state.currentProvider == provider { state.currentProvider = nil }
        }
        return state
    }

    public func apiKey(for provider: ProviderID) async throws -> String? {
        do { return try await readCredential(for: provider)?.apiKey }
        catch {
            unavailableProviders.insert(provider)
            throw error
        }
    }

    public func reconcileCredentialState(
        for provider: ProviderID,
        onRecovery: @escaping @Sendable () async -> Void = {}
    ) async throws -> ProviderMetadataState {
        try await reconcileCredentials(for: [provider], onRecovery: onRecovery)
    }

    private func reconcileCredentials(
        for providers: [ProviderID],
        onRecovery: @escaping @Sendable () async -> Void
    ) async throws -> ProviderMetadataState {
        try Task.checkCancellation()
        let lease = try await beginRecoveryMutation(for: providers.first ?? .deepSeek)
        defer { release(lease) }
        var state = try await loadMetadata()
        let originalState = state
        for provider in providers {
            activity = (lease, .credential(provider))
            publishActivity()
            unavailableProviders.insert(provider)
            let storedCredential = try await readCredential(for: provider)
            try Task.checkCancellation()
            guard let credential = storedCredential else {
                // A missing key keeps the model for the next readable key; a read error never gets here (v1-core failure mode 46).
                if state.pendingReplacements[provider] == nil,
                   let modelID = state.configurations[provider]?.selectedModelID {
                    state.keptSelections[provider] = KeptModelSelection(
                        modelID: modelID, wasCurrentProvider: state.currentProvider == provider
                    )
                }
                state.configurations[provider] = nil
                state.pendingReplacements[provider] = nil
                if state.currentProvider == provider { state.currentProvider = nil }
                continue
            }
            let pending = state.pendingReplacements[provider]
            if let pending, pending.nextGeneration != credential.generation {
                if pending.previousGeneration == credential.generation {
                    try await deleteCredential(for: provider)
                    state.configurations[provider] = nil
                    state.pendingReplacements[provider] = nil
                    if state.currentProvider == provider { state.currentProvider = nil }
                    continue
                }
                throw ProviderConfigurationError.inconsistentCredentialState
            }
            guard state.configurations[provider] == nil || pending != nil else { continue }
            await onRecovery()
            try Task.checkCancellation()
            let modelIDs = try await modelLister.listModels(provider: provider, apiKey: credential.apiKey)
            try Task.checkCancellation()
            let models = Self.offeredModels(modelIDs, of: provider)
            // An interrupted replacement already carries any kept model in its own configuration.
            let kept = pending == nil ? state.keptSelections[provider] : nil
            let selection = pending?.configuration.selectedModelID ?? kept?.modelID
            state.configurations[provider] = ProviderConfiguration(
                models: models,
                fetchedAt: now(), selectedModelID: selection.flatMap { selectedModelID in
                    models.contains { $0.id == selectedModelID } ? selectedModelID : nil
                }
            )
            let restoreCurrentProvider = pending?.restoreCurrentProvider == true || kept?.wasCurrentProvider == true
            if restoreCurrentProvider, state.currentProvider == nil,
               state.configurations[provider]?.isUsable == true {
                state.makeCurrent(provider)
            }
            state.keptSelections[provider] = nil
            state.pendingReplacements[provider] = nil
        }
        if state != originalState { try await saveMetadata(state) }
        unavailableProviders.subtract(providers)
        return state
    }

    public func shouldRefreshModelsOnSettingsOpen(
        for provider: ProviderID
    ) async throws -> Bool {
        guard let configuration = try await loadMetadata().configurations[provider] else {
            return true
        }
        return now().timeIntervalSince(configuration.fetchedAt) >= Self.modelCacheLifetime
    }

    public func refreshModels(for provider: ProviderID) async throws -> ProviderConfiguration {
        let lease = try beginConfigurationMutation(for: provider)
        defer { release(lease) }
        return try await replaceModelList(of: provider)
    }

    /// A model-unavailable error refreshes the list once, as part of the request that got it (v1-core failure mode 11).
    /// That request holds the activity, so nothing else can change the configuration and there is no lease to take.
    public func refreshModelsForRequest(provider: ProviderID) async throws {
        guard case .modelRequest = activity?.kind else { throw ProviderConfigurationError.configurationLocked }
        try Task.checkCancellation()
        _ = try await replaceModelList(of: provider)
    }

    private func replaceModelList(of provider: ProviderID) async throws -> ProviderConfiguration {
        guard let credential = try await readCredential(for: provider) else {
            throw ProviderConfigurationError.missingCredential
        }
        let modelIDs = try await modelLister.listModels(
            provider: provider,
            apiKey: credential.apiKey
        )
        let models = Self.offeredModels(modelIDs, of: provider)
        var state = try await loadMetadata()
        let previousSelection = state.configurations[provider]?.selectedModelID
        let refreshed = ProviderConfiguration(
            models: models,
            fetchedAt: now(),
            selectedModelID: previousSelection.flatMap { selectedModelID in
                models.contains { $0.id == selectedModelID } ? selectedModelID : nil
            }
        )
        state.configurations[provider] = refreshed
        try await saveMetadata(state)
        return refreshed
    }

    public func selectModel(
        _ modelID: String,
        for provider: ProviderID
    ) async throws -> ProviderConfiguration {
        let lease = try beginConfigurationMutation(for: provider)
        defer { release(lease) }
        guard try await readCredential(for: provider) != nil else {
            throw ProviderConfigurationError.missingCredential
        }
        var state = try await loadMetadata()
        guard let configuration = state.configurations[provider],
              let model = configuration.models.first(where: { $0.id == modelID }) else {
            throw ProviderConfigurationError.modelNotFound
        }
        guard model.visionCompatibility != .incompatible else {
            throw ProviderConfigurationError.incompatibleModel
        }
        let selected = ProviderConfiguration(
            models: configuration.models,
            fetchedAt: configuration.fetchedAt,
            selectedModelID: modelID
        )
        state.configurations[provider] = selected
        if state.currentProvider == nil {
            state.makeCurrent(provider)
        }
        try await saveMetadata(state)
        return selected
    }

    @discardableResult
    public func beginRequestConfigurationFreeze() throws -> UUID {
        try beginActivity(.modelRequest)
    }

    public func acquire() -> UUID? {
        try? beginRequestConfigurationFreeze()
    }

    public func beginCaptureActivity(replacing owner: UUID? = nil) throws -> UUID {
        if let owner, activity?.owner == owner, activity?.kind == .capture { return owner }
        return try beginActivity(.capture)
    }

    public func transitionCaptureToModelRequest(_ owner: UUID) throws {
        guard activity?.owner == owner, activity?.kind == .capture else {
            throw ProviderConfigurationError.configurationLocked
        }
        activity = (owner, .modelRequest)
        publishActivity()
    }

    /// A request made from an open capture hands the activity back when it ends. Nothing else can start
    /// in between, so waiting recovery keeps waiting until the capture itself is released.
    public func transitionModelRequestToCapture(_ owner: UUID) throws {
        guard activity?.owner == owner, activity?.kind == .modelRequest else {
            throw ProviderConfigurationError.configurationLocked
        }
        activity = (owner, .capture)
        publishActivity()
    }

    public func currentActivity() -> ProviderWorkflowActivity? { activity?.kind }

    public func activityChanges() -> AsyncStream<ProviderWorkflowActivity?> {
        let id = UUID()
        let channel = AsyncStream<ProviderWorkflowActivity?>.makeStream(bufferingPolicy: .bufferingNewest(1))
        activityObservers[id] = channel.continuation
        channel.continuation.yield(activity?.kind)
        channel.continuation.onTermination = { [weak self] _ in
            Task { await self?.removeActivityObserver(id) }
        }
        return channel.stream
    }

    public func release(_ owner: UUID) {
        guard activity?.owner == owner else { return }
        activity = nil
        publishActivity()
        resumeRecoveryWaiters()
    }

    private func removeActivityObserver(_ id: UUID) {
        activityObservers[id] = nil
    }

    private func publishActivity() {
        for observer in activityObservers.values { observer.yield(activity?.kind) }
    }

    private func beginActivity(_ kind: ProviderWorkflowActivity) throws -> UUID {
        if let activity {
            throw activity.kind.provider == nil
                ? ProviderConfigurationError.configurationLocked
                : ProviderConfigurationError.configurationMutationInProgress
        }
        let owner = UUID()
        activity = (owner, kind)
        publishActivity()
        return owner
    }

    public func setCurrentProvider(_ provider: ProviderID) async throws {
        let lease = try beginConfigurationMutation(for: provider)
        defer { release(lease) }
        guard try await readCredential(for: provider) != nil else {
            throw ProviderConfigurationError.missingCredential
        }
        var state = try await loadMetadata()
        guard state.configurations[provider]?.isUsable == true else {
            throw ProviderConfigurationError.providerNotUsable
        }
        state.makeCurrent(provider)
        try await saveMetadata(state)
    }

    public func clearProvider(_ provider: ProviderID) async throws {
        let lease = try beginConfigurationMutation(for: provider)
        defer { release(lease) }
        try await deleteCredential(for: provider)
        var state = try await loadMetadata()
        state.configurations[provider] = nil
        state.pendingReplacements[provider] = nil
        state.keptSelections[provider] = nil
        if state.currentProvider == provider {
            state.currentProvider = nil
        }
        try await saveMetadata(state)
    }

    public func recordVisionSuccess(
        provider: ProviderID,
        modelID: String
    ) async throws {
        var state = try await loadMetadata()
        guard let configuration = state.configurations[provider],
              configuration.models.contains(where: { $0.id == modelID }) else {
            throw ProviderConfigurationError.modelNotFound
        }
        let models = configuration.models.map { model in
            model.id == modelID
                ? ProviderModelState(id: model.id, visionCompatibility: .verified)
                : model
        }
        state.configurations[provider] = ProviderConfiguration(
            models: models,
            fetchedAt: configuration.fetchedAt,
            selectedModelID: configuration.selectedModelID
        )
        try await saveMetadata(state)
    }

    public func recordVisionFailure(
        provider: ProviderID,
        modelID: String,
        evidence: VisionFailureEvidence
    ) async throws {
        guard evidence == .imageInputUnsupported else {
            return
        }
        var state = try await loadMetadata()
        guard let configuration = state.configurations[provider],
              configuration.models.contains(where: { $0.id == modelID }) else {
            throw ProviderConfigurationError.modelNotFound
        }
        let models = configuration.models.map { model in
            model.id == modelID
                ? ProviderModelState(id: model.id, visionCompatibility: .incompatible)
                : model
        }
        state.configurations[provider] = ProviderConfiguration(
            models: models,
            fetchedAt: configuration.fetchedAt,
            selectedModelID: configuration.selectedModelID == modelID
                ? nil
                : configuration.selectedModelID
        )
        try await saveMetadata(state)
    }

    /// The listed models the app offers (v1-core::REQ-016), without duplicates, in listed order.
    private static func offeredModels(_ modelIDs: [String], of provider: ProviderID) -> [ProviderModelState] {
        var seenModelIDs = Set<String>()
        return modelIDs.compactMap { modelID -> ProviderModelState? in
            guard !modelID.isEmpty,
                  ProviderModelRules.isOffered(provider: provider, modelID: modelID),
                  seenModelIDs.insert(modelID).inserted else {
                return nil
            }
            return ProviderModelState(id: modelID)
        }
    }

    private func beginConfigurationMutation(for provider: ProviderID) throws -> UUID {
        try beginActivity(.credential(provider))
    }

    /// A cache saved before the offered-model rules is read through them, and a selected model
    /// they exclude is cleared (v1-core::REQ-016/AC-05).
    private func loadMetadata() async throws -> ProviderMetadataState {
        var state: ProviderMetadataState
        do { state = try await metadataStore.load() }
        catch { throw ProviderPersistenceError.metadataUnavailable }
        for (provider, configuration) in state.configurations {
            let offered = { ProviderModelRules.isOffered(provider: provider, modelID: $0) }
            state.configurations[provider] = ProviderConfiguration(
                models: configuration.models.filter { offered($0.id) },
                fetchedAt: configuration.fetchedAt,
                selectedModelID: configuration.selectedModelID.flatMap { offered($0) ? $0 : nil }
            )
        }
        return state
    }

    private func readCredential(for provider: ProviderID) async throws -> ProviderCredential? {
        do { return try await credentialStore.credential(for: provider) }
        catch {
            unavailableProviders.insert(provider)
            if error is AppleKeychainError { throw error }
            throw ProviderPersistenceError.credentialUnavailable
        }
    }

    private func saveMetadata(_ state: ProviderMetadataState) async throws {
        do { try await metadataStore.save(state) }
        catch { throw ProviderPersistenceError.metadataUnavailable }
    }

    private func writeCredential(_ credential: ProviderCredential, for provider: ProviderID) async throws {
        do { try await credentialStore.replaceCredential(credential, for: provider) }
        catch {
            if error is AppleKeychainError { throw error }
            throw ProviderPersistenceError.credentialUnavailable
        }
    }

    private func deleteCredential(for provider: ProviderID) async throws {
        do { try await credentialStore.deleteCredential(for: provider) }
        catch {
            if error is AppleKeychainError { throw error }
            throw ProviderPersistenceError.credentialUnavailable
        }
    }

    private func beginRecoveryMutation(for provider: ProviderID) async throws -> UUID {
        while activity != nil {
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        recoveryWaiters[id] = continuation
                    }
                }
            } onCancel: {
                Task { await self.cancelRecoveryWaiter(id) }
            }
        }
        try Task.checkCancellation()
        return try beginConfigurationMutation(for: provider)
    }

    private func cancelRecoveryWaiter(_ id: UUID) {
        recoveryWaiters.removeValue(forKey: id)?.resume(throwing: CancellationError())
    }

    private func resumeRecoveryWaiters() {
        let waiters = recoveryWaiters.values
        recoveryWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }

}
