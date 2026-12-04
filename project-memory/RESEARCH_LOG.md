# Research Log

## 2026-12-04 - Direct Boot42, live mobile cached audio and runner capacity

- **Unit/integration-tested:** flutter test test/online --no-pub --concurrency=1 --reporter expanded passed43/43 in16s after the gzip fix; log build/qa/online-gzip-suite.log. Scoped analysis of HTTP code, its tests and the live integration file reports no issues.
- **Emulator-tested API36:** downloaded run47356556827 native-alarm-evidence-api36-4607f1bb4de28a847f3be1b61e69f68eef89c68a. All42 pass, requested.directBoot=true. Inspected actual generated native-fallback://self-made ring with activation1 while user dumps remain RUNNING_LOCKED before/at playback; later RUNNING_UNLOCKED and CE URI playback pass. temporaryCredentialCleared=true, remainingPending0, no cleanupErrors. API26 corresponding report passes26/26 including actual reboot. Unlike earlier green run47354068581, this really executed the locked-user scenario. Source706f64c; evidence directories build/qa/ci-device-706f64c-api{26,36}.
- **Emulator integration-tested API36:** new opt-in integration_test/live_online_audio_test.dart passed98s body, command flutter test integration_test/live_online_audio_test.dart -d emulator-5554 --no-pub --no-uninstall --timeout240s --dart-define=LIVE_COMMONS=true. Production Commons provider returned permitted CC BY4.0 Meydan Ogg2176890 bytes; mobile just_audio validated; SHA2560dedda0ebb1daedfa01b7e6bc2822cb3f0463de594218121b29932d9ed377ee3 and attribution stored. Closed HTTP/discovery before schedule; actual native ring URI matched private cache, protection refused removal, dismiss replay added correct history, online_played persisted, subsequent offline resolution excluded it. Log device-live-online-installed-granted.log. No shared reboot/PIN actions.
- Failed experiments: initial live test failed truncated_response during Commons metadata search. Pinned IOClient source shows automatic gzip decompression retains wire length; OnlineHttp now compares exact length only for identity while bounding declared and decoded bytes. Two added regressions plus existing truncation/bounds/cancellation tests pass11 total. Successful live rerun logged gzip metadata and unencoded media. Two permission-setup attempts then failed because Flutter3.50.1 defaults integration uninstall=true. Exact installed test target must precede grants; --no-uninstall keeps it. Do not treat those attempts as passing.
- iOS47356556864 cancelled without acquiring a runner/step. ci_logs reports hosted runner unavailable and macOS ARM capacity notice. Fetched official https://docs.github.com/en/actions/reference/runners/github-hosted-runners (2026-12-04) confirms macos-latest is ARM and macos-26-intel is standard Intel. Switch runner; retain SDK26+/build/RunnerTests gates. No Swift compile evidence yet. Issues33 HTTP and34 runner, no package/dependency changes.
## 2026-12-04 - API26 reboot evidence and offline prerelease guards

- **Unit/integration-tested, exact current source706f64c:** downloaded quality run47356556813 artifact test-report-4607f1bb4de28a847f3be1b61e69f68eef89c68a. Inspected machine events:142 nonhidden successful testDone records, zero skips, final done.success=true (56s). Artifact under build/qa/ci-quality-706f64c. Initial ad-hoc report reader encountered a JSON list in command output; corrected reader accepts only event objects. This was an inspection-script error, not a Flutter test failure.
- **Emulator-tested API26:** inspected downloaded native-alarm-evidence-api26-f02d1cb5d1919adb1dd5aad2e116ed4c1b0f0b83 from run47354068581. All26 checks passed, including actual reboot/unlock, remainingPending0, no failure/cleanup errors. Direct Boot intentionally false for API26. This is source3fe5f43 evidence; refreshed706f64c workflow is still running.
- **Unit-tested:** executed tool/publish_prerelease.py via runpy in six isolated task-temp directories with subprocess.run mocked: mismatched tag rejected, stable1.0 rejected, incomplete assets rejected, valid unsigned set accepted, valid signed set accepted, simultaneous complete signed/unsigned pairs rejected. Valid paths requested --verify-tag/--prerelease and generated four SHA256SUMS entries matching actual fixture bytes. No GitHub publication happened; this does not prove a built or released artifact.

