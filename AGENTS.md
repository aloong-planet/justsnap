## Agent skills

### Issue tracker

Tickets are local files in this repository. See `docs/agents/issue-tracker.md`.

### Documentation layout

This repository uses a single-context documentation layout. See `docs/agents/docs-layout.md`.

### Project capabilities

@capabilities.toml

## PRs and merging

- Show a PR that changes `AGENTS.md` or `CLAUDE.md` to the user before it merges.

## Localization

The decisions in this section and their reasons are in ADR-0003.

- The UI languages are Simplified Chinese (the source language) and English; the product UI does not promise RTL mirroring, but result content must render bidirectional text correctly. Runtime values, log fields and persisted enums use language-independent English identifiers.
- The language preference uses the stable values `system`, `zh-Hans` and `en`; the actual language is resolved before the first frame, and the result of resolving "follow the system" is not persisted.
- Date, time and number formats must follow the user's region settings, independently of the UI language.

## Working language

- Source code, code comments, test names, built-in model prompts and commit messages must all be in English.
- Product UI text must come from the localization dictionaries; do not use the repository's working language in place of the product language.
- Project design, requirement and ADR documents may be in Chinese.

## Tests and regression checks

- Run `bash Scripts/test-local-regression.sh --desktop` before every release.
- Locally, run only the tests a change touches; the full suite runs in the `--desktop` regression before a release; do not rely on GitHub CI results.
- Release gates must run on this Mac and must not depend on GitHub's runners; while `capabilities.toml` still names a GitHub workflow, change it to the local command before releasing.
- In a `@MainActor` test, a negative read after a button press must come after the button action's task has run (docs/postmortems/result-box-test-reads.md).
- When a `@MainActor` test reads the key window after suspending, the tests that take the key window must be under the same serialized suite as it, or both suites must carry `.keyboardExclusive` (defined in `Capture/Tests/JustSnapCaptureTestSupport`); when the two are in different test targets, only `.keyboardExclusive` may be used (docs/postmortems/result-box-test-reads.md, ADR-0021).
- A native window test's geometric assumptions must not depend on this Mac's screen size; the CI display is 1024×768 (docs/postmortems/result-box-test-reads.md).
- Do not use this computer or lock the screen while native window tests run (docs/postmortems/result-box-test-reads.md).
- Tests run by `swift test` must not open real menus, a pop-up button's menu included; a test that has to open a real menu goes only into a separate process that exits within a time limit (docs/postmortems/native-test-menu-keyboard-focus.md).
- A test command run on this Mac that opens windows, or that cannot be shown not to, must have a hard timeout that ends the test process (docs/postmortems/native-test-menu-keyboard-focus.md).

## Local installs and the release app

- The user has authorized this: after every code change to this project is done and its checks, the package build and the signing checks pass, update and launch the locally built app without waiting for another install instruction. Since development builds have their own identity (ADR-0023), that app is the development build, `/Applications/JustSnap Dev.app`.
- Never install over, quit, replace or modify `/Applications/JustSnap.app`: it is the user's release install.
- Install over the existing development app without backing up the old one; do not delete or reset its history, settings (except the launch-at-login preference the next item turns off), screenshots, Keychain credentials or system permissions, and do not clean up existing backups.
- After installing the development app and before launching it, run `defaults write com.loong.justsnap.dev loginItemEnabled -bool false`, so it does not start at login beside the release app; with the preference off, the app removes its login item at launch. If the command fails, do not launch the app, and say so.
- If any of those checks, the package build or the install fails, stop installing and say so; if a normal quit meets an unsaved-content confirmation, do not force-kill the process or automatically discard the content.
- A local install is not authorization to commit, push, merge or release, and does not replace hands-on acceptance on a real machine.
