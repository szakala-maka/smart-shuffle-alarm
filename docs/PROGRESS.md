# Progress

## 2026-12-10 - Signed Android releases requested; key provisioning pending

- User requests already-signed builds for the current/future releases. All previous final-main workflows atb40fa15 are confirmed success: quality47449830021, Android47449829833, iOS47449829788. Existing v0.1.0 tag/assets remain unchanged.
- **Unit-tested:**34 Python helper tests pass, including7 new publisher regressions: signed artifacts/checksums accepted; unsigned/mixed/missing artifacts, mismatched tag and stable publication rejected. Workflow actionlint and diff whitespace checks pass. No Flutter/native source or dependencies changed.
- Prepared tagged-CI signing requirement, partial-credential rejection, private runner-file permissions, keystore/alias validation, and APK/AAB signature verification before packaging. Publisher now requires signed Android release APK/AAB. Unsigned branch/fork PR artifacts remain supported. These new signing commands are **not tested with a real release key yet**.
- Authoritative repository secret-name inspection shows none of the4 existing Android signing secrets configured. No filesystem credential search or key generation performed. Permanent key provisioning awaits the user's choice/approval under global credential-file instructions; public certificate/real signed-build verification and publication remain pending.

## 2026-12-05 - v0.1.0 prerelease published and downloads verified