## 2026-12-04 - API36 reboot confirmed; Direct Boot invocation defect

- Downloaded native-alarm-evidence-api36-f02d1cb5d1919adb1dd5aad2e116ed4c1b0f0b83 from run47354068581 and completed job145113796216 logs. The PR merge ref f02d1cb contains feature3fe5f43 over main28f7c13. **Emulator-tested:** all30 recorded checks pass, zero pending/cleanup errors, including reboot/unlock and joined imported-WAV ring integration. **Not tested by this job:** before-first-unlock; requested.directBoot is explicitly false.
- Job log shows each emulator script line invoked through its own /usr/bin/sh -c. The direct_boot_args assignment and conditional succeeded in different processes from the final Python invocation. Fix replaces transient shell variable with GitHub expression on that same invocation. New post-run validator requires requested.reboot and successful result, and requires both actual locked fallback/post-unlock custom playback checks when Direct Boot is selected. Issue32.
- **Unit-tested:** exact validator extracted from workflow, compiled and exercised against five reports: real ordinary reboot passes when Direct Boot optional; same report rejected when required; complete synthetic Direct Boot passes; missing post-unlock playback rejected; failed run rejected. actionlint passes. No Android app/native source changed; refreshed device CI remains required.
- Quality run47354068546 at3fe5f43 passed142 host tests (report inspected earlier); Android47354068677 passed. iOS47354068727 queued at inspection. User-approved identity cleanup already published, remote3fe5f43 confirmed, main unchanged. No repeated force-push necessary.
## 2026-12-04 - CI recovery assertion and omitted IANA aliases

- Retrieved completed job logs directly through GitHub jobs/logs API because gh run view --log-failed refused while the other matrix job was live. Run47346153203: API26 job145086264177 and API36 job145086263505 passed real foreground/background ring and stopped-package suppression, then both failed start_ready after explicit relaunch. Downloaded API26 failureSnapshot contains active QA alarm3, ringLogged=true, actual played gentle URI and running foreground playback service; events had been replayed/acknowledged. Expected overdue recovery was misclassified by home-only readiness. Patch permits exact native Dismiss/Flutter Dismiss alarm labels only in force-stop recovery mode; four synthetic tests pass, assertions during the stopped interval unchanged. Issue30.
- Failure UI also showed timezone warning. Direct Dart probe of pinned default timezone database: UTC/GMT accepted; Etc/UTC, Etc/GMT and Etc/GMT+2 rejected. latest_all accepts them, along with Etc/GMT-3; no package/version update. Initialize full data at application boundary. New service regression asserts timeZone, absent warning and actual UTC fire times for9:30 local in Etc/UTC, Etc/GMT+2 (11:30Z) and Etc/GMT-3 (06:30Z). Application/domain83 tests passed23s, full analysis clean. Issue31.
- **Emulator integration-tested API36:** updated device test (no timezone warning + real four-format imports/private WAV ring/dismiss/history/CRUD/deleted fallback) passed77s body after27.5s build/install, log device-timezone-import-ring-granted.log. First attempt failed schedulingPending as expected because setup tried granting before package existed; actual app install had no grant. Explicit grant after installation then same live test succeeded. Neither result bypasses permission-denial handling.
- Failed CI runs do not establish reboot/locked-boot success: they stopped earlier. Mac job remains queued. New source requires refreshed quality and platform gates. All changes remain in the project; author identity stays neutral.

## 2026-12-04 - Joined private import and native consumption

