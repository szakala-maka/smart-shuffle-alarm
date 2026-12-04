# Context Manifest

Last updated: 2026-12-04

This file tells humans and models how to read this workspace.

## Canonical memory rule

The canonical project memory lives in normal repository markdown files.
Tool-specific memory features may help execution, but they are not the sole source of truth.

If the repository also uses `AGENTS.md`, `CLAUDE.md`, or similar files, those files should point to this manifest and the canonical docs instead of duplicating long-lived memory.

## Language policy

- User-facing communication may follow the user's language.
- Canonical docs and file names should stay in the repository's chosen documentation language unless explicitly changed.
- If chat language and doc language differ, explain in the chat language without silently translating canonical docs.
- If the documentation language is unclear or mixed, confirm it once and record the decision here.

## Read first

This is a priority order for orientation, not a checklist.
Read only the files needed to understand and route the current work safely.
Do not preemptively read the full memory set.
For non-trivial work, briefly state which memory files will be read and which relevant files will not be read.

1. `project-memory/RECOVERY_NOTES.md` - Fast resume notes after interruption
2. `project-memory/HUMAN_BRIEF.md` - Summary for human decisions
3. `project-memory/CURRENT_STATE.md` - Current confirmed truth
4. `project-memory/ROADMAP.md` - Planned future work
5. `project-memory/DECISION_LOG.md` - Decisions and why they were made
6. `project-memory/RESEARCH_LOG.md` - Experiments, investigations, evidence, observations
7. `project-memory/HYPOTHESIS_LAB.md` - Unverified hypotheses and raw sparks
8. `project-memory/DOCS_GUIDE.md` - Rules for where to write information
9. `project-memory/GLOSSARY.md` - Project-specific terms

## Canonical sources

| Question | Trust this first |
| --- | --- |
| What is true now? | `project-memory/CURRENT_STATE.md` |
| What should happen next? | `project-memory/ROADMAP.md` and latest `project-memory/RECOVERY_NOTES.md` |
| Why was this choice made? | `project-memory/DECISION_LOG.md` |
| What evidence or experiment supports this? | `project-memory/RESEARCH_LOG.md` |
| What is speculative? | `project-memory/HYPOTHESIS_LAB.md` |
| What should a human read quickly? | `project-memory/HUMAN_BRIEF.md` |
| Where should new information be written? | `project-memory/DOCS_GUIDE.md` |

## Canonical locations

Memory root: `project-memory`

Canonical locations are relative to the project root, not this manifest's directory. Scripts use these mappings; omitted logical files default to the directory containing this manifest. Keep this manifest at its declared location.

| Logical file | Canonical location |
| --- | --- |
| `README.md` | `project-memory/README.md` |
| `CURRENT_STATE.md` | `project-memory/CURRENT_STATE.md` |
| `ROADMAP.md` | `project-memory/ROADMAP.md` |
| `DECISION_LOG.md` | `project-memory/DECISION_LOG.md` |
| `RESEARCH_LOG.md` | `project-memory/RESEARCH_LOG.md` |
| `HYPOTHESIS_LAB.md` | `project-memory/HYPOTHESIS_LAB.md` |
| `HUMAN_BRIEF.md` | `project-memory/HUMAN_BRIEF.md` |
| `RECOVERY_NOTES.md` | `project-memory/RECOVERY_NOTES.md` |
| `DOCS_GUIDE.md` | `project-memory/DOCS_GUIDE.md` |
| `CONTEXT_MANIFEST.md` | `project-memory/CONTEXT_MANIFEST.md` |
| `GLOSSARY.md` | `project-memory/GLOSSARY.md` |

## Conflict handling

If files disagree:

1. Prefer `project-memory/CURRENT_STATE.md` for current truth.
2. Prefer the latest relevant dated `project-memory/DECISION_LOG.md` entry for rationale.
3. Prefer the latest relevant dated `project-memory/RESEARCH_LOG.md` entry for evidence.
4. Treat `project-memory/ROADMAP.md` as intent, not proof.
5. Treat `project-memory/HYPOTHESIS_LAB.md` as unverified by default.
6. Treat `project-memory/RECOVERY_NOTES.md` as the resume pointer, not the full source of truth.
7. Report the conflict before merging claims.

## Ignore unless specifically requested

Use `.contextignore` when present. At minimum, ignore:

```text
.git/
.cache/
cache/
tmp/
.tmp/
__pycache__/
logs/
*.log
*.jsonl
node_modules/
dist/
build/
target/
private/
secrets/
.env
*.key
*.pem
```

## Privacy boundaries

Do not copy secrets, credentials, private source text, sensitive personal information, or restricted data into public/canonical docs.

If private material matters, summarize it and link to the private location only when appropriate.

## Update policy

Project memory is routed by responsibility.
Update only the canonical files whose responsibility changed.
Most sessions should update 1-3 files, not the whole memory set.

Before editing memory files, produce a short update plan listing the files to update, why they need updates, and relevant files that will not be touched.

Update this file when:

- the canonical file set changes
- the read order changes
- a new ignore pattern matters
- privacy boundaries change
- a project-specific source of truth is added

## Workspace profile

Profile: research

Change to `light`, `standard`, `research`, or `academic` as needed.

## Project-specific operating policies

project-memory is a skeleton.
Customize these policies to fit the project:

- Capture trigger strength: research (light, standard, research, or academic)
- Figure asset directory: figures/
- Incoming visual asset directory: figures/inbox/
- Review cadence:
- Archive policy:
- Tool-facing instructions:

Capture trigger meanings:

| Strength | Capture behavior |
| --- | --- |
| `light` | Record only explicit requests, session-end checkpoints, and major decisions. |
| `standard` | Record topic-boundary decisions, next actions, blockers, and direction changes. |
| `research` | Also record hypotheses, observations, failed attempts, and evidence changes. |
| `academic` | Also record literature, methods, figures, tables, visual assets, provenance, and publication-grade traceability. |

Use the lightest policy that preserves the project's real continuity needs.
