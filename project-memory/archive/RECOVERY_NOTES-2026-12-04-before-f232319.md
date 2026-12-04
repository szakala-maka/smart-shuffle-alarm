# Historical recovery checkpoints

Preserved snapshot; use the active RECOVERY_NOTES.md and CURRENT_STATE.md for current truth.

# Recovery Notes

## 2026-12-04 - API37 update ready; iOS5 and simulator archive proven

- HEAD/remote41c801b, now all former five gates passed. macOS47364544095 passes144 host tests, unsigned simulator build and all five RunnerTests; logs/xcresult/ZIP inspected (universal ARM64+x86_64 simulator, min15/version0.1.0+1/no app signature, actual AlarmKit linked). No physical or actual Apple-delivery claim. No local sessions/delegates running.
- Uncommitted target37 unit: android/app compile/target37 (min26), CI matrix26/36/37 with sdk37.0, actual API/Direct Boot/audio evidence guards, conditional API37 hardening capture after eight playback phases, configure_branch_protection.py includes37, and updated guides/progress/acceptance/memory. Stronger main policy already applied: six required checks, old five retained. Issue36.
- Why necessary: official Android17 release16June2026 and setup guidance establish API37; the original latest-stable requirement was not met by36. SDK Manager stable inventory confirmed37 packages. SDK37.0/build-tools37 installed alongside existing D: SDK; preserve all AVDs/global paths. No dependency/version changes.
- Verified locally: target37 x64 APK build94.6s, aapt min26/target37, JVM55 pass27s with XML inspected,5 audio-helper and7 workflow-verifier synthetic cases, Python compilation and actionlint pass. API37 runtime remains NOT TESTED until new required CI. Root owns all current edits.
- Next: final diff/memory strict audit; commit/push target37 with neutral identity then immediately link PR16. Fresh six gates, especially API37 boot/locked-boot/no-hardening rejection, must pass. Then final acceptance, ready+squash, main green, authorized v0.1.0 prerelease/tag/assets/checksums. No tag/release yet. Persistent PR watch stays active; do not loop/sleep or re-register on wakes. Never reboot/set PIN on shared5554/5556.

## 2026-12-04 - Mac UI deadline fix under regression

- Local/remote3cafad3 plus uncommitted harness timeout45->120s and docs/memory. All local sessions/delegates terminal. Presentation/widget16-flow regression passed113s; scoped analysis clean and format unchanged. Normal app remains installed/restored on5554; no local reboot/PIN.
- iOS47361334149 failed before native compile: Xcode26.6/SDK26.5 and analysis pass, host132 pass/12 fail. First CRUD flow timed out45s at final delete settle;11 guard failures cascade. Logs saved ci-ios-3cafad3-job.log. Linux exact same flow passes8.294s/overall144. Bounded120s timeout retains500-frame waits and assertions; macOS validation pending. Issue35.
- Android47361334013 artifacts downloaded/verified signed-debug and unsigned-release APK/AAB, min26/target36/version0.1.0+1. Exact quality144 passed. Devices47361334321 API26job145139347133/API36job145139347616 pass26/42 and exact reports inspected; prior706f64c genuinely passed26/42 including Direct Boot. Live mobile online cached/native ring passed98s at current production code, gzip fix pushed.
- Next: memory audit then commit/push neutral identity and immediately link PR16; tests/format/analysis are verified. Fresh macOS must pass host tests, compile real AlarmKit path and execute RunnerTests. Then complete acceptance, ready+squash, main green, authorized v0.1.0 prerelease/tag/assets/checksums. No release/tag; no weakened required gates. Persistent watch active; do not loop/sleep or re-register on wakes.

## 2026-12-04 - Direct Boot and live cached ring pass; retry Intel macOS