- Completion audit found earlier import and native delivery checks were separate; prior importer integration deleted the file before any ring. Added a joined regression rather than interpreting scheduled URI as delivery proof.
- **Emulator integration-tested API36:** `flutter test integration_test/app_flow_test.dart -d emulator-5554 --no-pub --timeout 180s` passed52s body after47.3s build/install. Real MP3/M4A/AAC/WAV preparation, private WAV copy+collection, exact schedule at minute boundary, native event `type=ring` with soundUri equal imported.uri, service.dismiss clearing active state and history containing imported sound ID. Then reschedules same definition with a new future time and verifies edit/deleted-file fallback/delete. Cleanup dismisses and removes pending schedule before files. Log build/qa/device-import-ring.log.
- Three-minute test timeout covers next safe minute; trigger derived from now+75s gives15-75s publication margin. No production code/dependencies changed. Scoped integration analysis, formatting and actionlint passed.

## 2026-12-04 - Expanded API36 acceptance, codecs and inspected artifacts

- **Emulator-tested API36:** latest production x64 APK SHA2568D3EAC258DA5FB966AD7D03733CF73EC61F6E04185744E629FBB5B1FCBC2C8F3 passed28/28 checks in `python tool/android_acceptance.py --serial emulator-5554 --apk <task-apk> --output build/qa/local-android-final.json`. Verified DP capability/status, exact/notification revocation/regrant, foreground/background ring, stopped-package suppression, process-kill ring/FGS, snooze timing/activation2, disabled one-shot snooze retention, dismiss and missing-file fallback. Result passed, no cleanupErrors, remainingPending0. Earlier readiness/ANR failures are superseded by this later executed pass, not erased.
- **Emulator integration-tested:** `flutter test integration_test/app_flow_test.dart -d emulator-5554 --no-pub --timeout 120s` passed (test body15s after68.9s build plus install). Real just_audio prepared self-authored MP3/M4A/AAC and WAV private copies. Same flow tests collection, CRUD/native reconciliation and deleted-file fallback. Compressed fixture generator uses local FFmpeg to fully decode each stream before embedding; generated Dart is test-only. This does not automate picker UI or verify every frame of arbitrary user audio.
- Three real API36 screenshots captured with semantic readiness and visually inspected: alarm home, sound library, editor. Navigation saves no alarm. Installing test/production targets reset app grants in this local run; capture explicitly regranted our app's permissions and refreshed. Prior warning state was accurate permission-denial guidance, not a fictional successful schedule.
- **CI quality:** run47341494436 at1d90dca passed141 tests (downloaded machine report done.success=true). **CI Android build:** run47341494805 passed debug/release APK/AAB and native tests. Inspected downloaded artifacts on HDD: all archives valid; signed debug APK verified with apksigner; unsigned release APK correctly fails signature verification; AAB has no signature entries. APK manifests show applicationId org.smartshuffle.smart_shuffle_alarm, min26, target36, version0.1.0/code1. Artifact hashes: debug951671696d3ef854bce9d5f5e7eaabff243f59987942de8c540488b658f3aa46; unsigned APKd99da96633e97576ef2916667f737ee18a3f55c627189d11ca8d75fe41a644d8; AABa2e7b6b7778ba61369ec7b2e9fd1c9a65767f65ee198b2e5f2116e6da2d172eb. Inspection log build/qa/android-artifact-inspection.json. These are CI artifacts, not released assets.
- Repo metadata rechecked: PUBLIC, MIT, main, requested description and all9 topics. Unauthenticated repository fetch returned HTTP200. Full requirement-to-evidence audit added in docs/ACCEPTANCE.md; actual reboot/locked boot and macOS compile/native/simulator gates remain open.

## 2026-12-04 - Latest APK builds; shared-emulator UI obstructed

