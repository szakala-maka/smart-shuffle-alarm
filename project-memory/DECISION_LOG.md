# Decision Log

## 2026-12-04 - Target the released API37 major with retained compatibility gates

- Context: original specification requires the latest stable Android target. The initial36 target was validated on installed tooling, but a final source audit found the official Android17/API37 release announcement dated16June2026. SDK setup explicitly uses compileSdk/targetSdk37; stable SDK inventory includes platform37.0.
- Decision: compile/target37 with min26 retained, use exact SDK package37.0 for the latest-major emulator, preserve26/36 regression jobs, and require API37 before merge/release. Flutter/AGP/Kotlin pins remain unchanged.
- Alternatives: retaining36 would miss the requirement; selecting prerelease SDKs would add unsupported risk. Integer37 follows official target guidance; minor37.x package suffixes do not change targetSdk major.
- Risks/validation: Android17 background audio may fail silently; exact permission plus USAGE_ALARM/FGS is documented exempt, and acceptance captures per-phase hardening diagnostics. Local compile/JVM55 pass; actual API37 delivery/Direct Boot remains pending CI. Revisit on failed37 acceptance or a later stable major. Sources and executed commands live in RESEARCH_LOG.

This file records meaningful decisions and their rationale.

Use it when future readers may ask:

- why did we choose this?
- what alternatives were considered?
- what changed our mind?
- when should we revisit this?

Newest entries can go at the top or bottom, but stay consistent.

## Entry template

```md
## DEC-YYYY-MM-DD-001 - Short title

- date:
- decision:
- status: active | superseded | reversed | experimental
- context:
- alternatives considered:
- rationale:
- evidence:
- risks / tradeoffs:
- expected impact:
- human_brief_update: yes | no
- human_brief_reason:
- revisit when:
- related files:
```

## DEC-2026-12-04-001 - Initial memory structure

- date: 2026-12-04
- decision: Use separated continuity documents instead of relying on chat history or a single README.
- status: active
- context: Long-running work needs to survive chat loss, model migration, and interrupted research sessions.
- alternatives considered:
  - keep everything in chat history
  - keep everything in README
  - keep informal notes only
- rationale: Separating current truth, plans, decisions, evidence, hypotheses, human summaries, and recovery notes reduces context drift.
- evidence: This workspace was initialized from a continuity memory template.
- risks / tradeoffs: More files require clearer routing rules.
- expected impact: Easier recovery and safer handoff between humans and models.
- human_brief_update: yes
- human_brief_reason: The project structure and decision surface changed for any human joining the workspace.
- revisit when: The file set feels too heavy, duplicated, or underused.
- related files:
  - `DOCS_GUIDE.md`
  - `CONTEXT_MANIFEST.md`
