import AppKit
import Foundation
import SwiftUI
import Testing
import JustSnapCore
import JustSnapUI
@testable import JustSnapApp

extension ProviderApplicationTests {
    @Test(arguments: [0, 2, 5, 6])
    func recentMenuShowsAtMostFiveSavedRecords(count: Int) async throws {
        try await withFixture { fixture in
            let store = try SQLiteHistoryStore(databaseURL: fixture.root.appendingPathComponent("history.sqlite"))
            let titles = ["Oldest entry", "Meeting notes", "Release notes", "Travel plans", "Project summary", "Latest entry"]
            for title in titles.prefix(count) {
                let prepared = try await store.prepareOperation(
                    screenshot: ManagedScreenshot(path: fixture.root.appendingPathComponent("missing.png").path, sha256: "fixture"),
                    selection: ProviderSelection(providerID: "deepseek", modelID: "fixture-model"),
                    operation: .extractText)
                try await store.finish(operationID: prepared.operationID,
                    with: .succeeded(sourceMarkdown: title, translationMarkdown: nil))
            }
            try await fixture.withModel { model in
                let hosting = NSHostingView(rootView: model.menuView())
                hosting.appearance = NSAppearance(named: .aqua)
                hosting.frame = NSRect(x: 0, y: 0, width: 300, height: 600)
                let window = NSWindow(contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = hosting
                defer { window.contentView = nil; window.close() }
                window.setContentSize(hosting.fittingSize)
                let text = try renderedText(in: window)
                let visibleTitles: [String]
                switch count {
                case 0: visibleTitles = []
                case 2: visibleTitles = ["Meeting notes", "Oldest entry"]
                case 5: visibleTitles = ["Project summary", "Travel plans", "Release notes", "Meeting notes", "Oldest entry"]
                default: visibleTitles = ["Latest entry", "Project summary", "Travel plans", "Release notes", "Meeting notes"]
                }
                for title in titles {
                    #expect(text.contains(title) == visibleTitles.contains(title), "Unexpected menu visibility for \(title): \(text)")
                }
                #expect(text.contains("Provider") && text.contains("Settings"), "Footer must remain visible")
                #expect(model.historyRecords.count == count, "The menu limit must not truncate stored history")
            }
        }
    }

    @Test
    func applicationStartupOwnsRealWindowsAndReleasesPrimaryLock() async throws {
        try await withFixture { fixture in
            try await fixture.withApplication { application in
                let onboarding = try #require(NSApp.windows.first {
                    $0.isVisible && $0.contentViewController is NSHostingController<OnboardingContainerView>
                })
                #expect(onboarding.isVisible)
                let secondary = fixture.application()
                defer { secondary.stop() }
                #expect(try await secondary.start() == .secondary)
                #expect(fixture.shortcuts.activeRegistrations == 2)
                #expect(fixture.dependencyConstructions == 1)
                #expect(await application.prepareForTermination())
            }
            try await fixture.withApplication { _ in
                #expect(fixture.shortcuts.activeRegistrations == 2)
            }
        }
    }

    @Test
    func injectedUpdateEventsReachTheApplicationPresentation() async throws {
        try await withFixture { fixture in
            try await fixture.withModel { model in
                let updates = try #require(fixture.updates)
                #expect(await updates.configuration?.allowsAutomaticDownloads == false)
                let version = AvailableUpdateVersion(version: "2", displayVersion: "2.0")
                await updates.send(.available(version))
                #expect(model.updateState == .available(version))
                #expect(model.settings.updateState == .available(version))
            }
        }
    }

    // v1-core §12: General settings shows the running version in every state of an update.
    @Test(arguments: [
        UpdateLifecycleState.idle,
        .available(AvailableUpdateVersion(version: "2", displayVersion: "2.0")),
        .failed(.check, code: "updater_failed"),
    ])
    func generalSettingsShowsTheRunningVersion(state: UpdateLifecycleState) async throws {
        try await withFixture { fixture in
            try await fixture.withModel { _ in
                let hosting = NSHostingView(rootView: ManagementCenterView(
                    destination: .settings, records: [],
                    settings: GeneralSettingsSnapshot(updateState: state, appVersion: "7.8.9")
                ))
                hosting.appearance = NSAppearance(named: .aqua)
                hosting.frame = NSRect(x: 0, y: 0, width: 1080, height: 1100)
                let window = NSWindow(
                    contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false
                )
                window.isReleasedWhenClosed = false
                window.contentView = hosting
                defer { window.contentView = nil; window.close() }
                let text = try renderedText(in: window)
                #expect(text.contains("Current Version") && text.contains("7.8.9"), "\(text)")
            }
        }
    }

    // v1-core §12: the panel's Update button installs at once, without going through General settings.
    @Test
    func thePanelsUpdateButtonInstallsTheDownloadedUpdate() async throws {
        try await withFixture { fixture in
            try await fixture.withModel { model in
                let updates = try #require(fixture.updates)
                await updates.allowInstalls()
                await updates.send(.readyToInstall(AvailableUpdateVersion(version: "2", displayVersion: "2.0")))
                var panelCloses = 0
                model.onCloseMenuPanel = { panelCloses += 1 }
                var destinations: [ManagementCenterDestination] = []
                model.onNavigate = { destinations.append($0) }
                let hosting = NSHostingView(rootView: model.menuView())
                hosting.frame = NSRect(x: 0, y: 0, width: MenuBarPanelMetrics.width, height: 420)
                let window = NSWindow(
                    contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false
                )
                window.contentView = hosting
                window.orderFront(nil)
                defer { window.orderOut(nil) }
                pumpNativeEvents(window)

                try clickText("Update", in: window)
                try await eventually { await updates.installs > 0 }

                #expect(await updates.installs == 1)
                #expect(panelCloses == 1)
                #expect(destinations.isEmpty)
            }
        }
    }

    // v1-core §12: the panel is closed when an installation it started fails, so General settings says why.
    @Test
    func aFailedInstallationOpensGeneralSettings() async throws {
        try await withFixture { fixture in
            try await fixture.withModel { model in
                let updates = try #require(fixture.updates)
                var destinations: [ManagementCenterDestination] = []
                model.onNavigate = { destinations.append($0) }

                await updates.send(.failed(.check, code: "updater_failed"))
                #expect(destinations.isEmpty)

                // The updater refuses to start.
                await updates.send(.readyToInstall(AvailableUpdateVersion(version: "2", displayVersion: "2.0")))
                model.menuView().callbacks.onInstallUpdate()
                try await eventually { !destinations.isEmpty }
                #expect(destinations == [.settings])
                #expect(model.settings.updateState == .failed(.install, code: "install_start_failed"))

                // It started and failed later.
                await updates.send(.failed(.install, code: "updater_failed", message: "No permission"))
                #expect(destinations == [.settings, .settings])
            }
        }
    }

    // The app prepares to quit before it installs, and stays open when the installation fails. Windowless.
    @Test
    func theProviderPageFollowsChangesAfterAFailedInstallation() async throws {
        try await withFixture { fixture in
            fixture.permissionGranted = true
            try await saveStaleProviders(in: fixture, [.deepSeek])
            await fixture.http.listModels(["fixture-vision", "fixture-new"])
            try await fixture.withModel { model in
                let updates = try #require(fixture.updates)
                await updates.send(.readyToInstall(AvailableUpdateVersion(version: "2", displayVersion: "2.0")))
                model.menuView().callbacks.onInstallUpdate()
                try await eventually { model.updateState == .failed(.install, code: "install_start_failed") }

                // The list that opening the card refreshes.
                model.providerSettingsConfiguration().onOpenProviderCard(.deepSeek)
                try await eventually {
                    model.providerSnapshot.availableModelIDs == ["fixture-vision", "fixture-new"]
                        && model.providerSnapshot.refreshingProvider == nil
                }

                // v1-core failure mode 31: a capture makes the page read-only until it ends.
                await fixture.capture.allowSuspendedCapture()
                try fixture.shortcuts.fire()
                try await eventually { await fixture.capture.requests == 1 }
                try await eventually { model.providerSnapshot.blocksConfigurationChanges }
                await fixture.capture.release()
                try await eventually { !model.providerSnapshot.blocksConfigurationChanges }
            }
        }
    }

    @Test
    func launchAtLoginSwitchFollowsTheSystemRegistration() async throws {
        try await withFixture { fixture in
            try #require(UserDefaults(suiteName: fixture.suite)).set(false, forKey: "loginItemEnabled")
            fixture.login = FixtureLogin(status: .disabled)
            try await fixture.withModel { model in
                #expect(!model.settings.loginItemEnabled)
                model.managementCallbacks().onLoginItemChange(true)
                try await eventually { model.settings.loginItemEnabled }
                #expect(await fixture.login.status() == .enabled)
                model.managementCallbacks().onLoginItemChange(false)
                try await eventually { !model.settings.loginItemEnabled }
                #expect(await fixture.login.status() == .disabled)
            }
        }
    }

    @Test
    func permissionAndRetentionUseOnlyTheIsolatedPreferences() async throws {
        try await withFixture { fixture in
            let defaults = try #require(UserDefaults(suiteName: fixture.suite))
            defaults.set(true, forKey: "screenCapturePermissionRequested")
            defaults.set(7, forKey: "historyRetentionDays")
            try await fixture.withModel { model in
                #expect(model.permission == .unavailable)
                #expect(model.retention == .sevenDays)
                model.managementCallbacks().onRetentionChange(.sixtyDays)
                try await eventually { model.retention == .sixtyDays }
                #expect(defaults.integer(forKey: "historyRetentionDays") == 60)
            }
            try await fixture.withModel { model in
                #expect(model.retention == .sixtyDays)
            }
        }
    }

    @Test
    func terminationPreparationDoesNotUnregisterBeforeExitIsCommitted() async throws {
        try await withFixture { fixture in
            try await fixture.withModel { model in
                #expect(fixture.shortcuts.activeRegistrations == 2)
                #expect(await model.prepareForTermination())
                #expect(fixture.shortcuts.activeRegistrations == 2)
                model.stop()
                #expect(fixture.shortcuts.activeRegistrations == 0)
                model.stop()
                #expect(fixture.shortcuts.activeRegistrations == 0)
            }
        }
    }
}
