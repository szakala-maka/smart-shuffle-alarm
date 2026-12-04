# Current State

## Integrated source state - 2026-12-04

- Goal and source requirements: `docs/REQUIREMENTS.md`; phase tracker: `docs/PROGRESS.md`. Public repository https://github.com/szakala-maka/smart-shuffle-alarm, draft PR16, branch `feature/native-alarm-foundation`; no release yet.
- Flutter3.50.1 / Dart3.14 / JDK17 / SDK36. Source and active compiler caches stay on SSD. SDK/AVDs now use HDD through preserved C: junctions; primary emulator5554 booted,5556 remains owned elsewhere.
- **Unit/integration-tested:** exact-source quality CI47356556813 at706f64c passed142 tests, including online/cache and iOS-signal fixes. Local memory-contended full run failed; scoped backend72/presentation16 passed. See RESEARCH_LOG for commands.
- **Emulator-tested API36:** latest DP-capable x64 APK passed28 native acceptance checks, including permission flows, foreground/background, real force-stop suppression, process-kill delivery, snooze/second activation, disabled one-shot retention, dismiss and fallback. No physical-device claim.
- **Unit-tested:** native JVM55 tests passed after public-API compile fixes, covering selection, timeline, revision guards, storage migration and locked audio policy. Latest x64 debug APK and28-check device acceptance passed; earlier system ANR attempts remain recorded failures. Production device importer passed MP3/M4A/AAC/WAV plus joined private-WAV native ring/dismiss/history and CRUD/deleted fallback.
- Native publication uses optimistic `nativeRevision`/`expectedRevision`; conflicts replay/replan with bounded retry. Late fallback records actual audio without another activation, and retained native state protects newer choices. Regression evidence is in RESEARCH_LOG.
- **Emulator-tested:** source706f64c API26 passes26 and API36 passes42 including genuine before-first-unlock fallback and next-activation CE playback after unlock. Inspected locked/unlocked dumps and temporary-credential cleanup. iOS AlarmKit/notification source exists; hosted ARM job cancelled before execution, now retrying standard Intel runner. Swift compile/native tests and physical delivery remain unverified.
- All six shuffle modes/frequencies and finite programs are implemented. Native capability supportsExactShuffleFrequencies is false; exhausted programs hold a local chain. Native events and confirmed history remain separate from projected plans.
- **Emulator integration-tested API36:** live Commons licensed download, mobile codec validation, real local cache/hash/attribution, HTTP closed before native cached-file ring, protection, actual history and played exclusion passed98s. A real compressed-response defect was fixed with bounded gzip handling and focused regressions. See RESEARCH_LOG for failed attempts and scope; iOS online codec support remains unverified.
- PR16 remote706f64c has four passing gates (quality142, Android, API26 and API36) and an infrastructure-cancelled iOS job. Current local HTTP fix/opt-in device test and macos-26-intel retry require fresh CI. All author identities remain user/neutral; no release exists. Main protection and all required checks remain intact.

Last updated: 2026-12-04

This file records what should be treated as true right now.

Do not store raw brainstorming here. Do not promote hypotheses here without evidence, a decision, or an explicit user instruction.

## Project status

- Status: <!-- idea | exploration | active | paused | shipped | archived -->
- Primary goal:
- Current owner / responsible person:
- Current audience / users:

## Stable facts

Use this section for things supported by evidence and safe to treat as current truth.

| ID | Statement | Confidence | Source | Revisit when | Last checked |
| --- | --- | --- | --- | --- | --- |
| CST-001 | <!-- stable fact --> | <!-- high/medium --> | <!-- RESEARCH_LOG.md, DECISION_LOG.md, cited source, or explicit user instruction --> | <!-- condition --> | 2026-12-04 |

## Active operating decisions

Use this section for workflow rules or currently adopted operating assumptions.

| ID | Operating decision | Why it is active now | Source | Revisit when | Last checked |
| --- | --- | --- | --- | --- | --- |
| OP-001 | <!-- current operating rule --> |  | <!-- usually DECISION_LOG.md --> |  | 2026-12-04 |

## Current context

Use this section for current priority, major blocker, and near-term direction.
These items are shorter-lived and should be reviewed regularly.

| Area | Current value | Source | Revisit when | Last checked |
| --- | --- | --- | --- | --- |
| Current priority |  | `ROADMAP.md` / `RECOVERY_NOTES.md` / `DECISION_LOG.md` |  | 2026-12-04 |
| Main blocker |  |  |  | 2026-12-04 |
| Next decision |  |  |  | 2026-12-04 |

## Current constraints

| ID | Constraint | Why it matters | Source | Last checked |
| --- | --- | --- | --- | --- |
| CON-001 |  |  |  | 2026-12-04 |

## Current non-goals

| ID | Non-goal | Reason | Revisit when |
| --- | --- | --- | --- |
| NGO-001 |  |  |  |

## Current risks

| ID | Risk | Impact | Current handling | Owner |
| --- | --- | --- | --- | --- |
| RSK-001 |  |  |  |  |

## Retired or no-longer-true claims

Use this section to prevent old context from misleading future work.

| ID | Old claim | Retired on | Why retired | Replacement truth |
| --- | --- | --- | --- | --- |
| RET-001 |  | 2026-12-04 |  |  |

## Open questions that affect truth

These are not yet true or false. Do not treat them as current state.

| ID | Question | Needed evidence or decision | Related file |
| --- | --- | --- | --- |
| Q-001 |  |  |  |
