# ADR-0021: Keep the capture module independent of the rest of the app

- Status: Accepted (2026-12-10)

## Context

Another macOS app should be able to add region capture at the lowest cost by taking JustSnap's capture as a reference or a copy, not by importing it as a dependency. The capture lifecycle has to run beside JustSnap's own state (the lease, workspace, toolbar and result box) without knowing about it. A boundary that only documentation keeps erodes without anyone noticing.

## Options

1. **One top-level `Capture/` folder of the root package that holds the module's sources, tests, porting guide and an example, in two targets that depend only on Apple frameworks: an engine without AppKit and an AppKit target with the overlay, the system adapters and the capture flow**
2. The engine only, or the engine and the overlay — rejected: a porter would have to rewrite the capture lifecycle with its races, the hardest part to get right.
3. A nested Swift package with its own manifest — rejected: its tests leave the root `swift test` gate, and it invites importing, which is not the goal.
4. Module sources and tests in the usual `Sources/` and `Tests/` folders — rejected: a porter has to collect several folders.
5. One capture target — rejected: Core would link AppKit code it never uses.
6. The independence kept by documentation only — rejected: nothing would fail when a capture file imports the app.

## Decision

We adopt **option 1**. Nothing in `Capture/` imports another JustSnap module, and the host app joins a capture only through the hooks of the capture flow. Text the user sees, the toolbar, what a selection is used for, onboarding and alerts stay in the host. The local gate checks that every target imports only the modules it declares, and that no target in `Capture/` declares a dependency outside it, links anything but a framework of the macOS SDK, or passes unsafe flags. Test suites of different test targets that take the keyboard share the `.keyboardExclusive` trait from `Capture/Tests`, because a suite of another test target cannot be their parent.

## Consequences

- Positive: a porter copies one folder and changes the import lines; the example program is compiled on every build, so the integration it shows cannot rot unnoticed.
- Positive: the module importing or declaring anything of the app, a package product, a library or a framework outside the SDK in the manifest fails the local gate, not a review.
- Negative: the flow's hooks are shaped by what JustSnap needs (`canCommit`, `onCommitted`); another host gets them whether it needs them or not.
- Negative: the gate reads the manifest, not the sources: a framework outside the SDK that a source file imports from a default search directory such as `/Library/Frameworks` without linking it in the manifest, or a binary target inside `Capture/`, passes it, and only a review catches either.
- Negative: `.keyboardExclusive` only works for suites that carry it; a new keyboard-taking suite without it can flake again, and nothing reports the omission.
- Neutral: the module keeps the `JustSnap` target prefix; a porter renames the targets.

## Sources

- The user's goal of 2026-12-10 and delegation of 2026-11-25 to decide; the choice was made under that delegation.
- `Capture/README.md` for what the module holds and what it leaves to the host.
- `docs/postmortems/result-box-test-reads.md` for why keyboard-taking tests must not overlap.
