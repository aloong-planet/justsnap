import AppKit
import Foundation
import Testing
import JustSnapCore
import JustSnapUI
@testable import JustSnapApp

// Capture admission needs the Screen Recording permission and nothing about the Provider (v1-core::REQ-005,
// v1-core Failure Modes items 1 and 2), and without a usable Provider and model the toolbar refuses the presses
// that would start a request (v1-core::REQ-013/AC-07). Not covered here: the tooltip and the accessibility
// hint the toolbar's blocked controls carry. The UI suite reads the tooltip text and where it sits; no test reads
// the accessibility hint, because there is no accessibility client in tests.
extension ProviderApplicationTests {
    /// How far the Provider is from usable when the capture starts.
    enum ProviderSetup: CaseIterable {
        case notConfigured
        case keyWithoutModel
        case ready
    }

    @Test(arguments: [ProviderSetup.notConfigured, .keyWithoutModel])
    func captureOpensWithoutAProviderAndExtractAndTranslateStartNothing(setup: ProviderSetup) async throws {
        try await withProviderSetup(setup, permissionGranted: true) { fixture, model in
            var onboardingRequests = 0
            model.onShowOnboarding = { onboardingRequests += 1 }
            let screen = try #require(NSScreen.main)

            let (_, toolbar) = try await completeSelection(fixture)
            #expect(onboardingRequests == 0)

            try await clickExtract(toolbar)
            try await clickTranslate(toolbar)
            #expect(resultBox() == nil)
            #expect(!model.isRunningResultRequest)
            #expect(await fixture.http.imageRequests.isEmpty)

            // The selection, Copy and the rest of the capture still work: the drag was (100, 200) to (300, 300).
            try click(toolbar, at: toolbarIconCenter(toolbar, fromEnd: 2))
            try await eventually { try mainScreenOverlay() == nil && captureToolbar() == nil }
            let png = try #require(fixture.clipboard.written.last)
            #expect(try pngPixelSize(png) == pixelSize(width: 200, height: 100, on: screen))
            #expect(onboardingRequests == 0)
        }
    }

    /// The menu panel's Capture button enters the same workflow as the shortcut (v1-core section 3).
    @Test(arguments: [ProviderSetup.notConfigured, .keyWithoutModel])
    func theMenuPanelsCaptureButtonOpensTheOverlayWithoutAProvider(setup: ProviderSetup) async throws {
        try await withProviderSetup(setup, permissionGranted: true) { _, model in
            var onboardingRequests = 0
            model.onShowOnboarding = { onboardingRequests += 1 }

            model.menuView().callbacks.onCapture()
            let overlay = try await frozenMainOverlay()
            #expect(onboardingRequests == 0)

            try pressEscape(overlay)
            try await eventually { !captureOverlayIsVisible() }
        }
    }

    @Test(arguments: ProviderSetup.allCases)
    func captureWithoutScreenRecordingPermissionBringsOnboardingForwardWhateverTheProvider(
        setup: ProviderSetup
    ) async throws {
        try await withProviderSetup(setup, permissionGranted: false) { fixture, model in
            var onboardingRequests = 0
            model.onShowOnboarding = { onboardingRequests += 1 }

            try fixture.shortcuts.fire()
            try await eventually { onboardingRequests == 1 }
            for _ in 0..<3 { await Task.yield() }

            #expect(onboardingRequests == 1)
            #expect(!captureOverlayIsVisible())
            #expect(await fixture.capture.requests == 0)
        }
    }

    /// A model with the given Provider state on the synthetic display, and image requests answered.
    @MainActor
    private func withProviderSetup(
        _ setup: ProviderSetup,
        permissionGranted: Bool,
        _ body: @MainActor (ApplicationFixture, JustSnapApplicationModel) async throws -> Void
    ) async throws {
        try await withFixture { fixture in
            fixture.permissionGranted = permissionGranted
            let display = try syntheticDisplay()
            await fixture.capture.provide(display)
            fixture.displayGeometries = [display.geometry]
            await fixture.http.allowImageRequests()
            try await fixture.withModel { model in
                switch setup {
                case .notConfigured:
                    #expect(model.providerReadiness == .missing)
                case .keyWithoutModel:
                    model.credentialEditor.edit("fixture-unselected-key")
                    #expect(model.credentialEditor.submit(for: .deepSeek, isReadOnly: false,
                        operation: model.providerSettingsConfiguration().onValidate))
                    try await eventually { model.providerReadiness == .pendingModel(.deepSeek) }
                case .ready:
                    try await makeCaptureReady(model, key: "fixture-ready-key")
                }
                try await body(fixture, model)
            }
        }
    }
}
