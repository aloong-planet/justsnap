# Architecture decision records

This directory records JustSnap's architecture decisions.

## Rules

- **What goes in an ADR**: a decision that is hard to reverse, would puzzle a future reader without its context, and came out of a real trade-off — all three. Architecture decisions, and the trade-offs behind product behavior, go here. Product behavior itself goes in the feature's spec, rules for people changing the code go in `AGENTS.md`, incidents go in a postmortem, and how code implements a decision goes in that code's comments.
- **Sections**: every entry has Context (the problem and its constraints, at most 3 sentences), Options (one numbered item per option, the chosen one in bold, at most 2 sentences each), Decision (the rule in force, in the active voice), Consequences (`Positive:`, `Negative:` and `Neutral:` items, at most 2 sentences each, every kind present) and Sources (pointers to evidence, and the key numbers with their conditions).
- **Never written in an entry**: how the rule came about; how it was verified or rolled out; one-off costs already paid; how code implements it, or interface details; how a measurement was taken; line numbers or lists of places; restatements of other ADRs, specs or skills; options about how to record the decision.
- **Length**: at most 5,000 characters per entry, title and status line excluded.
- **Status**: `Accepted (YYYY-MM-DD)` only, dated with the day the user confirmed the decision in force. A decision the user has not confirmed is not written. A direction whose evidence is not closed is accepted too, and each missing piece of evidence is a `Negative:` consequence.
- **Changes**: an entry states only the decision in force and is edited in place. A change to what it chose, rejected or accepted needs the user's confirmation first; the abandoned way becomes a rejected option with its reason. A new decision that makes a sentence of an entry's Decision untrue changes that entry; only a decision no entry covers opens a new one.
- **Retiring a number**: an entry merged into another, or withdrawn, is deleted; every reference to it points to the entry it merged into, or is removed; and its number is listed under Retired numbers. Numbers are never reused.

Entries written under earlier rules, `Proposed` ones included, keep their form until a change touches what they state.

Entries first written before the product was renamed to JustSnap keep its former name, VLMSnapper, until a change touches them.

| # | Decision | Status |
|---|---|---|
| [0001](0001-store-provider-api-keys-in-apple-keychain.md) | 使用 Apple Keychain 保存 Provider API Key | 已接受（2026-08-24） |
| [0002](0002-local-history-without-app-layer-encryption.md) | Keep local history without app-layer encryption | Accepted (2026-11-18) |
| [0003](0003-v1-interface-localization-boundary.md) | 固定 v1 界面本地化边界 | 已接受（2026-08-25） |
| [0004](0004-distribute-one-apple-silicon-package.md) | Distribute one Apple silicon package with its own Sparkle appcast | Accepted (2026-11-20) |
| [0005](0005-stable-direct-distribution-application-identity.md) | Fix the direct-distribution application identity | Accepted (2026-11-21) |
| [0006](0006-layer-user-screenshots-and-internal-history-storage.md) | Keep original images in Pictures and history data in the app container | Accepted (2026-11-18) |
| [0007](0007-direct-distribution-only-for-v1.md) | Distribute v1 only as Developer ID builds | Accepted (2026-08-25) |
| [0008](0008-preserve-failed-history-database-before-reset.md) | Never silently rebuild a failed history database | Accepted (2026-11-18) |
| [0009](0009-single-primary-instance-per-user.md) | Allow one primary application instance per user | Accepted (2026-08-25) |
| [0010](0010-freeze-display-frames-before-region-selection.md) | Freeze every display when a capture is triggered, then select | Accepted (2026-08-25) |
| [0011](0011-discover-deepseek-experimental-vision-model-per-account.md) | Discover DeepSeek vision models from the account's model list and disable their thinking | Accepted (2026-11-17) |
| [0012](0012-replace-provider-credential-without-rollback.md) | Provider 新凭据直接替换且不保留回退副本 | 已接受（2026-09-04） |
| [0013](0013-show-pending-overlay-before-freezing.md) | Show the pending overlay before freezing, letting the mouse through | Accepted (2026-12-11) |
| [0014](0014-snap-regions-from-window-list.md) | 吸附区域只取自屏幕窗口列表，不使用辅助功能接口 | 已接受（2026-10-28） |
| [0015](0015-show-results-inside-capture-overlay.md) | Show model results inside the capture overlay instead of a result window | Accepted (2026-12-11) |
| [0016](0016-file-application-tests-by-module.md) | File the application tests by module | Accepted (2026-11-10) |
| [0017](0017-allowlist-gemini-and-openai-models-with-built-in-thinking-settings.md) | Allowlist Gemini and OpenAI models with built-in thinking settings | Proposed |
| [0018](0018-merge-prs-without-executable-changes-once-ci-passes.md) | Merge PRs without executable changes once CI passes | Accepted (2026-11-17) |
| [0019](0019-show-paste-results-in-a-floating-result-box.md) | Show paste results in a floating result box | Proposed |
| [0020](0020-serve-releases-from-the-download-host.md) | Serve formal releases and the Sparkle appcast from the download host | Accepted (2026-11-21) |
| [0021](0021-keep-the-capture-module-independent.md) | Keep the capture module independent of the rest of the app | Accepted (2026-12-10) |
| [0022](0022-keep-annotations-out-of-model-input.md) | Keep annotations out of model input and history | Accepted (2026-12-11) |
| [0023](0023-give-development-builds-their-own-application-identity.md) | Give development builds their own application identity | Accepted (2026-12-13) |
| [0024](0024-sign-development-builds-with-the-apple-development-certificate.md) | Sign development builds with the Apple Development certificate | Accepted (2026-12-13) |
