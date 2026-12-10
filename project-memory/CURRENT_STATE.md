# Current State

## Active recovery - 2026-12-10 API37 unlock audio

- v0.1.1 tagc024266's release workflow48555683647 failed API37 and skipped publish; no v0.1.1 release exists. The failure captures a genuine old-player mute before actionRequestedAtMs, correctly rejected. Prior green PR evidence does not establish this tagged delivery. v0.1.0 signed download remains current. Source: newest RESEARCH_LOG.md; revisit on corrected tagged release.
- Corrective branch fix/api37-alarm-permission based mainc024266 implements dedicated USE_EXACT_ALARM on33+, SCHEDULE max32, API32 denied/granted coverage and same-player post-unlock audio assertion. Source version0.1.2+3; same permanent key, old tags immutable.52 helpers/static checks and native66 debug compilation pass; merged permission metadata verified. Fresh runtime remains pending. AOSP cache behavior is documented as the proposed mechanism in research, not a confirmed emulator diagnosis. Source: DECISION_LOG.md/RESEARCH_LOG.md; revisit on protected CI.

## Latest release state - 2026-12-10

- PR47 all6 gates passed and was expected-head squash-merged as mainc02426618b80fcc1fb9abc4a4529375a52a5ed48, tree identical to tested5060b44. Its branch is preserved and watch removed. New annotated v0.1.1 tagb35eaddac858653a0b3e22d0041861469863e044 targets this merge. Existing v0.1.0/tag/assets unchanged. Source: newest RESEARCH_LOG.md; revisit on publication.
- Actual current PR artifacts verify0.1.1+2, permanent APK/AAB certificate, ZIP/ELF16KiB alignment, all3 widget providers and simulator-only iOS26.5/min15/ARM64+x86_64/AlarmKit. Actual device reports27/43/51 and5 native iOS tests pass. User-visible launcher placement/TalkBack and physical ringing remain not tested. Source: newest RESEARCH_LOG.md/artifact reports; revisit on device testing.
- Tagged release workflow48555683647 is running. Publication is still pending its own7 jobs and public download verification. Existing signed v0.1.0 remains the current delivered release. Source: RESEARCH_LOG.md/RECOVERY_NOTES.md; revisit on workflow completion.

## Current change - 2026-12-10 system appearance and home widget

- Latest5060b44 evidence: quality/Android/API26/API36/API37 gates pass. Inspected API37 report51/51 includes all3 widget providers,24 render cases/five states, locked fallback/unlocked CE audio, cleared PIN and0 pending. iOS analysis/tests passed but the simulator build exceeded45m; targeted iOS rerun requested, no source changes. Native iOS tests and final signing/artifact inspection remain required before merge/release. Source: newest RESEARCH_LOG.md2026-12-10; revisit on iOS rerun/current-head verification.

- a0815fb device evidence: all three widget providers and24 render/five-state checks pass on API37; manual launcher/TalkBack behavior has not been tested.50/51 overall checks pass, with one pre-commit old-player mute requiring stop-request timing evidence. Current source adds optional actionRequestedAtMs and5 guarded classifier regressions (52 helpers/native66 compilation pass, pre-monitor capture verified in bytecode); fresh CI has not yet supplied request-time evidence. The retried Android429 job passed, as did quality/API26/API36; iOS remained pending at readiness read. Source: newest RESEARCH_LOG.md entry; revisit on next head's CI.

- Latest steering: user requested several Android widgets. Implemented three independent picker variants (Clock, Next alarm, Clock and next alarm) in PR47; same0.1.1+2 release scope. Native24-case/five-state checks replace the original8-case fixture. Current native compilation/JVM66 and47 helper tests pass. Source: DECISION_LOG.md/RESEARCH_LOG.md2026-12-10; revisit on current-head device results.