- **Build verified:** `flutter build apk --debug --target-platform android-x64 --no-pub` succeeded in112.9s after public-API fixes. Task artifact APK SHA2568D3EAC258DA5FB966AD7D03733CF73EC61F6E04185744E629FBB5B1FCBC2C8F3.
- Expanded non-reboot local acceptance on5554 failed before native delivery checks. Initial am start -W returned Status:timeout while the same process was foreground/healthy; changed readiness to observe that launch's semantic labels for120s. Second executed run found recurring Quickstep and System UI ANR dialogs over the rendered app and timed out. Captured screenshot/UI XML/dumps; chose Wait rather than killing system processes. This is environmental obstruction evidence, not a passing acceptance result and not proof of an app crash. Use disposable CI for remaining delivery/reboot/locked-boot scenarios.
- Branding cleanup authored under neutral contributor identity and native public-API fixes pushed through feature headee137b8. All branch author/committer identities verified: original user plus neutral contributors only. Exact word scans found no requested tool branding in current repository prose. Internal managed checkpoint refs were not rewritten.

## 2026-12-04 - Exact-source CI141 and native55 confirmed

- Downloaded quality artifact for run47338376119. Machine report has141 nonhidden successful testDone events, zero skipped and done.success=true. Source85f0535; author-only replacement2684721 has identical tree. Local full run under heavy memory contention failed after129 passes at45-second widget timeout; subsequent guard conflicts cascaded. Do not label that local run passed or weaken assertions based on resource contention.
- **Unit-tested:** native JVM55 pass (11 timeline/15 storage/2 audio policy/20 selection/7 revision), XML inspected, zero failures. Production compile initially failed on nonpublic Context/AppInfo CE accessors; public SDK javap confirmed ApplicationInfo.dataDir and deviceProtectedDataDir only. App default storage remains CE, so lazy legacy path uses dataDir/files after unlock. JSONObject.similar also absent from Android compile API; complete codecValue map comparison preserves meaningful migration assertions. Final command log build/qa/native-unit-tests-verified.log, exit0; local fixfb65a88.
- **User instruction:** remove tool branding and assistant commit identities. Author/committer-only rewrite prepared with commit-tree, every tree matched and git bundle verify passed. User explicitly approved force-with-lease. Remote2684721 replaces85f0535; main unchanged. Neutral identity Smart Shuffle Alarm Contributors; original user-authored commits preserved. Global settings and app-owned internal checkpoint refs remain outside cleanup scope.
- **Scoped integration-tested:** final online worker reports72 passing backend/cache tests including5 new real-file/SQLite cases; planning excludes played audio and modified cache bytes, restores eligibility when policy allows, protects/marks retained snooze playback after catalog deletion and definition-only program choices. Mobile codec/runtime still separate.

## 2026-12-04 - Foreground signaling and Direct Boot source handoffs

- **Unit/integration-tested:** iOS-signal delegate ran `flutter test --no-pub test/widget_test.dart test/presentation`:16 passed in65s. New native_signal_test has3 passing host tests: resumed ring from editor to active controls, idempotent event replay/action clear, deterministic old-read race and20-signal burst coalescing into2 refreshes, pending-refresh disposal/remount, and no timer reconciliation. Targeted analysis and whitespace passed. Swift compilation/native callback execution remain **not tested**.
- Android DP source handoff contains55 authored JVM tests (20 selection/11 timeline/7 revision/15 migration/2 audio policy); no new native execution while SDK is moving. Local commit da85038 records source and acceptance. Normal reboot and API36 real before-unlock fallback are required CI scenarios; local shared emulators are never rebooted or assigned credentials.
- Parent added `tool/ios_native_tests.py` to select an available iPhone simulator iOS26+ and execute existing RunnerTests with unsigned xcodebuild after Flutter simulator build. Python py_compile and actionlint passed; actual macOS run is pending. Android acceptance also now checks permission revocation/regrant, foreground/background delivery and true force-stop suppression.

## 2026-12-04 - Full host checkpoint and workflow lint

