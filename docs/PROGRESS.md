# Progress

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
- `main` branch protection was applied through the GitHub API: PRs, strict quality/platform/device checks and linear history. Fifteen feature issues and four version milestones exist. T3 issue-link attempts failed because its tracker integration is unavailable; the PR linked successfully.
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
| INFRA | — | Root: packages, lockfile, CI, repository, docs/PROGRESS.md | Public repo verified; main CI green | Initial quality gate complete; native build workflows prepared |
| DOMAIN | — | Domain agent: lib/features/alarms/domain, lib/features/audio/domain, test/domain, docs/SHUFFLE.md | Seeded tests cover shuffle, recurrence/DST, planner and inheritance | Complete: 51 unit tests |
| ANDROID | — | Android agent: android/, docs/ANDROID.md | Native persisted exact alarms, foreground playback, actions, reboot/time reconciliation; APK/emulator checks by root | Implemented; integration pending |
| IOS | — | iOS agent: ios/, docs/IOS.md | Apple source assessment; real local scheduling and honest limitations; unsigned build in macOS CI | Implemented; macOS job queued |
| DATA | DOMAIN | Application agent: alarms/application, audio/data; root: Drift schema/platform bridge | Persistence and scheduling reconciliation integration tests | Implemented: 22 module tests; final integration pending |
| ONLINE | DOMAIN | Online agent/root: features/online, test/online, docs/ONLINE_AUDIO.md | Provider licensing and verified offline cache tests | Implemented: 34 baseline tests/live search; final integration pending |
| UI | INFRA, DATA | UI agent: presentation, main/app, widget tests | Alarm CRUD, theme/settings, active alarm, collections/import/history | Implemented, static checks clean; runtime pending |
| QA | DOMAIN, ANDROID, IOS, DATA, UI | Root | Analyze/tests/build, emulator lifecycle tests; record device gaps | In progress |
| RELEASE | QA | Root | Passing tagged prerelease CI and verified artifacts | Pending |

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
