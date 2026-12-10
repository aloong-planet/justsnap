# Issue tracker: local files

Tickets in this repository are files; they go into no remote tracker.

## Conventions

- One directory per feature: `docs/.workings/<slug>/`
- A ticket is `docs/.workings/<slug>/issues/<NN>-<slug>.md`, numbered from `01` in dependency order (blockers first)
- **One ticket per file; never merge them into a single file**
- Dependencies go on a `Blocked by: NN, NN` line near the top; a ticket is unblocked once every listed ticket's changes are on the default branch
- Status goes on a `Status:` line near the top; a ticket an agent may take is `ready-for-agent`
- Discussion and additions are appended under a `## Comments` heading at the end of the file

## Specs are not here

**A spec is a conclusion and is maintained in `docs/specs/<slug>.md`**, not under `docs/.workings/`. `docs/.workings/` holds process only: tickets and the other working records. The layout and its reasons are in `docs/agents/docs-layout.md`.

## When a skill says "publish to the issue tracker"

Create a file under `docs/.workings/<slug>/issues/` (create the directory if it does not exist).

## When a skill says "fetch the relevant ticket"

Read the path it refers to. Usually the user gives the path or number directly.
