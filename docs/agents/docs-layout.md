# Documentation layout

Where this repository's documents live, which of them can be relied on, and which cannot.

## Conclusions and process are different things

**Conclusions** answer "what is right now" and any skill may rely on them:

| Location | Question it answers | Maintained by |
|---|---|---|
| `docs/CONTEXT.md` | What each term means exactly, and which synonyms to avoid | `/domain-modeling` |
| `docs/adr/` | Why something was decided, and what was rejected | `/domain-modeling` |
| `docs/specs/<slug>.md` | A feature's current behaviour, its settled boundaries, and what it explicitly does not do | `/to-spec` |
| `docs/prototypes/` | Design references for interfaces and state models | `/prototype` |
| `docs/postmortems/` | The causal chain of an incident | `/implement` |
| `docs/ops/` | This project's operations manuals (the actual values for signing, packaging, releasing) | this project |

**Process** answers "how was it done at the time":

| Location | Contents |
|---|---|
| `docs/.workings/<slug>/` | Local tickets, requirement alignment records, feature checklists, the delivery note of each delivery |

**`docs/.workings/` is not in the repository (the repository's `.gitignore` ignores the whole directory). Its contents are kept, not deleted, but no skill may treat them as a reliable source.** Which checkout to write them in when working in a worktree is set by the global instructions' section on storing working records. Read them only to answer "why was this done this way at the time", never to infer the current state. Where they conflict with a conclusion document, the conclusion document wins, **and the working records need not be corrected**: they are meant to stay as they were. It is a hidden directory: it takes no part in publishing documents and is not matched by globs such as `docs/**/*.md`.

## Read these first

Before changing code or proposing a plan, read:

- The table of contents of `docs/CONTEXT.md`, then single entries for the terms you use (how to read it is in the global instructions' section on reading the project glossary); if `docs/CONTEXT-MAP.md` exists, use it to find the `CONTEXT.md` of the context the topic belongs to (format and inference rules are in `/domain-modeling`'s `CONTEXT-FORMAT.md`)
- The ADRs in `docs/adr/` that concern the area being changed; in a multi-context repository, also the `docs/adr/` under that context's directory

**If these files do not exist, carry on silently.** Do not point out that they are missing or suggest creating them early: `/domain-modeling` creates them when a term or decision is actually settled.

## Use the glossary's words

Wherever an output names a domain concept (issue titles, plans, hypotheses, test names), **it must use the word defined in `CONTEXT.md`**, not drift to a synonym its `_Avoid_` list names.

A concept you need that is missing from the glossary is a signal: either you are inventing a way of speaking this project does not use (reconsider), or an entry is really missing (note it and hand it to `/domain-modeling`).

## Name any conflict with an existing ADR

If an output contradicts an ADR, **it must say so by name, never override it silently**:

> _Contradicts ADR-0007 (event-sourced orders), but worth reopening because…_
