# Current State

## Integrated source state — 2026-12-04

- Goal: production-oriented Flutter Android/iOS Smart Shuffle Alarm; source requirements in `docs/REQUIREMENTS.md`; phase/task/verification tracker in `docs/PROGRESS.md`.
- Public repository: https://github.com/szakala-maka/smart-shuffle-alarm. Initial main quality CI run47317773052 succeeded at bootstrap SHA28f7c13. Draft PR https://github.com/szakala-maka/smart-shuffle-alarm/pull/16 holds integrated work; no release exists yet.
- Flutter 3.50.1 stable / Dart 3.14.0; committed lockfile. Windows with Android SDK36 and JDK17, no local Xcode.
- Pure Dart domain implements all six modes/frequencies, recurrence/DST/timezones, inheritance, 14 occurrences and separate projected/confirmed state. Android consumes a persisted 256-choice selection program; daily mode includes366 civil dates. Finite exhaustion holds a local chain; unlimited parity is not claimed.
- Module handoff test results: domain51, application22, online34 passed separately. Initial combined SQLite/domain/template suite48 passed before later changes. Root integration adds five cache tests and device codec/CRUD tests; those and14 widget flows remain runtime-unverified after disk exhaustion. Evidence is in RESEARCH_LOG and docs/PROGRESS.md.
- Source exists for Android native exact AlarmManager/playback/reconciliation/actions, iOS26+ AlarmKit plus15-25 notification fallback, Drift/event/outbox services, Riverpod alarm/library/settings/history UI, imports/preview, and opt-in online discovery/download cache. Native compilation/ring behavior and visual layout remain unverified.
- Root connected cache protection/actual playback to the OS publication boundary with a shared mutation gate, safe generated-orphan sweep and actual fallback sound identity. Discover sounds is wired into the main app. Full Dart analysis is clean and formatting checked59 files with zero changes.
- All seven delegated tasks finished. No child is running. Local first Android build failed on UI source then being edited; compile errors were fixed, but no successful local APK build is claimed. macOS CI was queued at the last check.
- Local free disk fell to124MB and recovered to about240MB after exact task-temp cleanup; full widget/cache tests stopped rather than passed. Shared caches/AVDs and other processes were preserved. Heavy checks are configured in CI for API26/API36 and iOSSDK26+.
- Main protection requires PRs, quality/native/device checks and linear history. Fifteen feature issues/four milestones exist; T3 tracker issue-link attempts failed because the tracker integration is unavailable. PR16 linked successfully.
- Original staged README and icon retained. New feature branch `feature/native-alarm-foundation` holds subsequent work. No signing credentials stored or requested; unsigned builds are the default.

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
