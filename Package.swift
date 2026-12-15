// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "JustSnap",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS("14.4"),
    ],
    products: [
        .library(name: "JustSnapCore", targets: ["JustSnapCore"]),
        .library(name: "JustSnapSparkle", targets: ["JustSnapSparkle"]),
        .library(name: "JustSnapUI", targets: ["JustSnapUI"]),
        .library(
            name: "JustSnapReleaseSupport",
            targets: ["JustSnapReleaseSupport"]
        ),
        .executable(name: "JustSnapApp", targets: ["JustSnapApp"]),
        .executable(
            name: "JustSnapLiveProviderGate",
            targets: ["JustSnapLiveProviderGate"]
        ),
        .executable(
            name: "JustSnapSigningTool",
            targets: ["JustSnapSigningTool"]
        ),
        .executable(
            name: "JustSnapUIHarness",
            targets: ["JustSnapUIHarness"]
        ),
        .executable(
            name: "JustSnapSiteShots",
            targets: ["JustSnapSiteShots"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/sparkle-project/Sparkle",
            exact: "2.9.6"
        ),
    ],
    targets: [
        // The capture module (ADR-0021): everything in Capture/ depends only on Apple frameworks and
        // on itself, so another app can take the folder as a reference. Keep JustSnap modules out of it.
        .target(
            name: "JustSnapCapture",
            path: "Capture/Sources/JustSnapCapture",
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        ),
        .target(
            name: "JustSnapCaptureUI",
            dependencies: ["JustSnapCapture"],
            path: "Capture/Sources/JustSnapCaptureUI",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("QuartzCore"),
            ]
        ),
        .executableTarget(
            name: "JustSnapCaptureExample",
            dependencies: ["JustSnapCapture", "JustSnapCaptureUI"],
            path: "Capture/Example"
        ),
        // Test-only: shared by test targets (the keyboard trait of the ones that open windows, the PNG pixel
        // reader), never linked into the app.
        .target(
            name: "JustSnapCaptureTestSupport",
            path: "Capture/Tests/JustSnapCaptureTestSupport"
        ),
        .testTarget(
            name: "JustSnapCaptureTestSupportTests",
            dependencies: ["JustSnapCaptureTestSupport"],
            path: "Capture/Tests/JustSnapCaptureTestSupportTests"
        ),
        .testTarget(
            name: "JustSnapCaptureTests",
            dependencies: ["JustSnapCapture", "JustSnapCaptureTestSupport"],
            path: "Capture/Tests/JustSnapCaptureTests"
        ),
        .testTarget(
            name: "JustSnapCaptureUITests",
            dependencies: ["JustSnapCapture", "JustSnapCaptureTestSupport", "JustSnapCaptureUI"],
            path: "Capture/Tests/JustSnapCaptureUITests"
        ),
        .target(
            name: "JustSnapCore",
            dependencies: ["JustSnapCapture", "JustSnapHotKeyShim", "JustSnapProcessShim"],
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
                .linkedFramework("Security"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        ),
        .target(
            name: "JustSnapHotKeyShim",
            path: "Sources/JustSnapHotKeyShim",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("Carbon"),
            ]
        ),
        .target(
            name: "JustSnapProcessShim",
            path: "Sources/JustSnapProcessShim",
            publicHeadersPath: "include",
            linkerSettings: [.linkedLibrary("z")]
        ),
        .target(
            name: "JustSnapUI",
            dependencies: ["JustSnapCapture", "JustSnapCaptureUI", "JustSnapCore"],
            path: "JustSnap",
            sources: ["UI"],
            resources: [.process("Resources/Localization")]
        ),
        .target(
            name: "JustSnapSparkle",
            dependencies: [
                "JustSnapCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ]
        ),
        .target(
            name: "JustSnapReleaseSupport",
            linkerSettings: [.linkedFramework("Security")]
        ),
        .executableTarget(
            name: "JustSnapApp",
            dependencies: [
                "JustSnapCapture",
                "JustSnapCaptureUI",
                "JustSnapCore",
                "JustSnapSparkle",
                "JustSnapUI",
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-rpath",
                    "-Xlinker", "@executable_path/../Frameworks",
                ]),
            ]
        ),
        .executableTarget(
            name: "JustSnapAXFixture",
            dependencies: ["JustSnapCore", "JustSnapUI"],
            path: "Tests/AXFixture",
            exclude: ["Info.plist"]
        ),
        .executableTarget(
            name: "JustSnapUIHarness",
            dependencies: ["JustSnapCore", "JustSnapUI"]
        ),
        .executableTarget(
            name: "JustSnapSiteShots",
            dependencies: ["JustSnapCore", "JustSnapUI"]
        ),
        .executableTarget(
            name: "JustSnapLiveProviderGate",
            dependencies: ["JustSnapCore"],
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("ImageIO"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        ),
        .executableTarget(
            name: "JustSnapSigningTool",
            dependencies: ["JustSnapReleaseSupport"]
        ),
        .testTarget(
            name: "JustSnapAppTests",
            dependencies: ["JustSnapApp", "JustSnapCapture", "JustSnapCaptureTestSupport", "JustSnapCaptureUI", "JustSnapCore", "JustSnapUI"]
        ),
        .testTarget(
            name: "JustSnapCoreTests",
            dependencies: ["JustSnapCore"]
        ),
        .testTarget(
            name: "JustSnapUITests",
            dependencies: ["JustSnapCaptureTestSupport", "JustSnapCore", "JustSnapUI"]
        ),
        .testTarget(
            name: "JustSnapSparkleTests",
            dependencies: ["JustSnapCore", "JustSnapSparkle"]
        ),
        .testTarget(
            name: "JustSnapReleaseSupportTests",
            dependencies: ["JustSnapReleaseSupport"]
        ),
    ],
    swiftLanguageModes: [.v6]
)

// macOS gives an app the windows, controls and behaviour of the SDK version its executable records. Swift Build, SwiftPM's
// default since Xcode 27, links without naming the SDK to clang, which then records the deployment target instead
// (swiftlang/swift-driver#2240), so the link names it here. `swift` is started through xcrun, which sets SDKROOT.
// Scripts/verify-macos-app.sh checks the packaged app. The capture module's example is left out, because that module passes
// no unsafe flags (ADR-0021).
if let sdk = Context.environment["SDKROOT"] {
    for target in package.targets where target.type == .executable && target.path?.hasPrefix("Capture/") != true {
        target.linkerSettings = (target.linkerSettings ?? []) + [
            .unsafeFlags(["-Xclang-linker", "-isysroot", "-Xclang-linker", sdk]),
        ]
    }
}