- Source706f64c all Linux gates pass: quality142, Android, API26=26/26, API36=42/42. Inspected actual Direct Boot requested=true, RUNNING_LOCKED fallback, next-activation custom CE playback after RUNNING_UNLOCKED, credential cleared and zero pending. iOS47356556864 cancelled before execution due unavailable ARM capacity; standard macos-26-intel source change ready, actionlint passes. Issue34.
- New opt-in live online device test passes98s (log device-live-online-installed-granted.log): licensed Commons Ogg2176890 bytes, mobile decoder, cache/hash/credit, closed network before native cached ring, protection, history and played exclusion. Initial compressed metadata failed truncated_response; HTTP identity-only equality fix preserves both caps, focused11 transport regressions pass. Issue33. Follow-up permission setup failed twice because Flutter removes test app by default; exact built target installed before grants plus --no-uninstall succeeds.
- Current uncommitted changes: online_http.dart + test/online regression + new integration_test/live_online_audio_test.dart, ios runner workflow, online/iOS/progress/acceptance docs and these memory notes. Scoped Dart analysis clean; formatter clean. Full online suite passes43/43 (online-gzip-suite.log), scoped analysis clean and formatting checked; all local session handles terminal. No delegates running.
- Next: final checks/memory strict audit; commit logical units with neutral identity, push and immediately link PR16. Fresh platform gates required, especially actual Intel macOS compile/RunnerTests. Then final acceptance, ready PR+squash, main green, authorized v0.1.0 prerelease/tag/artifact checksums. No release/tag yet. Persistent PR watch stays active; do not loop/sleep or re-register on wakes. Shared local AVD5554 was not rebooted or assigned credentials.
## 2026-12-04 - Fix skipped Direct Boot before trusting device gate

- Remote3fe5f43, main28f7c13, draft PR16; approved author rewrite already published. No delegates/local workloads running. Quality47354068546 passed142; Android47354068677 passed. API36 job145113796216 succeeded30 checks and reboot/unlock, plus joined import/native ring. Evidence/logs downloaded to build/qa/ci-device-3fe5f43-api36*.
- Critical evidence gap: requested.directBoot=false despite intended API36 requirement. Emulator action executes each script line in separate shell, losing direct_boot_args. Current workflow fix passes flag directly through expression and checks resulting report for actual locked fallback and post-unlock custom playback. Five synthetic validator cases and actionlint pass. Issue32. Commit/push neutral identity then immediately link full PR16 URL; fresh device runtime required.
- API26 job145113795712 pending and iOS47354068727 queued at inspection. Server PR tools/watch now authenticated; persistent watch already active until merged, do not re-register it or start polling/sleep loops. Use required checks and actual artifacts before merge.
- Remaining: real Direct Boot acceptance, API26 reboot, macOS compile/RunnerTests/artifacts, final audit, ready PR+squash, main green, authorized v0.1.0 prerelease/tag/assets/checksums. Goal incomplete. Shared local AVD never reboot/PIN; SDK/AVD migration complete. Preserve neutral identity with per-command Git settings. Memory-only refresh not needed while waiting.
This file is the fastest resume point after chat loss, model migration, or interrupted work.

Newest entries should appear first.

## 2026-12-04 - f232319 pushed; six required gates live

- Local/remotef232319, no local sessions/delegates running. It targets37/min26 and adds required API37 acceptance with SDK package37.0, runtime-label/Direct Boot/audio evidence guards. Branch protection and configuration script retain all six checks. PR16 linked and description updated. Do not recommit/re-push published SDK changes. No tag/release; main unchanged.
- Current CI: quality47372712571/job145179581610 success; Android47372712422/job145179581207 live; iOS47372712633/job145179584587 live; devices47372712963 API26job145179583672/API36job145179582879/API37job145179583281 live. Persistent PR watch until merged remains active; do not loop/sleep or re-register on wakes.
- Local37 build94.6s/JVM55 pass27s, five audio-helper/seven report-guard cases/actionlint/Python compile pass. Shared5554 now runs normal target37 app on API36, home visually healthy. Capture helper failed transient missing XML; direct screenshot/activity check verified startup only, not full navigation.5556/other workloads preserved. No local reboot/PIN.
- Previous41c801b has all former five gates passed: quality144, native55, API26=26/API36=42 actual Direct Boot, macOS unsigned build/native5 and inspected universal simulator ZIP/AlarmKit linkage. New37 runtime and fresh final-head gates still required. Sources/logs in latest RESEARCH_LOG; current facts in CURRENT_STATE.
- Remaining: inspect six CI results and actual37 audio/boot evidence, fix failures, final requirement/docs audit, ready+squash PR, main green, authorized v0.1.0 prerelease/tag/assets/checksums. Neutral contributor identity on commits; no new force-push authorization needed/used. Memory evidence notes can join next substantive commit.