- **Unit/integration/emulator-tested:** [tagged workflow47439859383](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47439859383) completed all7 jobs successfully atcc9e665ee1a78691c1619a7ab198953f2d7d4bf5. Tagged quality report confirms144 Dart tests/0 skips; log confirms27 helper tests/clean format/strict analysis. Android native JVM task and all builds succeeded. iOS SDK26.5/Xcode26.6 passes144 host tests, unsigned simulator build and all5 source-declared RunnerTests. API26/36/37 reports prove26/42/50 checks, reboot/clean0 pending;36/37 genuine locked fallback/post-unlock CE/cleared PIN;37 all8 positive audio-policy phases.
- **Release integration-tested:** [v0.1.0](https://github.com/szakala-maka/smart-shuffle-alarm/releases/tag/v0.1.0) is published/non-draft/prerelease and publicly fetches HTTP200. Annotated unsigned tag resolves to exactcc9e665. Actual5 assets downloaded; all4 app SHA256 sums/sizes/server digests, ZIP CRCs, platform/version/signing,3 Android ABIs and source-identical4 WAVs/licenses verified. Android debug signature verifies; release APK/AAB unsigned; iOS universal ARM64/x86_64 simulator/min15/no app signature/AlarmKit linkage, never IPA.
- Commands: `python build/qa/verify_release.py D:/AgentArtifacts/smart-shuffle-alarm/release-v0.1.0 --expected-sha cc9e665ee1a78691c1619a7ab198953f2d7d4bf5 --output build/qa/release-verification.json`, plus `inspect_android.py` and `inspect_ios.py` on that directory. Reports are local build outputs; public hashes/asset names are in [acceptance](ACCEPTANCE.md).
- Release notes retain generated content and add download/limitations guidance. Ticket9 closed as completed; milestone v0.1.0 closed, direct query has no open issues (summary count temporarily lags). All branches/future milestones preserved. Physical ringing/actual Apple delivery/Silent/Focus/OEM behavior remain **not tested**. Final documentation follow-up goes through required PR checks; application source/tag remain unchanged.

## 2026-12-05 - Main green; tagged prerelease gates running

- **GitHub integration-tested:** main quality47401090097, Android47401087972 and iOS47401087640 all succeeded at mergedcc9e665ee1a78691c1619a7ab198953f2d7d4bf5. Strict6-check branch protection and branch preservation verified. All implemented issues closed; release ticket9 remains open.
- **Git publication verified:** annotated v0.1.0 published at that exact merge using neutral contributor identity. [Tagged prerelease workflow47439859383](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47439859383) is running; publication requires quality, Android, iOS and API26/36/37 acceptance success. No published assets verified yet. Keep release ticket/milestone and goal open until actual tag/assets/checksums/platform audit passes.

## 2026-12-04 - Final platform gates pass; PR16 merged

- **Unit/integration-tested1b15c96:** quality47397327177 confirms144 Dart/27 Python/zero skips and clean format/analyze. **Emulator-tested:** device47397327193 confirms API26=26, API36=42, API37=50 successful checks, actual reboot/Direct Boot/8 positive API37 audio phases, cleared PINs and zero pending/cleanup errors.
- **macOS native/build-tested:** iOS47397327187 passes144 host tests, unsigned SDK26.5 simulator build and all5 named RunnerTests. Downloaded iOS/Android archives verified for CRCs/platform/architecture/version/minimum/signing claims; actual AlarmKit linkage and final bundled licensing checked. Physical ringing/actual Apple delivery remain not tested.
- **GitHub integration-tested:** all6 required checks pass; PR16 squash-merged ascc9e665ee1a78691c1619a7ab198953f2d7d4bf5. Merge tree equals verified1b15c96, feature branch preserved, author attribution is user/GitHub. Main quality47401090097/Android47401087972/iOS47401087640 are running. No release/tag yet; ticket9 remains open until actual prerelease/assets audit.

## 2026-12-04 - All Android acceptance passes; iOS job deadline corrected

- **Unit/integration-tested a5b3865:** quality47389803895 passes144 Dart and27 Python tests, zero skips, clean formatting/analysis. Android47389803732 passes host/native tests and all builds; downloaded archives verify min26/target37/compile37/version0.1.0+1, all3 ABIs/source WAVs, signed debug APK and unsigned release APK/AAB.
- **Emulator-tested a5b3865:** device47389805420 reports API26=26/26, API36=42/42, API37=50/50. Inspected reports confirm all checks true, zero pending/cleanup errors, reboot on all3, genuine locked-user fallback/post-unlock CE playback/PIN cleanup on36/37. API37 includes all8 positive routed/unmuted/default-policy audio observations. These are emulator results, not physical audibility.
- **macOS build-tested, native tests incomplete:** iOS47389803859/job145240574614 passes analysis,144 host tests and unsigned simulator build. Native tests are cancelled by the explicit30-minute job deadline; GitHub annotation confirms this exact reason. The job-level limit is now finite45minutes, preserving every test/assertion and the existing per-test limits. A fresh complete gate remains required. Issue41.
- Final source audit corrects contributor SDK guidance to37.0 and explicitly licenses fallback.wav/generated DP tone as original CC0 audio. All4 WAV headers verified4s/mono PCM16/22050Hz. Optional iOS importSound channel is unused by production picker imports; no stubbed core alarm path found. The optional final verifier-review delegate failed before returning and supplied no review result; no independent approval is claimed.
- No tag/release/merge yet. Next: all6 final-head gates, squash merge preserving branch, green main, test-gated authorized v0.1.0 prerelease, actual download/checksum/platform audit. Physical devices and actual Apple delivery/Silent/Focus remain not tested.

## 2026-12-04 - Locked routing proven; correlate teardown diagnostics

- **Emulator-tested API37,07155f1:** locked fallback becomes routed/unmuted on observation3; user remains locked. Custom CE playback then occurs after unlock with a routed/unmuted player. Cleanup clears the PIN and leaves zero pending alarms. The overall gate still fails on a historical mute diagnostic.
- The native journal records prior dismissal at17:30:03.962; the old player gets a full/reason0 mute at17:30:04.262 and releases at17:30:04.366. New CE activation is scheduled17:30:25.007. The rejected line belongs to the already-dismissed player's teardown, not the current activation.
- **Unit-tested:**27 helper tests pass. Only that known teardown form is classified separately when timestamped within2seconds after durable dismiss/snooze, before current activation and without an intervening ring. Active/pre-dismiss/unknown/uncorrelated errors remain fatal; current routed/unmuted playback is still required. Device timezone and epoch timestamps are handled, all raw diagnostics retained. Recorded post-unlock replay passes; full fresh runtime remains required. No native/Dart app or permission changes. Issue40.

## 2026-12-04 - Locked-user fallback observed; wait for output-route evidence

- **Emulator-tested API37,8cc7626:** bounded ADB recovery succeeds before and after the credentialed reboot (2 attempts each). The user remains locked while native generated fallback rings; foreground service and fallback journal checks pass. Cleanup clears the temporary PIN and leaves zero pending alarms. API26/API36 and quality/Android pass; iOS remained pending.
- The locked-ring audio check fails on its first snapshot because `deviceIds` is empty. The player is started/unmuted, default policy is active, focus is held and no hardening rejection is reported. This proves neither a rejected audio policy nor a valid output route. Post-unlock custom playback was not reached. Route-publication timing is an unverified hypothesis.
- **Unit-tested:**19 helper tests pass. A short bounded observation window now waits for positive current routing while retaining every raw snapshot; actual/unknown rejection, mute or override still fails immediately, and permanently missing routing still fails. No native/Dart app source or permission changed. Issue39; full API37 runtime/cleanup remains a required gate.

## 2026-12-04 - Merge branch-preservation setting verified

- **GitHub integration-tested:** repository auto-deletion of merged branches was enabled. Disabled only that setting to honor the requirement that branch deletions need explicit approval, then verified squash merge remains available and auto-deletion is false. No branch deletion, force push or check/protection relaxation occurred. The current CI commit is unchanged.

## 2026-12-04 - API37 audio passes; Direct Boot ADB reconnect corrected

- **Emulator-tested API37,7d2cc66:** joined import/native CRUD and six real audio observations pass: foreground, background, process death, snooze, missing-file fallback and reboot/unlock. Each audio observation confirms current routed/unmuted alarm playback with default policy. API26/API36 jobs also pass. Full API37 Direct Boot remains incomplete.
- The credentialed reboot then failed at `adb root` with connection closed. `wait-for-device` had returned before adbd's restart settled; immediate cleanup also encountered offline transport. The failed run does not prove locked playback or credential cleanup. It ran only on a disposable CI AVD.
- **Unit-tested:**15 Python tests pass, including6 new transport cases. The new helper retries only transient closed/offline/timeout errors inside a finite deadline, proves root with `id -u`, rejects denial/unknown failures, and attempts transport recovery before credential cleanup. Keyguard/screenshot readiness also retries missing XML without accepting stale dumps. No native/Dart app source or permission policy changed; all locked-user/playback/cleanup assertions remain required. Issue38; fresh full CI is required.

## 2026-12-04 - Corrected-head quality and target37 screens verified

- **Unit/integration-tested:** published7d2cc66 quality run47376901213 passes144 Dart tests with zero skips,9 Python parser tests, formatting and strict analysis. Downloaded machine report and full job log inspected. Android run47376901183 also passes. Remaining iOS/API26/API36/API37 checks are still pending; API37 has reached real emulator acceptance.
- **Emulator-tested API36, target37 app:** the screen capture initially failed on missing UIAutomator XML while direct inspection showed healthy home. The helper now retries transient dump/parse failures within its existing120-second deadline and removes only its own old XML before each attempt. Real rerun captures home, sounds and editor and returns home without saving; all3 images visually inspected. Source/min/target/package verified. No shared-emulator reboot, PIN or unrelated app changes.
- **Release guard unit tests:**6 isolated production-script cases pass with the publication subprocess mocked; rejects mismatched tag, stable publication, missing assets and ambiguous signing, while valid signed/unsigned prerelease fixtures produce verified-tag/prerelease flags and correct SHA256 sums. No real release exists. Fixes23-37 are verified under v0.1.0; PR16 is ready for manual review/merge, with all six required checks retained.

## 2026-12-04 - API37 exemption diagnostics misclassified by acceptance

- **Emulator-tested, f232319:** API26 run47372712963 passes26 checks; API36 passes42, including actual locked-user fallback, post-unlock custom playback and credential cleanup. Quality and Android build pass. iOS run47372712633 passes unsigned compilation and all five named RunnerTests; source declarations match the successful case names.
- API37 built and passed the joined import/native CRUD flow, then acceptance failed after background playback. Inspected audio evidence shows a routed `USAGE_ALARM` player, `state:started`, `mutedState:none`, default hardening policy and granted alarm exemption. Stable AOSP android-17.0.0_r2 confirms reason4=ALARM and "would be" diagnostics describe bypassed enforcement. The original blanket log check was incorrect; no production permission change is needed.
- **Unit-tested:** nine Python regressions cover the narrow exemption parser, actual/unknown blocking, missing or muted players, other UIDs, historical records and policy overrides. Replayed both real CI snapshots successfully. The required quality workflow now runs these tests. The full API37 lifecycle/reboot/Direct Boot scenarios still need a fresh emulator pass.
- **Artifact inspection:** f232319 Android CI archives have valid CRCs; debug APK signature verifies, release APK/AAB are unsigned, APK manifests confirm min26/target37/compile37/version0.1.0+1. Physical audibility and Apple delivery remain not tested. No merge or release yet.

## 2026-12-04 - iOS native gate passes; latest Android target corrected

- **macOS build/native-tested:** source41c801b run47364544095 passes144 host tests, unsigned simulator build and all five named RunnerTests. Inspected full log and retained xcresult artifact; simulator ZIP CRCs valid, ARM64/x86_64 Mach-O platform7, minimum15/version0.1.0+1, no app signature, actual AlarmKit framework linked. ZIP SHA256b4e543d03bbdce47c3c78a118ffb155ac75d560e8c9f530533602561b02a0b1c. Physical/actual Apple delivery remains not tested.
- Final requirement audit found target36 did not meet latest-stable instruction: official Android17 release16June2026 and stable SDK inventory establish API37. Compile/target now37, min26 preserved; installed only SDK platform37.0/build-tools37 alongside existing packages. No dependency/version or shared AVD changes. Issue36.
- **Build/unit-tested API37:** x64 debug APK builds94.6s, manifest confirms min26/target37; native JVM55 tests pass27s. Five hardening-evidence cases and seven workflow-evidence cases pass; Python/actionlint clean. New required API37 job uses SDK package37.0, asserts actual runtime API and all hardening/Direct Boot observations. Six main checks required, previous five retained.
- All former41c801b gates pass, but API37 runtime and fresh final-head gates are required before merge/release. API26/36 acceptance remains in CI. Current native service already matches documented API37 alarm exemption (exact access + USAGE_ALARM + mediaPlayback FGS); diagnostics will reject silent framework suppression.

## 2026-12-04 - macOS host-test deadline diagnosed

- Intel macOS run47361334149 acquired a runner and passed Xcode26.6/SDK26.5 guard and analysis. Host tests ended132 pass/12 fail before native compilation. The first failure is an explicit45s timeout in the multi-step CRUD test at app_flows_test.dart:82, after final delete confirmation; later guarded-pump errors cascade from that timed-out case. Same-source Linux quality passes144; its CRUD flow took8.294s.
- UI flows now have a finite120s whole-flow limit, preserving assertions and frame/IO wait bounds. Windows presentation/widget16-flow regression passes113s and scoped analysis is clean; actual macOS verification still required. Issue35. This is not a successful Swift compilation, and no gate was removed.
- Exact-source3cafad3 Android artifacts inspected: valid debug/release archives, debug signature verified, release APK/AAB unsigned, min26/target36/version0.1.0+1. Quality report144 and normal APK/home/library/editor readiness pass; source/platform details in project memory.

## 2026-12-04 - Direct Boot and live mobile online audio verified

- **Emulator-tested API36:** run47356556827/job145122527629 passed42/42, explicitly requested Direct Boot. Inspected RUNNING_LOCKED before and at generated fallback playback, RUNNING_UNLOCKED after unlock, actual CE playback on next activation, cleared temporary credential, zero pending/cleanup errors. API26 job145122527989 passed26/26 including reboot. Required evidence guard passed. Issue32 fix is runtime-verified.
- **Emulator integration-tested API36:** opt-in live_online_audio_test passed98s after build/install. Actual CC BY4.0 Commons Ogg download2176890 bytes, real mobile decoder, stored attribution/hash, offline-only cached native ring, protected cache, dismiss/history and played exclusion. Log device-live-online-installed-granted.log. HTTP was closed and discovery disabled before schedule. Initial run exposed truncated_response for automatic gzip; subsequent setup attempts correctly failed exact permission after Flutter removed its test package. Install matching built target, grant access and --no-uninstall then passed.
- Fixed HTTP transfer/decoded-length comparison with identity-only equality and unchanged wire/decoded size caps. Focused11 transport tests and full43-test online suite passed; scoped analysis clean. Issue33. No dependency change.
- iOS47356556864 cancelled before steps: hosted ARM pool could not acquire runner. Official GitHub runner reference confirms standard macos-26-intel; switch preserves SDK26+ compile and native tests. Issue34; execution pending refreshed CI. Source706f64c quality142/Android and both device gates pass, but macOS and final source checks remain required before merge/release.
## 2026-12-04 - Required Direct Boot scenario was skipped by runner shell isolation

- **Emulator-tested API36:** run47354068581/job145113796216 passed30 checks, including actual reboot/unlock, process-death playback, force-stop suppression and permission flows. Joined private-import/native-ring integration also passed. Downloaded evidence explicitly records requested.directBoot=false; this does not prove before-first-unlock delivery.
- Root cause: the emulator action launches each script line with a separate sh process, so direct_boot_args did not survive to the Python invocation. Pass --direct-boot through a GitHub expression on the invocation and independently validate the report includes both locked-user generated fallback and post-unlock custom playback. Issue32. **Unit-tested:** five exact workflow-validator cases pass, including rejection of the real skipped-scenario report; actionlint passes. Fresh runtime gate pending.
- Quality47354068546 passed142 host tests; Android47354068677 passed. iOS47354068727 remains queued at last inspection. Preserve all remaining gates before merge/release; no platform runtime claim follows from a merely green job without inspected evidence.
## 2026-12-04 - Correct CI recovery readiness and device timezone aliases

- API26 and36 jobs in run47346153203 failed after correctly verifying force-stop suppression. On explicit relaunch, a due alarm recovered into active playback; the QA script wrongly required home labels. Persisted active entry, played URI and foreground service support this diagnosis. Recovery readiness now accepts native/Flutter dismiss controls only at that step, then dismisses before the next scenario. Four synthetic readiness cases pass; suppression assertions unchanged. Issue30 tracks the QA defect.
- API26 also reported a timezone warning. Probe of pinned timezone0.10.1 default data rejected Etc/UTC and Etc/GMT names; full bundled data accepts them. AlarmService now initializes latest_all without a dependency update. Regressions verify Etc/UTC and both fixed-offset signs preserve wall time. Issue31 tracks the product fix.
- **Unit/integration-tested:** application+domain83 tests pass; full analysis clean; formatting and actionlint pass. **Emulator integration-tested API36:** the joined four-format/private-WAV native ring/dismiss/history/CRUD/fallback test passed77s, also asserting no timezone-unavailable startup warning. Earlier attempt failed correctly when app permission setup ran before package installation; grant-after-install rerun passed. Logs device-timezone-import-ring*.log.
- Prior latest-head quality141 and Android artifacts are green. New source must pass refreshed quality/device/macOS gates; actual reboot/locked-boot and Apple compilation remain open. No merge or release yet.

## 2026-12-04 - Imported private audio rings natively

- **Emulator integration-tested API36:** the joined importer/native test passed: production MP3/M4A/AAC/WAV decode preparation, private WAV copy, collection assignment, native exact schedule at the next safe minute, actual `ring` event matching the imported file URI, dismissal, actual history replay, then edit/deleted-file fallback/deletion. Command: `flutter test integration_test/app_flow_test.dart -d emulator-5554 --no-pub --timeout 180s`; test body52s after build/install. Log: build/qa/device-import-ring.log.
- The test observes native playback rather than accepting a scheduled URI as proof. Its three-minute bound accounts for minute-precision recurrence; native events are polled until a bounded deadline and cleanup dismisses playback before removing files.
- Existing latest-head quality run47344158956 passed. Actual reboot/locked-boot device CI and macOS compile/native/simulator gates still required; no release or merge yet.

## 2026-12-04 - Latest Android acceptance passes

- **Emulator-tested API36:** latest APK (SHA2568D3EAC258DA5FB966AD7D03733CF73EC61F6E04185744E629FBB5B1FCBC2C8F3) passed all28 expanded native checks on5554, including exact/notification revocation and grant, foreground/background delivery, true force-stop suppression, process death, native FGS, snooze/second activation, disabled one-shot snooze retention, dismiss and missing-file fallback. Result passed; zero pending entries and no cleanup errors. Earlier ANR-obstructed attempts remain failures; this later executed run supersedes them.
- Home, sounds and editor screenshots captured after real Flutter semantic readiness and visually inspected. Status-bar contrast corrected. README includes all three; screenshot navigation saves no alarm. Test installation reset this app's grants, so capture explicitly restored its exact/notification/full-screen access and refreshed before capture.
- **Emulator integration-tested:** `flutter test integration_test/app_flow_test.dart -d emulator-5554 --no-pub --timeout 120s` passed with production just_audio preparation of MP3/M4A/AAC/WAV, private-copy verification, collection assignment, alarm CRUD/OS reconciliation and deleted-file fallback. Test body15s after build/install. Generated compressed tones fully decode with FFmpeg; no production dependencies changed.
- Quality CI47341494436 and Android build47341494805 passed at1d90dca. Downloaded quality report confirms141 passes. Downloaded debug APK verifies signed; release APK and AAB are unsigned, archive checks pass, APK manifest min26/target36/version0.1.0+1 confirmed. Actual reboot/before-first-unlock device CI, macOS build/native tests and final release verification remain pending. Local shared emulator was never rebooted or assigned credentials.

## 2026-12-04 - Final integration quality and native unit gate

- **Unit/integration-tested:** quality CI run47338376119 succeeded for source85f0535; downloaded machine report confirms141 successful tests, zero skips, overall success. Author-only rewrite2684721 has an identical source tree. Refreshed CI follows the final native compile fix.
- **Unit-tested:** native JVM55 tests pass after public-SDK compile fixes:11 timeline,15 storage migration,2 locked audio policy,20 selection and7 revision. Command: `android/gradlew.bat ':app:testDebugUnitTest' '--console=plain' '-Pkotlin.compiler.execution.strategy=in-process' '--max-workers=2'`. Local commitfb65a88 uses ApplicationInfo.dataDir for legacy CE migration and Android-compatible JSON assertions.
- Online planning now enforces exclude-played, metadata/size/key/hash verification; durable cache metadata protects and records retained audio after catalog deletion, including disabled definition programs with snoozes. Five new integration regressions pass. Foreground iOS signals update active Flutter controls;16 presentation tests pass.
- Local combined run under memory pressure failed after129 passes due a45-second widget timeout and cascading harness guards. This is recorded as a failure; the exact-source CI141-test pass is separate evidence. Analysis clean, formatting62 files unchanged, actionlint and seven Python scripts pass.
- SDK/AVD migration is complete with preserved C: junctions. Primary emulator5554 reports boot complete;5556 remains owned elsewhere. Source and active build caches remain on SSD. Latest x64 APK build succeeded (SHA2568D3EAC258DA5FB966AD7D03733CF73EC61F6E04185744E629FBB5B1FCBC2C8F3). Expanded local acceptance stopped before delivery checks: recurring launcher/System UI ANR dialogs hid Flutter semantics. Those processes were preserved; no local acceptance pass is claimed.
- User-approved author-only force-with-lease replaced the two feature commits with neutral contributor identity; source trees are byte-identical and rollback bundle verified outside the repository. Public branch author/committer history contains only the user's identity and Smart Shuffle Alarm Contributors. Repository branding references removed. No global instruction/configuration or app-owned checkpoint refs were modified.
- Remaining: latest APK/emulator acceptance, verified screenshots, refreshed required API26/API36 and macOS gates, requirement audit, squash merge and authorized v0.1.0 prerelease. Physical-device behavior remains not tested. No release exists.

## 2026-12-04 - Reliability regression verification

- Draft PR16 remains open; current local fixes are not yet pushed. The previous CI snapshot6b64752 failed/cancelled; it does not validate these fixes.
- **Unit/integration-tested:** all133 host tests passed together (`flutter test --no-pub --concurrency=2 --reporter expanded`), including120 backend and13 presentation tests. Native JVM suite38 passed before Direct Boot changes.
- **Emulator-tested API36:** successful x64 debug build; real Dart selection program rings after ordinary process death, native FGS, snooze/second activation, disabled-one-shot retention, dismiss, missing-file fallback. All15 acceptance checks passed, cleanup zero pending. Physical-device audio remains **not tested**.
- Timezone/local-policy and backward-clock horizon fixes, revision-protected publication/retries, actual fallback history and cache tracking are implemented with regressions. Provider scoping and widget teardown fixes pass the full host suite. Follow-up audit issues25-28 (online eligibility/integrity/retention and iOS foreground signaling) are being fixed and require fresh regression evidence.
- **Integration-tested:** live permitted Commons download with saved attribution/hash and complete desktop FFmpeg decoding. Mobile online playback remains **not tested**.
- Direct Boot storage/migration is being integrated; new acceptance covers foreground/background, honest force-stop suppression and disposable-CI before-unlock fallback. API36 will run the latter routinely; API26 remains opt-in pending encryption support. New native code/build/runtime remains **not tested** until executed.
- User-authorized SDK/AVD migration is coordinated elsewhere. AVD move verified; SDK copy still underway. Android tooling stays idle until its verification finishes; source and active compiler caches remain on SSD. Full release/CI checks, verified screenshots, squash merge and authorized v0.1.0 prerelease remain pending.
- Detailed commands, artifact hash, failed experiments and resume steps are in project-memory/RESEARCH_LOG.md and RECOVERY_NOTES.md. Earlier sections below are historical checkpoints.

## 2026-12-04 — Integrated implementation; verification in progress

- [Draft PR #16](https://github.com/szakala-maka/smart-shuffle-alarm/pull/16), branch `feature/native-alarm-foundation`. All seven delegated tasks completed; root integrated their outputs. No prerelease/tag has been published.
- **Not tested (device behavior):** implemented native Android exact alarms/FGS/actions/reconciliation and all six frequencies via persisted 256-choice programs, iOS26+ AlarmKit plus iOS15-25 notification fallback, Drift/event/outbox services, Riverpod alarm/library/settings/history UI, validated imports/preview, online discovery/cache UI.
- **Unit-tested (module handoffs):** domain `flutter test test/domain` **51 passed**; application `flutter test test/application --reporter expanded` **22 passed**; online backend `flutter test --no-pub test/online --concurrency=1` **34 passed** before root integration additions. These are separate module results, not a passing integrated suite.
- **Integration-tested:** live `dart run tool/commons_smoke.dart` returned one compatible licensed Commons result. Live downloading and production decoder behavior remain **not tested**.
- Static checks: final `dart format --output=none --set-exit-if-changed lib test integration_test tool/commons_smoke.dart` checked **59 files, zero changes**; full `dart analyze` returned **No issues found**. Drift code generation and Python script compilation succeeded; `git diff --check` passed.
- Root added cache publication protection, actual played-event tracking, a shared cache/schedule gate, conservative orphan sweeping, actual fallback history identity, manual event replay, and smaller occurrence archives. Five new cache integration/cleanup tests await CI.
- UI has 13 presentation flows plus the first-alarm widget test. **Not tested:** widget runtime/layout; a local run failed with disk errno112 and another was stopped. The new cache-aware local run also failed on disk space and was stopped, not passed.
- Local first Android debug build **failed** after 13m41s on UI errors then being edited (unsupported Switch semanticLabel and nullable preview); those were fixed and full Dart analysis passed. No successful APK build or emulator ring is claimed.
- Workstation disk reached 124MB free. Only the root's exact failed-test temporary directory was cleaned; free space was then about 240MB. Shared AVDs/caches/processes were preserved. Heavy checks move to CI; API36 shared emulator5554 may receive the eventual CI APK, while emulator5556 remains untouched.
- Prepared pinned CI workflows for quality, Android debug/release APK/AAB + 17 JVM tests, iOS unsigned simulator build requiring SDK26+, API26/API36 emulator import/CRUD/codec/native ring/snooze/dismiss/fallback/reboot tests, and test-gated prereleases. New integration/host scripts are **not tested** until those runs execute.
- `main` branch protection was applied through the GitHub API: PRs, strict quality/platform/device checks and linear history. Fifteen feature issues and four version milestones exist. Tracker issue-link attempts failed because its tracker integration is unavailable; the PR linked successfully.
- Required next steps: push this integrated source, fix all CI failures, inspect emulator evidence and screenshots, verify local launch if resources permit, complete README screenshots, squash only after required checks pass, then tag/verify the authorized v0.1.0 prerelease. Physical-device ringing remains **not tested**; no signed IPA is possible without credentials.

## Bootstrap evidence

- Requirements: `docs/REQUIREMENTS.md` (the user's attached specification).
- Existing staged README and icon preserved. No commits or remotes existed at inspection.
- Flutter 3.50.1 stable / Dart 3.14.0 detected; pin this version throughout the repository and CI.
- Windows host: iOS compilation and physical-device ring behavior are **not tested**; macOS CI is required.
- GitHub CLI 2.83.2 downloaded into task temporary storage; existing Git credential helper used without storing credentials. Public repository created at https://github.com/szakala-maka/smart-shuffle-alarm and unauthenticated fetch returned HTTP 200 (**integration-tested**, commands: `python tool/github.py repo view ...`, PowerShell `Invoke-WebRequest`).
- Flutter's Android/iOS skeleton was generated. The required initial repository/green-CI gate was satisfied before UI implementation.
- Initial `main` commit `28f7c13` pushed; **integration-tested:** [quality CI run 47317773052](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47317773052) completed **success**, including format, strict analyze and all tests on Ubuntu. The UI gate is satisfied. Further work uses `feature/native-alarm-foundation`.
- **Unit-tested (bootstrap):** `flutter test test/domain` — 45 passed. **Integration-tested (bootstrap):** `flutter test test/data test/domain test/widget_test.dart` — 48 passed, including SQLite reconnect persistence/transaction rollback and the then-generated template smoke test. The template and its test have since been replaced.
- `dart run build_runner build` succeeded and generated the Drift schema. Full local analysis was attempted during concurrent application editing and found its not-yet-written export; no clean full-analysis claim is made yet.
- Android implementation and frequency hardening handed off; compilation/ring behavior **not tested**. Finite programs hold the last local sound after exhaustion; unlimited parity is correctly reported false.
- Verification claims use unit-tested / integration-tested / emulator-tested / physical-device-tested / not tested, with evidence.

## Task graph

| ID | Depends on | Owner / files | Acceptance / validation | Status |
| --- | --- | --- | --- | --- |
| INFRA | — | Root: packages, lockfile, CI, repository, docs/PROGRESS.md | Public repo verified; main CI green | Bootstrap passed; six protected PR checks configured |
| DOMAIN | — | Domain agent: lib/features/alarms/domain, lib/features/audio/domain, test/domain, docs/SHUFFLE.md | Seeded tests cover shuffle, recurrence/DST, planner and inheritance | Complete: 51 unit tests |
| ANDROID | — | Android agent: android/, docs/ANDROID.md | Native persisted exact alarms, foreground playback, actions, reboot/time reconciliation; APK/emulator checks by root | 55 JVM tests and final API26/36/37 full runtime acceptance pass at1b15c96 |
| IOS | — | iOS agent: ios/, docs/IOS.md | Apple source assessment; real local scheduling and honest limitations; unsigned build in macOS CI | Final native5/host144/unsigned simulator build pass; actual Apple delivery not tested |
| DATA | DOMAIN | Application agent: alarms/application, audio/data; root: Drift schema/platform bridge | Persistence and scheduling reconciliation integration tests | Integrated in passing 144-test host suite, including replay/revision/cache regressions |
| ONLINE | DOMAIN | Online agent/root: features/online, test/online, docs/ONLINE_AUDIO.md | Provider licensing and verified offline cache tests | 43 online tests and real API36 licensed download/offline ring pass |
| UI | INFRA, DATA | UI agent: presentation, main/app, widget tests | Alarm CRUD, theme/settings, active alarm, collections/import/history | 16 host widget flows and API26/36 native/import CRUD integration pass; screenshots inspected |
| QA | DOMAIN, ANDROID, IOS, DATA, UI | Root | Analyze/tests/build, emulator lifecycle tests; record device gaps | All6 final PR gates and exact merge main builds pass; downloaded CI archives inspected; physical devices unavailable |
| RELEASE | QA | Root | Passing tagged prerelease CI and verified artifacts | Complete: v0.1.0 atcc9e665, all7 tagged jobs pass, actual5 assets/4 hashes/platform/signing audited; final documentation PR follows |

## Platform contract v1

Method channel `org.smartshuffle/alarm`:

- `schedule`: `{entries: [...], alarms: [...]}`; atomically replace pending plans while preserving an active ring. Return permission/scheduling status.
- `status`: capability/permission map, active entry and pending count.
- `requestPermissions`, `openBatterySettings`, `openExactAlarmSettings`, `openNotificationSettings`, `openFullScreenSettings`.
- `events`: return durable native events; `ackEvents`: `{ids: [...]}` acknowledges only replayed events.
- `snooze` / `dismiss`: `{alarmId: string}`; operate on the active alarm.
- `importSound`: optional native validated import (root may use picker plugin instead).

Entry: `{id, alarmId, fireAtMs, label, soundUris: [string], snoozeMinutes: int|null, vibration: bool, snoozeSoundUris: [[string]], recurrence: {hour, minute, weekdays: [1..7], timeZone: string}, selectionProgram?}`. Times are absolute UTC milliseconds. Missing files must reach fallback. Native never invokes Dart to ring. Send **all definitions including disabled**; native retains existing snoozes while extending only enabled recurrence. `selectionProgram` belongs on definitions too. Android extracts one runtime program per alarm and strips duplicate entry copies.

Event: `{id, alarmId, occurrenceId, type: ring|snooze|dismiss|fallback|missed|manual, atMs, soundUri?, isSnooze, snoozeCursor, shuffleState?, actualSoundId?, selectedSoundId?, programId?, activation?}`. Selection is at **schedule time**, consumption/fallback at **ring time**. Actual sound identity wins playback history; dismiss/manual state describes the next choice. iOS reports frequency/platform limits explicitly. See `docs/SHUFFLE.md`, `docs/ANDROID.md`, and `docs/IOS.md` for the full program schema.

No worker edits package/lockfiles, shared progress, project-memory, Git index or another owner's files. Root integrates and validates. No subdelegation.
