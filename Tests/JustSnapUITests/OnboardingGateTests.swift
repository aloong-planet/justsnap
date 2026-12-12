import JustSnapCapture
import JustSnapCore
import Testing
@testable import JustSnapUI

// What the onboarding window's readiness gate says (v1-core §2): only Screen Recording permission keeps Start Using
// disabled, and without a usable Provider and model the gate says what still works and what waits for it.
@Suite("Onboarding readiness gate", .serialized)
struct OnboardingGateTests {
    private static let ready = ProviderReadiness.ready(provider: .deepSeek, modelID: "deepseek-v4-flash-vision-exp")

    struct Row: Sendable, CustomTestStringConvertible {
        let language: EffectiveApplicationLanguage
        let permission: ScreenCapturePermissionReadiness
        let provider: ProviderReadiness
        let title: String
        let detail: String

        var testDescription: String { "\(language) \(permission) \(provider)" }
    }

    private static let rows: [Row] = [
        Row(language: .english, permission: .ready, provider: ready,
            title: "Ready to get started",
            detail: "You can now capture screenshots and extract or translate text using the current vision model."),
        Row(language: .english, permission: .ready, provider: .missing,
            title: "You can start capturing",
            detail: "You can capture, annotate, copy and save screenshots now. "
                + "After you configure a Provider and select a model, you can also extract and translate text."),
        Row(language: .english, permission: .ready, provider: .pendingModel(.gemini),
            title: "You can start capturing",
            detail: "You can capture, annotate, copy and save screenshots now. "
                + "After you configure a Provider and select a model, you can also extract and translate text."),
        Row(language: .english, permission: .notRequested, provider: ready,
            title: "Complete Screen Recording permission setup before starting.",
            detail: "JustSnap requests system permission only after you choose Configure. "
                + "Opening this page never triggers the prompt."),
        Row(language: .english, permission: .unavailable, provider: .missing,
            title: "Complete Screen Recording permission setup before starting.",
            detail: "Permission is unavailable or was turned off. Allow JustSnap to record the screen in System Settings. "
                + "After you configure a Provider and select a model, you can also extract and translate text."),
        Row(language: .english, permission: .restartRequired, provider: .pendingModel(.openAI),
            title: "Complete Screen Recording permission setup before starting.",
            detail: "Permission setup is complete. Restart JustSnap before capturing. "
                + "After you configure a Provider and select a model, you can also extract and translate text."),
        Row(language: .simplifiedChinese, permission: .ready, provider: .missing,
            title: "可以开始截图",
            detail: "现在可以截图、标注、复制和保存。 配置模型服务商并选择模型后，还可以提取文字和翻译。"),
        Row(language: .simplifiedChinese, permission: .unavailable, provider: .missing,
            title: "完成屏幕录制权限设置后才能开始使用。",
            detail: "权限尚未开放或已被关闭。请在系统设置中允许 JustSnap 使用屏幕录制。 配置模型服务商并选择模型后，还可以提取文字和翻译。"),
    ]

    @Test("the gate names what works now and what waits, whatever the Provider state", arguments: rows)
    func gateTexts(row: Row) {
        LocalizationTestCoordinator.withExclusiveAccess {
            JustSnapLocalization.configure(effectiveLanguage: row.language)
            let gate = OnboardingGate(
                snapshot: OnboardingSession(permission: row.permission, provider: row.provider).snapshot
            )

            #expect(gate.title == row.title)
            #expect(gate.detail == row.detail)
        }
    }
}