## 2026-12-04 - Mac host tests pass; simulator compilation live

- Local/remote41c801b, normal app still restored on5554; no local sessions/delegates running. PR16 draft, title/body refreshed with verified device/cache/artifact evidence. No tag/release. Memory evidence notes may remain local until next substantive commit; do not re-push published fixes.
- Current macOS47364544095/job145150667002: setup/SDK/analyze pass; host-test step explicitly success15:28:41->15:32:34Z (233s). Unsigned simulator build completed success15:41:29Z after535s. Native RunnerTests began15:41:29Z and are live; result/counts/xcresult and simulator ZIP remain unverified. This confirms both host deadline fix and actual unsigned simulator compilation at41c801b. Inspect failure immediately if build turns red.
- All four non-iOS gates pass: quality47364544191/job145150667731, Android47364543953/job145150666627, devices47364544165/API26job145150668233/API36job145150667542. Current quality144 and device26/42 actual Direct Boot reports downloaded/inspected; see RESEARCH_LOG. Prior3cafad3 has quality144, inspected Android archives and actual API26=26/API36=42 Direct Boot proof. Live Commons offline cached native ring passed at identical production code.
- Remaining: real Swift/RunnerTests/artifacts + refreshed required gates, final acceptance/evidence docs, ready+squash, main green, authorized v0.1.0 prerelease/tag/assets/checksums. Use neutral contributor per-command identity. PR watch active until merge; no poll/sleep loops or re-registering on wakes. Never reboot/set PIN on shared local AVD.

## 2026-12-04 - 3cafad3 pushed; Intel macOS really running

- Local/remote3cafad3, no running local sessions/delegates. Normal current-source APK restored to5554 after opt-in live test; capture helper verifies alarms/sounds/editor and returns home. Keep5556/unrelated workloads intact. No local reboot/PIN.
- Exact-source quality47361334053 passed144, downloaded report inspected (zero skips). Android47361334013/job145139346439 live; devices47361334321/API26job145139347133/API36job145139347616 live. Intel iOS47361334149/job145139345859 acquired runner and passed setup/pub/SDK26+/analysis, host tests running. Persistent PR16 watch active until merge; do not loop/sleep or re-register on wakes.
- Earlier source706f64c API26=26/API36=42 genuine Direct Boot evidence is inspected. Current opt-in live mobile Commons/cache/offline native ring passed98s and online suite43 passed; HTTP gzip fix is pushedb829fe8, Intel retry3cafad3. Do not recommit/re-push those already-published changes. New evidence notes may remain local until next substantive verification commit.
- Remaining: inspect macOS compile/RunnerTests/artifacts and refreshed native evidence, fix failures, final requirement audit, ready PR+squash, main green, authorized v0.1.0 prerelease/tag/assets/checksums. No release/tag exists. Use only neutral per-command author identity. See RESEARCH_LOG for commands, failed setup experiments and current-source144 proof.

## 2026-12-04 - Required boot invocation fix pushed; current gates live

- Local/remote706f64c, clean before these evidence notes. PR16 draft, main28f7c13 unchanged. Author cleanup already published; neutral identity maintained. No delegates or local builds running. Latest workflow fix32 passes Direct Boot inline and validates actual requested/playback evidence.
- Current runs: quality47356556813/job145122527039; Android47356556801/job145122527551; device47356556827/API26job145122527989/API36job145122527629; iOS47356556864/job145122536273. Last authoritative inspection: Linux jobs running, API36 APK build in progress; macOS queued with no runner/steps. Persistent PR watch is active until merge; do not loop/sleep or re-register on wakes.
- Prior source3fe5f43 quality142 and Android builds passed; inspected device reports API26=26/26, API36=30/30 including actual reboot/unlock. API36 skipped Direct Boot, so no locked-user delivery claim yet. Evidence under build/qa/ci-device-3fe5f43-api{26,36}. New workflow source must pass current gates.
- Six offline prerelease guard/checksum scenarios pass with subprocess publication mocked; see RESEARCH_LOG. No release/tag exists. Next: inspect actual Direct Boot result and macOS compile/RunnerTests/artifacts, fix failures, final acceptance audit, ready+squash PR, verify main, then authorized v0.1.0 prerelease and downloaded assets/checksums. Evidence notes can join next substantive commit; avoid a memory-only push restarting live CI.

