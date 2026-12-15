import Testing

/// Runs each test it marks alone among all tests so marked, across test targets: a test that suspends and then
/// reads which window has the keyboard would otherwise see a window that another suite's test made key meanwhile
/// (docs/postmortems/result-box-test-reads.md). `.serialized` only orders a suite's own tests; this trait also
/// orders suites that live in different test targets and so cannot share a parent suite.
public struct KeyboardExclusive: SuiteTrait, TestTrait, TestScoping {
    public var isRecursive: Bool { true }

    public func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @Sendable () async throws -> Void
    ) async throws {
        // A suite's own scope would hold the lock while its tests wait for it. A test marked more than once
        // (a marked suite inside another, or a marked test in a marked suite) already holds it in the
        // outer scope.
        guard testCase != nil, !KeyboardLock.isHeld else {
            try await function()
            return
        }
        await KeyboardLock.shared.acquire()
        do {
            try await KeyboardLock.$isHeld.withValue(true) { try await function() }
        } catch {
            await KeyboardLock.shared.release()
            throw error
        }
        await KeyboardLock.shared.release()
    }
}

extension Trait where Self == KeyboardExclusive {
    /// Keeps this test or suite from overlapping any other test or suite that takes the keyboard.
    public static var keyboardExclusive: Self { KeyboardExclusive() }
}

private actor KeyboardLock {
    static let shared = KeyboardLock()
    /// Whether the current test already holds the lock.
    @TaskLocal static var isHeld = false
    private var held = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        guard held else {
            held = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// Hands the lock straight to the next waiter, so no newcomer can take it in between.
    func release() {
        if waiters.isEmpty {
            held = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
