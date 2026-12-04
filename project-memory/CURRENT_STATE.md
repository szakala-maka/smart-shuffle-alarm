# Current State

## Integrated source state - 2026-12-04

- Scope and evidence: docs/REQUIREMENTS.md, docs/ACCEPTANCE.md and docs/PROGRESS.md. Public MIT repository https://github.com/szakala-maka/smart-shuffle-alarm, ready PR16/manual squash merge, branch feature/native-alarm-foundation. Published source a5b3865. Main28f7c13 unchanged; no tag/release yet. Final iOS job-budget/documentation corrections are being committed for fresh gates.
- Toolchain: Flutter3.50.1/Dart3.14/JDK17; Android min26/compile37/target37 with stable platform37.0. iOS min15/AlarmKit26+ uses SDK26.5 in verified macOS builds. Pinned dependencies retained. Source/compiler caches on SSD; SDK/AVDs on D: via preserved C: junctions. Shared5554 normal target37 app is healthy;5556 belongs elsewhere. Never reboot/set PIN on shared local AVDs.
- **Unit/integration-tested a5b3865:** inspected quality47389803895 report144 Dart/27 Python/zero skips and clean format/strict analysis. Native JVM55 passes (20 selection/11 timeline/7 revision/15 storage/2 locked-audio); Android build log confirms current native task success. Full online43 and presentation16 suites have prior module evidence, included in host coverage.
- **Emulator-tested a5b3865:** device47389805420 complete success. Actual reports API26=26/26, API36=42/42, API37=50/50, all reboot/clean cleanup/0 pending. API36/37 prove RUNNING_LOCKED generated fallback, post-unlock CE playback and cleared temporary PIN. API37 all8 positive routed/unmuted/default-policy audio observations pass. Force-stop is explicitly suppressed; ordinary process-death delivery works. Physical audibility/vibration/OEM behavior remains not tested.
- **Emulator integration-tested:** current device jobs pass joined production codec/import/private-WAV native ring/history/CRUD/fallback. Prior live API36 Commons flow proves actual licensed Ogg download/mobile decode/attribution/hash, HTTP closed before cached native ring, protection/history/exclude-played. iOS picker/online codec runtime remains not tested.
- **Build/artifact verification a5b3865:** Android47389803732 passes; downloaded artifacts have valid CRCs/all3 ABIs/source-identical4 WAVs, correct package/version0.1.0+1/min26/target37/compile37, signed debug APK and unsigned release APK/AAB. They are CI outputs, not released assets. Current source-WAV/license documentation checked. Three target37/API36 screens pass semantic navigation/visual inspection; README screenshots exist.
- **macOS host/build-tested a5b3865:** iOS47389803859 passes analysis/144 host tests/unsigned simulator compilation; native tests cancelled when30-minute job budget expired. Exact GitHub annotation confirms deadline, no successful native result for this head. Budget correction is finite45minutes with every test/assertion/per-test timeout retained. New complete gate required before merge.
- **Prior native iOS evidence:**41c801b47364544095 passes all5 named RunnerTests and unsigned SDK26.5 compilation. Retained ZIP verified ARM64/x86_64 simulator/min15/version0.1.0+1/no app signature/AlarmKit linkage. Actual Apple delivery/permissions/Silent/Focus and physical ringing remain not tested; no distributable IPA claimed.
- Architecture: six shuffle modes/frequencies, projected plans separate from actual history, revision-checked native publication, retained-state/actual-fallback replay, verified online eligibility/integrity and durable retained-cache protection. Android native plans/events/programs live in device-protected storage. iOS durable-change hints coalesce Flutter refreshes without a publication loop.
- Limits: native programs are finite, exhausted programs hold local choices, unlimited parity is reported false, smart recency uses schedule-time projections. iOS notification budgets/delivery history/OS limits remain documented; arbitrary killed-app behavior is not promised. Optional Android device-library scanning/nightly automation omitted as allowed.
- Repository: all6 strict required checks (quality/Android/iOS/API26/API36/API37), linear history, squash merge and prerelease publication gates retained. Automatic merged-branch deletion is disabled; preserve branch absent explicit deletion approval. User-approved author cleanup published; identities are user/neutral contributors. No more force-push needed.
- Implementation delegates terminal. Optional final verifier-review delegate failed stream-disconnected before returning; no findings/approval claimed. No active local build/emulator/download sessions.
- Remaining: final-head6 gates, inspected native iOS result/artifact, squash merge, main green, authorized v0.1.0 prerelease/tag/assets/checksums. Release ticket9 stays open until actual publication/download audit; other implemented issues close on merge. Full historical experiments and failed runs are in RESEARCH_LOG.md.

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