## 2026-12-04 - CI failure diagnosed; recovery readiness and timezone fix ready

- HEAD/remote0f67455, clean until current fixes. No delegates running. Uncommitted: tool/android_acceptance.py recovery-only active-control readiness + failure activity evidence; AlarmService full IANA variant; service Etc-zone regression; device startup timezone assertion; docs/memory. Both fixes tested as below. Commit/push neutral identity then immediately link PR16; keep draft until gates pass.
- Current CI: quality47346153144 passed141 (artifact inspected), Android47346153422 passed. Device47346153203 FAILED both API26/36 at force-stop relaunch start_ready, before reboot. iOS47346153624 still queued. Raw completed job logs via jobs/id/logs API and device artifacts are saved under build/qa/ci-*0f67455*. Server PR/log/watch tools lack auth, local helper works.
- Failure cause: after suppression interval and explicit relaunch, overdue native alarm legitimately resumed into active controls. Script waited only for home. Snapshot confirms active+played URI+foreground service, not a force-stop suppression failure. allow_active only for that recovery step; dismiss then continue. Four synthetic readiness cases pass. Issue30.
- Secondary concrete product bug: default timezone0.10.1 data omits Etc/UTC and Etc/GMT fixed zones. latest_all accepts them. Changed only application initialization, no dependency change. Added three wall-time cases;83 application/domain tests passed, full analysis clean, formatter/actionlint pass. Updated API36 joined import/ring test passed77s and verifies no startup timezone warning. First local attempt lacked permission because package did not exist during setup; granted after install then pass. Issue31.
- Source app code changes require refreshed CI. Remaining gates: API26/36 full device/reboot, API36 real locked-user fallback, macOS compile/RunnerTests/artifact, final audit/merge/main/v0.1.0 prerelease. Prior local native28, JVM55 and four-format actual imported ring remain evidence for their earlier source snapshots. No release.
- Preserve author/branding cleanup; use neutral contributor per-command identity. No global config/instruction edits. SDK/AVD C: junctions to D: verified. Shared5554 available for our app tests;5556/other workloads untouched. No local reboot/PIN. All local test handles now terminal.

## 2026-12-04 - API36 native acceptance and four-format imports verified

- Branch feature/native-alarm-foundation, remote900479f; no running delegates or local tool processes. Goal active, draft PR16; no tag/release. All branch authors are user or neutral contributors; preserve cleanup and use neutral per-command identity. Main unchanged.
- Latest x64 production APK built and passed28/28 expanded native checks on5554; cleanup zero pending/no errors. Joined integration_test codecs MP3/M4A/AAC/WAV + private imported WAV actual native ring/dismiss/history + collection/CRUD/deleted fallback passed on same emulator (log device-import-ring.log,52s body). Read latest RESEARCH_LOG for commands/hashes and exact limits. No local reboot or PIN changes. Native55 JVM tests pass.
- Quality CI47341494436 at1d90dca passed141 host tests (artifact inspected). Android build47341494805 succeeded; downloaded signed debug APK/unsigned release APK+AAB checked for zip integrity, signature expectations, min26/target36/version0.1.0+1. Current900479f quality47344158956 passed; device47344158744 has both API26/36 actively in emulator action, Android47344158854 building, iOS47344158938 queued at last inspection. Do not equate build artifacts with passed reboot or Apple runtime.
- 900479f pushed screenshots/codec tests/audit. Uncommitted: joined imported-file native ring regression, device CI test timeout180s, and updated evidence docs/memory. Commit/push this last acceptance gap, immediately link PR16; it refreshes checks. All test fixture changes are test-only, production app code unchanged since last tested source.
- Remaining: required API26/API36 device CI including actual reboot/locked-user fallback, macOS compile+RunnerTests/simulator artifact, final requirement audit, ready PR+squash, verify main, authorized v0.1.0 prerelease/tag/assets/checksums. Review docs/ACCEPTANCE.md. Physical devices unavailable and remain not tested per requirements.
- SDK/AVD move verified; C: compatibility junctions lead to D:. Source and frequent compiler caches stay SSD.5554 allocated to our checks;5556 belongs elsewhere. Shared system ANR dialogs cleared after choosing Wait; preserve system/unrelated processes. Capture helper can explicitly grant only our app's test permissions. Task tools/artifacts stay on D:; do not persist task tool paths into app/global config.
- Server PR tools/watch lack credential; local tool/github.py works with SMART_SHUFFLE_GH=D:/AgentArtifacts/smart-shuffle-alarm/tools/gh/bin/gh.exe process-only. Try PR/watch tools when required, fallback locally after concrete auth error. No sleep/poll loop for PR waits. Memory strict audit required after changes.

