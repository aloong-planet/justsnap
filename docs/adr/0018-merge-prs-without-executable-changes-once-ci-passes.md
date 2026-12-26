# ADR-0018: Merge PRs without approval once their checks pass

- Status: Accepted (2026-12-26)

## Context

A PR that waits for the user's explicit approval costs a round trip even when its checks have passed and nothing in it needs the user's judgment. Files that change how agents work in this repository direct every later change, so the user wants to read those first. The PR workflow of this repository can be disabled on GitHub, and then a PR has only its local checks.

## Options

1. **Merge every PR without approval once its checks pass, code changes included, unless it touches `AGENTS.md` or `CLAUDE.md`**
2. Merge without approval only a PR that changes no executable content — rejected by the user on 2026-12-26 (reason not recorded).
3. Keep waiting for approval on every PR — rejected by the user on 2026-11-17 (reason not recorded).
4. Merge PRs without approval even when they touch `AGENTS.md` or `CLAUDE.md` — rejected by the user on 2026-11-17: those files direct every agent working here, so the user reads them before they land.
5. Also hold PRs that touch `docs/specs/`, `docs/adr/` or `docs/prototypes/` — offered and not chosen by the user on 2026-11-17 (reason not recorded).

## Decision

We adopt **option 1**: the project enables `auto-merge` in `capabilities.toml`, whose conditions are those of the implement skill's delivery rules, and `AGENTS.md` keeps every PR that touches `AGENTS.md` or `CLAUDE.md` waiting for the user's approval. While no PR workflow runs on GitHub, the checks are the local ones those rules require.

## Consequences

- Positive: PRs land as soon as their checks pass, without waiting for the user.
- Negative: a code defect the checks do not catch reaches `main` without the user seeing the change, and is found only in use or by the regression run before a release. Merging does not publish a release, and a revert removes the defect from `main`.
- Negative: a wrong statement in a spec, ADR or prototype reaches `main` without the user reading it, and is caught only by a later documentation regression or a reader.
- Negative: while the PR workflow is disabled, no independent machine repeats the local checks before a merge.
- Neutral: installing the development app and publishing a release keep their own rules, which a merge does not satisfy.

## Sources

- The user's decisions of 2026-11-17 and 2026-12-26.