- **Unit/integration-tested:** `flutter test --no-pub --concurrency=2 --reporter expanded` passed **133 tests**, zero failures in1m43s. This includes all120 backend tests plus13 presentation tests before the subsequent online-eligibility and iOS-signal fixes. Log: task-local build/qa/host-tests.log.
- Widget fixtures now create/dispose real SQLite services through tester.runAsync and unmount providers before disposal. The nested importer regression verifies the provider dependency declarations. Final scoped widget run also passed13/13 in1m06s.
- `dart analyze` returned No issues; formatting60 Dart files reported zero changes. Python py_compile passed six operational scripts. Task-local actionlint1.7.12 validated all GitHub workflows, exit0. Memory strict audit passed without warnings after distinguishing projected plan terminology from speculation.
- Read-only requirements audit found additional integration defects: online exclude-played/integrity were bypassed during subsequent planning, retained cache protection depended on catalog membership, and foreground iOS delivery did not signal Flutter. Issues25-28 track fixes; these are not covered by the133-test checkpoint until new regressions run.

## 2026-12-04 - Reliability and integrated host verification

- **Unit/integration-tested:** `flutter test test/domain test/application test/data test/online --no-pub --concurrency=1 --reporter expanded` passed **120 tests**, exit0. Covers publication conflicts/retry bounds, actual decoder fallback history without extra activation, retained next choice, cache protection and played fallback tracking. Log: task-local `build/qa/backend-tests.log`.
- **Unit-tested:** `android/gradlew.bat ':app:testDebugUnitTest' '--console=plain' '-Pkotlin.compiler.execution.strategy=in-process' '--max-workers=2'` passed38 JVM tests before Direct Boot:20 selection,11 timeline,7 revision. A test initially lost explicit JSON null through JSONObject(Map); using copyJson preserved the expected snapshot. PowerShell dotted Gradle properties require quoting.
- **Emulator-tested API36:** `python tool/android_acceptance.py --serial emulator-5554 --apk <task-artifact.apk> --output build/qa/local-android-acceptance.json` passed all15 recorded checks, with zero pending entries after cleanup. Real Dart planner fixture; process killed before ring (not force-stop), native FGS, activation1, one-minute snooze/activation2, disabled-one-shot retention, dismiss and missing-file fallback. Worktree x64 debug APK SHA256:6FF9FC180DBE9E1AED59563AD648B4E3C5996E8A6089216CF648AA2673490A7F. This predates Direct Boot and is not a release artifact.
- **Not tested yet:** Direct Boot before first unlock, reboot on the shared emulator, physical devices, Swift/iOS build. Reboot/PIN checks are restricted to disposable CI emulators; shared local emulator data is preserved.
- **Presentation investigation:** initial full flow run passed6 and failed6. First startup-retry timeout came from disposing a service inside fake async teardown; later failures cascaded. Nested importer test exposed alarmSnapshotProvider missing dependency declaration for the overridden alarmServiceProvider, causing the default database/path_provider to open. Dependency declarations fixed for snapshot and online providers; isolated startup and nested-import regressions passed. Full widget suite still pending.
- **Integration-tested, live transport and desktop decoder:** `dart run tool/commons_smoke.dart --download <task-audio-directory> beep` downloaded2176890 bytes of permitted CC BY4.0 Commons audio (page89446305), stored attribution and SHA2560dedda0ebb1daedfa01b7e6bc2822cb3f0463de594218121b29932d9ed377ee3. ffprobe reported Vorbis44.1kHz stereo57.783560s; `ffmpeg -v error -i <file> -f null NUL` decoded the whole file, exit0. Earlier bird query's accepted result exceeded20MiB and was rejected; bell had no permitted result; a separate query returned a truncated response and failed. None was bypassed. This does not verify mobile just_audio/cache playback.
- **Static:** direct SDK `dart analyze` returned No issues after initial source integration; final rerun required after subsequent provider/UI/smoke changes. Screenshot home-ready.png was observed only after semantic readiness; earlier home.png was white splash and is not product evidence.

## 2026-12-04 — Integrated implementation checkpoint