- User requested an alarm-only main list without Schedule hero or explanatory clutter, system accent colours and a home widget. Implemented and published in PR47 (https://github.com/szakala-maka/smart-shuffle-alarm/pull/47), feature/system-colors-simple-alarms-widget (verify its current head for CI); issue46/milestonev0.1.1, source0.1.1+2. Protected current-head CI and release remain pending. Android native clock/next-alarm widget uses committed DP plans and boot-scoped registration evidence. Advanced settings/manual shuffle remain available in the editor. Source: DECISION_LOG.md and RESEARCH_LOG.md2026-12-10; revisit after final CI/user feedback.
- Confirmed:148/148 final Dart tests (20 presentation/widget flows),66 JVM tests with debug Kotlin/resource compilation, full strict analysis,47 Python helpers and actionlint pass. Native widget8-case inflation/launcher evidence remains pending; do not call the update released yet. Local device tool cannot open its AVD; no alternate UI driving or global SDK edits.
- Signing-policy PR43 merged as mainf695155 after6/6 required checks. Actual70ef490 API37 acceptance50/50 includes locked/unlocked custom audio and clean PIN removal; Android actual APK/AAB verification succeeded. Existing v0.1.0 signed assets and permanent key stay unchanged. The unpublished feature is reconciled onto that merged main for its own PR. Source: RESEARCH_LOG.md2026-12-10; revisit on publication/CI changes.

## Integrated source state - 2026-12-04

- Scope and evidence: docs/REQUIREMENTS.md, docs/ACCEPTANCE.md and docs/PROGRESS.md. Public MIT repository https://github.com/szakala-maka/smart-shuffle-alarm. Application PR16 merged ascc9e665ee1a78691c1619a7ab198953f2d7d4bf5, tree identical to verified1b15c96. Final documentation PR42 now squash-merged as mainb40fa155031d8b8d53f6f07a4ac4ad6679eb5ccc; tree identical to tested369a0af. App/tests/workflows/dependencies/assets still exactly match v0.1.0 atcc9e665. Actual public prerelease and downloads verified. Source: RESEARCH_LOG.md 2026-12-05; revisit at next source/release change.
- Toolchain: Flutter3.50.1/Dart3.14/JDK17; Android min26/compile37/target37 with stable platform37.0. iOS min15/AlarmKit26+ uses SDK26.5 in verified macOS builds. Pinned dependencies retained. Source/compiler caches on SSD; SDK/AVDs on D: via preserved C: junctions. Shared5554 normal target37 app is healthy;5556 belongs elsewhere. Never reboot/set PIN on shared local AVDs.
- **Unit/integration-tested a5b3865:** inspected quality47389803895 report144 Dart/27 Python/zero skips and clean format/strict analysis. Native JVM55 passes (20 selection/11 timeline/7 revision/15 storage/2 locked-audio); Android build log confirms current native task success. Full online43 and presentation16 suites have prior module evidence, included in host coverage.
- **Emulator-tested a5b3865:** device47389805420 complete success. Actual reports API26=26/26, API36=42/42, API37=50/50, all reboot/clean cleanup/0 pending. API36/37 prove RUNNING_LOCKED generated fallback, post-unlock CE playback and cleared temporary PIN. API37 all8 positive routed/unmuted/default-policy audio observations pass. Force-stop is explicitly suppressed; ordinary process-death delivery works. Physical audibility/vibration/OEM behavior remains not tested.
- **Emulator integration-tested:** current device jobs pass joined production codec/import/private-WAV native ring/history/CRUD/fallback. Prior live API36 Commons flow proves actual licensed Ogg download/mobile decode/attribution/hash, HTTP closed before cached native ring, protection/history/exclude-played. iOS picker/online codec runtime remains not tested.
- **Build/artifact verification a5b3865:** Android47389803732 passes; downloaded artifacts have valid CRCs/all3 ABIs/source-identical4 WAVs, correct package/version0.1.0+1/min26/target37/compile37, signed debug APK and unsigned release APK/AAB. They are CI outputs, not released assets. Current source-WAV/license documentation checked. Three target37/API36 screens pass semantic navigation/visual inspection; README screenshots exist.
- **Final1b15c96 gates:** all6 required checks pass with inspected reports. Quality144 Dart/27 Python/0 skips clean; API26/36/37 acceptance26/42/50 with clean reboot/Direct Boot/audio/PIN evidence. iOS47397327187 passes144 host tests, unsigned compilation and all5 named native tests under finite45-minute job budget. Both Android/iOS downloaded artifacts pass actual platform/signing/version inspections. Prior30-minute cancellation is historical and resolved.
- **Prior native iOS evidence:**41c801b47364544095 passes all5 named RunnerTests and unsigned SDK26.5 compilation. Retained ZIP verified ARM64/x86_64 simulator/min15/version0.1.0+1/no app signature/AlarmKit linkage. Actual Apple delivery/permissions/Silent/Focus and physical ringing remain not tested; no distributable IPA claimed.
- Architecture: six shuffle modes/frequencies, projected plans separate from actual history, revision-checked native publication, retained-state/actual-fallback replay, verified online eligibility/integrity and durable retained-cache protection. Android native plans/events/programs live in device-protected storage. iOS durable-change hints coalesce Flutter refreshes without a publication loop.
- Limits: native programs are finite, exhausted programs hold local choices, unlimited parity is reported false, smart recency uses schedule-time projections. iOS notification budgets/delivery history/OS limits remain documented; arbitrary killed-app behavior is not promised. Optional Android device-library scanning/nightly automation omitted as allowed.
- Repository: all6 strict required checks (quality/Android/iOS/API26/API36/API37), linear history, squash merge and prerelease publication gates retained. Automatic merged-branch deletion is disabled; preserve branch absent explicit deletion approval. User-approved author cleanup published; identities are user/neutral contributors. No more force-push needed.
- Implementation delegates terminal. Optional final verifier-review delegate failed stream-disconnected before returning; no findings/approval claimed. No active local build/emulator/download sessions.
- Signing context: the permanent key/private encrypted backup and Actions secrets remain configured; signed v0.1.0 downloads and public pin are verified. PR43 policy is merged as mainf695155 after6/6 gates. Current UI/widget work is tracked in the newest section above. Source: DECISION_LOG.md/RESEARCH_LOG.md2026-12-10; revisit on publication/approved key migration.

Last updated: 2026-12-10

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