## 2026-12-04 - Author cleanup published; final APK build running

- Feature branchee137b8 includes the user-approved author-only rewrite plus public Android storage/JSON compile fixes and branding cleanup. Main unchanged. Native55 tests pass. Latest QA-readiness and evidence changes need commit/push. Use neutral contributor identity on future commits; no tool branding in repository text or branch author metadata.
- Quality CI47338376119 passed141 tests at source85f0535 (artifact inspected). Local concurrent full run failed after129 at a45s widget timeout under memory pressure; record separately, not passed. New backend72/presentation16 scoped checks passed. All delegates complete; none running.
- **APK build succeeded:** flutter build apk --debug --target-platform android-x64 --no-pub, log build/qa/android-debug-build-final.log. No local processes remain running. Latest acceptance16262 failed before delivery because recurring system ANR dialogs obstructed semantic readiness; preserve system processes and use CI. All native55 tests passed in log native-unit-tests-verified.log after replacing nonpublic CE accessor and JSONObject.similar.
- SDK/AVD migration verified and preserved C: junctions. Primary emulator5554 reports sys.boot_completed=1;5556 belongs elsewhere and must remain untouched. Reboot/PIN tests only on disposable CI. Any later local acceptance must use5554 without --reboot/--direct-boot, after system readiness returns; never force-stop unrelated packages.
- Next: latest APK acceptance; README screenshots; docs evidence/memory audit; commit/push native compile fix+docs and immediately link PR16; resolve required quality/android/ios/API26/API36 checks; final audit then squash/main/prerelease. CI tools lack server credential; existing local helper works with SMART_SHUFFLE_GH process-only. Watch tool still must be attempted before waiting; do not claim success if it errors.
- Portable gh D:/AgentArtifacts/smart-shuffle-alarm/tools/gh/bin/gh.exe; actionlint at tools/actionlint/actionlint.exe. Task TEMP/TMP may be D:/AgentArtifacts/smart-shuffle-alarm/temp process-only. Preserve source/active compiler caches on SSD. Resource recheck16GB/six CPUs.
- Issues17-29 open. Tracker linking unavailable (attempted). Current required CI must use latest head; the author-only rewrite cancels/restarts runs despite identical source. No release yet, Swift/native/physical behavior remain pending.


## 2026-12-04 — Integrated source ready for CI verification

