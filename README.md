# JustSnap

JustSnap (随译 in its Simplified Chinese interface) is a native macOS menu bar app that sends a screenshot straight to an online vision model to extract its text or translate it. There is no separate OCR step: you select an area of the screen, choose **Extract Text** or **Translate**, and the result streams into a result box on screen.

Website: <https://justsnap.aloongplanet.com/>

## Features

- **Capture**: press the shortcut (`⌥⇧S` by default) or the menu bar button. The screen freezes and the window, menu bar item, Dock or display under the pointer is offered as the selection: click to take it, or drag your own rectangle.
- **Annotate**: mark up the selection before you copy or save it with a rectangle, ellipse, arrow, line, pen, mosaic, blur, text or a numbered badge, in a colour and stroke width you choose, with undo and redo. Text extraction and translation always use the capture without your marks.
- **Extract Text**: the model returns the text in the selection as Markdown.
- **Translate**: the model reads the screenshot and returns the original text with its translation, side by side.
- **Paste**: translate text on the clipboard, or extract or translate an image on the clipboard (`⌥⇧V` by default).
- **History**: every capture you extract or translate, and every paste, is kept with its result, so you can view it, copy it or run it again. Records older than the retention period (30 days by default) are deleted, except pinned ones.
- **Providers**: OpenAI, Gemini and DeepSeek, using your own API key.
- **Interface languages**: Simplified Chinese and English.
- Updates in the app (Sparkle) and launch at login.

## Requirements

- macOS 14.4 or later on Apple silicon.
- The Screen Recording permission.
- An API key for OpenAI, Gemini or DeepSeek, for Extract Text, Translate and Paste. Capture, annotation, Copy and Save work without one.

## Install

Download `JustSnap-<version>-mac-arm64.dmg` from the [latest release](https://github.com/aloong-planet/justsnap/releases/latest), open it and drag JustSnap to Applications. The app is notarized by Apple. It lives in the menu bar and does not appear in the Dock or `⌘Tab`.

On first launch, a setup window walks you through the Screen Recording permission and a Provider with its API key and model, and explains what is sent and what is stored. Only the permission is needed to start capturing; Extract Text, Translate and Paste wait until a Provider and model are set. Granting Screen Recording asks you to restart JustSnap.

## Privacy

- Screenshots and pasted content are sent only to the Provider you have chosen, and only when you choose an action. They do not pass through any JustSnap server.
- API keys are kept in the macOS Keychain.
- Screenshots and history are stored on your Mac.

## Build from source

You need Xcode with Swift 6.2 or later. The project is a Swift package.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build
```

To build a development app and DMG (signed with your Apple Development certificate, or ad-hoc without one; not notarized), run:

```bash
Scripts/build-development-dmgs.sh
```

The output goes to `release/<version>-development/`. The development app is called JustSnap Dev and has its own identity, so it installs beside a release JustSnap without touching it. Release builds, signing and publishing are described in [docs/ops/macos-signing.md](docs/ops/macos-signing.md).

### Tests

```bash
swift test --filter <suite>                     # the suites your change touches
bash Scripts/test-local-regression.sh --desktop # full local regression, run before a release
```

Some tests open real windows. Run any test command that may open windows under a hard time limit that ends the test process, and do not use the Mac or lock the screen while it runs. [AGENTS.md](AGENTS.md) lists the testing rules.

## Documentation

- [docs/specs/](docs/specs/README.md): product specifications, the source of truth for behavior.
- [docs/adr/](docs/adr/README.md): architecture decisions.
- [docs/CONTEXT.md](docs/CONTEXT.md): the project glossary.
- [docs/ops/](docs/ops/): release, signing, Provider regression and website asset runbooks.
- [docs/postmortems/](docs/postmortems/): incident write-ups.
