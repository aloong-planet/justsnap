import Testing
import JustSnapCaptureTestSupport

// The trait's own tests. Suites run in parallel unless something orders them, so the two suites below would
// overlap without the trait; a hang here is a test holding the lock it waits for.
// Not covered: the release after a marked test throws, since a throwing test is recorded as a failure.

@Suite("Keyboard-exclusive suites take turns: first")
struct KeyboardExclusiveFirstSuite {
    @Test(.keyboardExclusive)
    func noOtherMarkedTestRunsMeanwhile() async throws {
        try await expectAloneWhileSuspended()
    }
}

@Suite("Keyboard-exclusive suites take turns: second", .keyboardExclusive)
struct KeyboardExclusiveSecondSuite {
    @Test
    func noOtherMarkedTestRunsMeanwhile() async throws {
        try await expectAloneWhileSuspended()
    }
}

@Suite("A keyboard-exclusive suite inside another", .keyboardExclusive)
struct KeyboardExclusiveOuterSuite {
    @Suite(.keyboardExclusive)
    struct Inner {
        @Test(.keyboardExclusive, .timeLimit(.minutes(1)))
        func runsUnderEveryEnclosingMark() async throws {
            try await expectAloneWhileSuspended()
        }
    }
}

private actor Occupancy {
    static let shared = Occupancy()
    private var inside = 0

    /// Whether another test was already inside.
    func enter() -> Bool {
        inside += 1
        return inside > 1
    }

    /// Whether another test is inside besides the caller.
    func othersInside() -> Bool {
        inside > 1
    }

    func leave() {
        inside -= 1
    }
}

/// Stays inside long enough for a test running alongside to arrive.
private func expectAloneWhileSuspended() async throws {
    let othersInside = await Occupancy.shared.enter()
    try await Task.sleep(for: .milliseconds(300))
    let othersArrived = await Occupancy.shared.othersInside()
    await Occupancy.shared.leave()
    #expect(!othersInside)
    #expect(!othersArrived)
}
