import Foundation
import Testing
@testable import JustSnapCore

@Suite("Application language")
struct ApplicationLanguageTests {
    @Test("System strategy scans the full preference list")
    func systemStrategyScansFullPreferenceList() {
        let resolver = ApplicationLanguageResolver()

        #expect(
            resolver.resolve(
                preference: .system,
                preferredLanguages: ["fr-FR", "en-GB", "zh-Hans-CN"]
            ) == .english
        )
        #expect(
            resolver.resolve(
                preference: .system,
                preferredLanguages: ["zh-Hant-TW", "zh-Hans-CN", "en-US"]
            ) == .simplifiedChinese
        )
    }

    // ADR-0003: when no listed system language is supported, the interface falls back to English.
    @Test(
        "System strategy falls back to English when no listed language is supported",
        arguments: [["fr-FR", "zh-Hant-TW"], []]
    )
    func systemStrategyFallsBackToEnglish(preferredLanguages: [String]) {
        #expect(
            ApplicationLanguageResolver().resolve(
                preference: .system,
                preferredLanguages: preferredLanguages
            ) == .english
        )
    }

    @Test("Manual strategy remains independent from region and system order")
    func manualStrategyWins() {
        let resolver = ApplicationLanguageResolver()

        #expect(
            resolver.resolve(
                preference: .english,
                preferredLanguages: ["zh-Hans-CN"]
            ) == .english
        )
        #expect(
            resolver.resolve(
                preference: .simplifiedChinese,
                preferredLanguages: ["en-US"]
            ) == .simplifiedChinese
        )
    }

    @Test("Preference store preserves the system strategy")
    func preferenceStorePreservesSystemStrategy() async throws {
        let suiteName = "JustSnap.LanguageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsApplicationLanguageStore(defaults: defaults)

        #expect(await store.load() == .system)
        await store.save(.english)
        #expect(await store.load() == .english)
        await store.save(.system)
        #expect(await store.load() == .system)
    }
}
