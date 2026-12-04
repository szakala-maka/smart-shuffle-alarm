# Current State

## Integrated source state - 2026-12-04

- Requirements: `docs/REQUIREMENTS.md`; phase/evidence audit: `docs/PROGRESS.md` and `docs/ACCEPTANCE.md`. Public repository https://github.com/szakala-maka/smart-shuffle-alarm, ready PR16 (manual merge), branch `feature/native-alarm-foundation`, published07155f1. No tag or release exists; main remains unchanged until required gates pass.
- Flutter3.50.1 / Dart3.14 / JDK17. Android compile/target37 builds locally and in CI using stable SDK37.0/build-tools37; min26 retained. Full API37 runtime acceptance remains pending after correcting a false failure on documented alarm-exemption diagnostics. Source and active compiler caches stay on SSD. SDK/AVDs use HDD through preserved C: junctions. Normal target37 production app restored/visually verified on shared API36 emulator5554;5556 belongs elsewhere. No delegates running.
- **Unit/integration-tested:** inspected current41c801b quality47364544191 report144 passes/zero skips. Full online43 and local presentation16 flows pass. macOS41c801b host-test step completed success in233s after the finite120s UI-flow adjustment; completed logs confirm144 host tests.
- **Unit-tested:** native JVM55 tests passed (selection20, timeline11, revision7, storage15, locked-audio policy2). Native application/test sources remain unchanged by the latest Dart transport and harness commits.
- **Emulator-tested API26/36:** inspected current41c801b CI47364544165 reports26/26 and42/42, zero pending/cleanup errors. They substantiate permission flows, foreground/background, process-death delivery, force-stop suppression, actual snooze/second activation, disabled one-shot retention, dismiss, fallback and reboot. API36 proves generated fallback while RUNNING_LOCKED, next-activation CE playback after RUNNING_UNLOCKED, and temporary-credential cleanup. All former41c801b quality/Android/iOS/API26/API36 gates pass. At f232319 five checks pass; API37 stopped on a false-positive alarm exemption diagnostic. The corrected parser needs a fresh full runtime pass.
- **Emulator integration-tested API36:** production MP3/M4A/AAC/WAV private imports plus actual private-WAV native ring/dismiss/history/CRUD/deleted fallback passed. Live licensed Commons Ogg download, mobile decoder, local hash/attribution, HTTP closed before cached native ring, protection, actual history and played exclusion passed98s. Real gzip handling fixed; iOS online codec support remains unverified.
- **Artifact/build verification:** source3cafad3 Android CI archives inspected: signed debug APK, unsigned release APK/AAB, correct package/version0.1.0+1/min26/target36, valid CRCs and recorded hashes. Normal x64 APK built/restored; alarms/library/editor semantic readiness and home visual inspected. These are CI artifacts, not released assets.
- **Build/native-tested on macOS:** Intel47364544095 at41c801b passes144 host tests, SDK26.5 unsigned simulator build and all five named RunnerTests. Downloaded simulator ZIP verified universal ARM64/x86_64 platform7/min15/version0.1.0+1/no app signature/AlarmKit linked. Actual Apple delivery and physical ringing remain unverified.
- All six shuffle modes/frequencies and finite selection programs exist. Native unlimited exact parity remains false; exhausted programs hold a local chain and smart recency uses schedule-time projections. Confirmed history remains separate from projected plans.
- Revision-checked publication preserves newer native transitions; actual fallback replay does not add activation and retained native state protects later choices. Online plans reverify eligibility/integrity and protect retained audio independently of library membership.
- User-approved author cleanup is published; identities are user/neutral contributors. Required quality/Android/iOS/API26/API36/API37 checks, squash-merge workflow and prerelease publication gates remain intact. Physical Android/iOS ringing, Apple Silent/Focus and OEM behavior remain explicitly not tested.
- Repository automatic merged-branch deletion is disabled and verified; squash merge remains enabled. Preserve feature branches unless the user explicitly approves deletion. No branch was deleted during this setting correction.
- **Latest f232319 evidence:** quality/Android/iOS/API26/API36 all pass; actual API26=26 and API36=42 checks with clean cleanup, iOS unsigned build/native5. Android artifacts inspected at target37/min26: signed debug APK, unsigned release APK/AAB. API37 joined import/native CRUD passes, but full lifecycle suite stopped on a false-positive exemption log check. Narrow parser correction has9 passing Python regressions and positive replay of both real snapshots; fresh six-gate CI still required before merge.
- **Corrected head7d2cc66:** inspected quality report144 Dart and9 Python tests pass, zero skipped; formatting/analysis clean. Android builds pass. iOS/device checks remain pending at last inspection. The target37 app passes fresh three-screen navigation and visual checks on shared API36. Screenshot-helper transient-dump fix and final evidence docs are being prepared in the worktree without altering native/Dart app source under test. Release publisher guard6 and milestone/link verification also pass; no actual release yet.
- **Latest runtime finding:**7d2cc66 API26/API36 pass; API37 passes six real unmuted audio observations through reboot but fails on a closed/offline adb root transport after credentialed reboot. Locked-boot/post-unlock/cleanup were not completed. Prepared finite transport-recovery and cleanup/readiness fix has15 passing Python tests, with no native/Dart/permission changes. All six final-source gates remain required before merge; full failure/fix evidence is in the latest RESEARCH_LOG entry.
- **Current8cc7626 quality:** inspected CI47380878412 confirms144 Dart and15 Python tests pass, zero skipped, formatting/analysis clean. Other5 platform/device checks remain pending at last PR inspection; no completed locked-boot recovery result is claimed yet.
- **Updated8cc7626 runtime:** Android/API26/API36 and quality pass. API37 root recovery succeeds, user stays locked during native fallback, and cleanup clears PIN/zero pending. Full acceptance still fails: first locked audio snapshot has no output-device ID despite started/unmuted player, held focus, normal policy and no rejection. Positive routing and post-unlock custom playback remain unproven. Bounded observation with19 passing Python tests is prepared. New runtime evidence is required before accepting routed playback; see RESEARCH_LOG for the investigation.
- **Current07155f1 quality:** actual CI47385105535 confirms144 Dart and19 Python tests pass, zero skipped and clean format/analysis. Remaining platform checks are pending. Full routed locked/post-unlock runtime is still required; no release or merge yet.
- **Updated07155f1 runtime:** routed/unmuted locked fallback and subsequent CE playback are observed, with successful PIN cleanup/zero pending. Gate fails on a historical full/reason0 mute300ms after prior durable dismissal, before old-player release/current activation. A narrow journal-correlation correction has27 passing tests and positive replay of the actual final snapshot; fresh complete CI still required. No app/permission source changed.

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
