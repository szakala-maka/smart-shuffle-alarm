# smart-alarm-clock

This file is the entry point for the project memory workspace.

It should answer:

- what this project is
- who or what it is for
- how to use this workspace
- which files to read first

It should not carry the full current truth, full decision history, raw research log, or recovery checkpoints.

project-memory is not a checklist of files to update every time.
It is a routed memory system: update only the canonical files whose responsibility changed.
Most sessions update 1-3 files, not the whole memory set.

## Purpose

<!-- Write a concise description of the project, research area, product, writing task, or long-running work. -->

## Current orientation

For the current source of truth, read:

1. `project-memory/CONTEXT_MANIFEST.md`
2. `project-memory/RECOVERY_NOTES.md`
3. `project-memory/HUMAN_BRIEF.md`
4. `project-memory/CURRENT_STATE.md`

## Document map

| File | Role |
| --- | --- |
| `project-memory/README.md` | Entry point and workspace orientation |
| `project-memory/CURRENT_STATE.md` | Current confirmed truth |
| `project-memory/ROADMAP.md` | Planned future work |
| `project-memory/DECISION_LOG.md` | Decisions and why they were made |
| `project-memory/RESEARCH_LOG.md` | Experiments, investigations, evidence, observations |
| `project-memory/HYPOTHESIS_LAB.md` | Unverified hypotheses and raw sparks |
| `project-memory/HUMAN_BRIEF.md` | Summary for human decisions |
| `project-memory/RECOVERY_NOTES.md` | Fast resume notes after interruption |
| `project-memory/DOCS_GUIDE.md` | Rules for where to write information |
| `project-memory/CONTEXT_MANIFEST.md` | Read order, canonical sources, ignore rules |
| `project-memory/GLOSSARY.md` | Project-specific terms |

## How to resume work

1. Read the latest entry in `project-memory/RECOVERY_NOTES.md`.
2. Read `project-memory/HUMAN_BRIEF.md` for orientation.
3. Check `project-memory/CURRENT_STATE.md` before trusting old claims.
4. Use `project-memory/ROADMAP.md` for next planned work.
5. Use `project-memory/DECISION_LOG.md`, `project-memory/RESEARCH_LOG.md`, and `project-memory/HYPOTHESIS_LAB.md` when you need detail.

## Agent note

If this repository also uses `AGENTS.md`, `CLAUDE.md`, or similar tool-facing files, keep those files short and point them here.
The durable project memory belongs in the canonical docs, not in tool-specific notes.

## Privacy note

Do not store secrets, credentials, private source text, or sensitive personal data in canonical docs. Use `private/` for sensitive material and make sure it is ignored.