- **Unit-tested at module handoff:** domain `flutter test test/domain`51 passed with selection programs; application `flutter test test/application --reporter expanded`22 passed; online backend `flutter test --no-pub test/online --concurrency=1`34 passed. Root integration changes after these results must pass the final combined suite.
- Full direct Dart SDK `dart analyze` returned No issues after main/online integration. `dart format --output=none --set-exit-if-changed lib test integration_test tool/commons_smoke.dart`59 files, zero changes. Python py_compile passed for six operational scripts; git diff --check passed.
- **Integration-tested (live search only):** `dart run tool/commons_smoke.dart` succeeded with one compatible licensed Commons result; no live audio download/production decoder verification claimed.
- First `flutter build apk --debug --target-platform android-x64` failed after13m41s on UI Switch semanticLabel/nullable preview source then actively being edited. Those errors were fixed and static analysis passed; no successful platform build claimed.
- UI widget run and root cache-aware test run failed with Windows errno112 while copying Flutter test dill files. Root stopped only the precisely matched root test processes and removed their exact known temp directory. Further heavy local checks were stopped. This is a resource failure, not a pass and not proof of test correctness.
-17 JVM native selection tests, five root cache-boundary/orphan tests,14 widget flows, device importer/codec/CRUD and killed-process/snooze/dismiss/fallback/reboot scripts are prepared but runtime not tested. CI workflows cover Android26/36 and macOS SDK26+; the first iOS run47320088483 was still queued.
- Main bootstrap CI47317773052 and PR bootstrap quality CI47320088455 succeeded for their exact earlier snapshots. These do not validate the final integrated source.
- Official Android release page and SDK repository feed fetched: highest stable numeric platform in feed36, matching pinned Flutter3.50.1 default and host SDK. Source: https://developer.android.com/about/versions and https://dl.google.com/android/repository/repository2-1.xml .
- Source policies/limits: actual playback identity beats selected identity; dismiss/manual state points to next choice; finite selection programs hold last local sound on exhaustion; iOS notification horizon/custom sound/Focus limits remain documented in platform docs. Physical devices not tested.

## 2026-12-04 — Bootstrap verification

- **Unit-tested:** `flutter test test/domain` — 45 passed (domain worker), covering all shuffle modes/frequencies, changed/empty/unavailable pools, inheritance, planner snapshots, daily stability, smart recency, weight distribution, recurrence and DST.
- **Integration-tested:** root `flutter test test/data test/domain test/widget_test.dart --reporter compact` — 48 passed. Includes two real SQLite tests for reconnect persistence/collection isolation and transactional rollback. The widget test exercises only Flutter's generated template.
- `dart analyze lib/features/alarms/domain lib/features/audio/domain test/domain` — no issues (domain worker). Full analysis during active application edits found its unfinished export; do not treat as clean whole-project analysis.
- `dart run build_runner build` — succeeded, generated committed Drift schema.
- `flutter --version`, `dart --version`, `flutter doctor -v`: Flutter3.50.1 stable, Dart3.14.0, JDK17, SDK36, two API36 emulators. Xcode unavailable on Windows; physical devices not tested.
- `python tool/github.py repo view ...` reports PUBLIC; unauthenticated PowerShell web fetch returned HTTP200. `git push -u origin main` succeeded at bootstrap SHA in CURRENT_STATE. CI run: https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47317773052 — result not yet verified.
- Initial Android debug build started; no successful build/emulator ringing claim yet.

This file records experiments, observations, investigations, literature checks, evidence, failures, and interpretation.

Do not use this file for untested brainstorming. Put untested ideas in `HYPOTHESIS_LAB.md`.

Do not use this file for final current truth. Promote supported conclusions into `CURRENT_STATE.md` only when warranted.

## Entry template

```md
## RES-YYYY-MM-DD-001 - Short title

- date:
- question:
- hypothesis / expectation:
- method:
- inputs / sources:
- result:
- interpretation:
- confidence: high | medium | low
- limitations:
- changed my mind about:
- next test:
- related hypotheses:
- related decisions:
- should update current state?: yes | no | unsure
- human_brief_update: yes | no
- human_brief_reason:
```

## Research entries

Add the first project-specific research entry when an experiment, investigation, observation, source check, or failed attempt teaches something worth preserving.