- Read `docs/PROGRESS.md`, then CURRENT_STATE/RESEARCH_LOG and the sources relevant to any failure. Branch `feature/native-alarm-foundation`; draft PR https://github.com/szakala-maka/smart-shuffle-alarm/pull/16 . Initial main quality gate passed before UI work. No release/tag yet.
- All seven delegates completed; no child remains running. Full app/domain/native/online code is integrated; main wires OnlineAudioPage and default providers wrap native scheduling in CacheAwareAlarmPlatform.
- Domain51/application22/online34 module tests passed before latest root integration. Final Dart analysis clean; format59 files zero changes. Root's five new cache tests,14 widget flows,17 JVM tests and device scenarios still need runtime checks.
- Disk reached124MB free; only exact task-owned failing temp/test processes were cleaned, leaving about240MB at last check. Do not retry heavy local builds/tests blindly or delete shared caches/AVDs. Root first Android build failed on now-fixed transient UI compile errors. Use CI for full checks, then download an x64 APK for emulator5554 only if space permits. Emulator5556 must remain untouched. Reboot checks use disposable CI emulators.
- Next: push integrated commit if not already pushed (inspect git), link PR16 after every push, inspect CI through appropriate tools, fix failures, verify artifacts/screenshots and device evidence, then required-check squash merge and authorized pre-1.0 prerelease. Do not claim completion until those acceptance gates are met. macOS job47320088483 was queued at last check.
- Native regression focus: program snapshots/actualSoundId versus requested selectedSoundId, one-shot disabled snooze retention, fallback, exact permission denial, process kill versus force-stop, boot/unlock. Root cache gate prevents eviction/publication races; orphan sweep skips unknown files/links and runs only after successful native reconciliation.
- Maintain docs/PROGRESS and route new memory evidence here. Final memory strict audit is required after changes. Physical-device iOS ringing remains not tested and simulator ZIP is never an IPA.

## 2026-12-04 — Bootstrap pushed; native integration in progress

- Read `docs/PROGRESS.md` first for the task graph and channel contract, then `project-memory/CURRENT_STATE.md` and relevant source files.
- Main bootstrap commit `28f7c13`; current branch `feature/native-alarm-foundation`. Existing user README/icon were retained.
- 45 domain tests / 48 combined domain+SQLite+template tests passed. CI run `47317773052` started; green status not yet verified. UI implementation must wait for green CI per requirements.
- Root generated Drift schema and started first Android debug compile; native ring/emulator checks not yet run. API36 emulator5554 was at Launcher; emulator5556 is actively used by the separately authorized shared-AVD project and must not be interrupted.
- Active delegated outputs: iOS implementation/AlarmKit assessment; application service/imports; online provider/cache; native conditional frequency hardening. Inspect returned completions before integration. Parent owns packages, lockfile, shared progress, memory and Git.
- Next: verify CI, integrate complete backend/platform outputs, add native build workflows and PR, implement UI only once the initial quality gate is green, then test actual native behavior. Do not mark the overall goal complete until required work and verification gaps are resolved or explicitly scoped by the user.

This is not the full source of truth. After reading the latest entry, check the canonical files it names.

## Read this first after interruption

1. Read the latest checkpoint below.
2. Open the listed canonical docs.
3. Check `CURRENT_STATE.md` before trusting old claims.
4. Continue from the stated next recommended step.

## Entry template

```md
## YYYY-MM-DD - Short checkpoint title

### Done

- ...

### Current state

- ...

### Open issues

- ...

### Next recommended step

- ...

### Canonical docs to trust

- `project-memory/CONTEXT_MANIFEST.md`
- `project-memory/DOCS_GUIDE.md`
- `project-memory/CURRENT_STATE.md`
- `project-memory/HUMAN_BRIEF.md`
- `project-memory/RECOVERY_NOTES.md`
```

## 2026-12-04 - Initial continuity checkpoint

### Done

- Initialized continuity memory workspace.
- Added canonical docs for entry point and workspace orientation, current confirmed truth, planned future work, decisions and why they were made, experiments, investigations, evidence, observations, unverified hypotheses and raw sparks, summary for human decisions, fast resume notes after interruption, rules for where to write information, read order, canonical sources, ignore rules, and project-specific terms.

### Current state

- The workspace is ready to receive project-specific information.
- No domain-specific current truth has been recorded yet unless added by the user.

### Open issues

- Project purpose and current state still need to be filled in.
- Any private material should be kept out of canonical docs unless explicitly needed.

### Next recommended step

- Fill in `project-memory/README.md`, `project-memory/CURRENT_STATE.md`, and `project-memory/HUMAN_BRIEF.md` with project-specific context.

### Canonical docs to trust

- `project-memory/CONTEXT_MANIFEST.md`
- `project-memory/DOCS_GUIDE.md`
- `project-memory/CURRENT_STATE.md`
- `project-memory/HUMAN_BRIEF.md`
- `project-memory/RECOVERY_NOTES.md`
