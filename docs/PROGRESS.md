# Progress

## 2026-12-04 — Phase 0 in progress

- Requirements: `docs/REQUIREMENTS.md` (the user's attached specification).
- Existing staged README and icon preserved. No commits or remotes existed at inspection.
- Flutter 3.50.1 stable / Dart 3.14.0 detected; pin this version throughout the repository and CI.
- Windows host: iOS compilation and physical-device ring behavior are **not tested**; macOS CI is required.
- GitHub CLI 2.83.2 downloaded into task temporary storage; existing Git credential helper used without storing credentials. Public repository created at https://github.com/szakala-maka/smart-shuffle-alarm and unauthenticated fetch returned HTTP 200 (**integration-tested**, commands: `python tool/github.py repo view ...`, PowerShell `Invoke-WebRequest`).
- Flutter's Android/iOS skeleton generated; generated counter UI is not a delivered feature. UI implementation is gated on public repository and green CI.
- Initial `main` commit `28f7c13` pushed; **integration-tested:** [quality CI run 47317773052](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47317773052) completed **success**, including format, strict analyze and all tests on Ubuntu. The UI gate is satisfied. Further work uses `feature/native-alarm-foundation`.
- **Unit-tested:** `flutter test test/domain` — 45 passed; scoped domain analysis — no issues. **Integration-tested:** `flutter test test/data test/domain test/widget_test.dart` — 48 passed, including SQLite reconnect persistence and transaction rollback. Widget test currently covers only the generated template.
- `dart run build_runner build` succeeded and generated the Drift schema. Full local analysis was attempted during concurrent application editing and found its not-yet-written export; no clean full-analysis claim is made yet.
- Android implementation handed off. Compilation/ring behavior **not tested** yet; native conditional shuffle parity is still unfinished and capability is reported false.
- Verification claims use unit-tested / integration-tested / emulator-tested / physical-device-tested / not tested, with evidence.

## Task graph

| ID | Depends on | Owner / files | Acceptance / validation | Status |
| --- | --- | --- | --- | --- |
| INFRA | — | Root: packages, lockfile, CI, repository, docs/PROGRESS.md | Public repo verified; main CI green | Initial quality gate complete; native build workflows prepared |
| DOMAIN | — | Domain agent: lib/features/alarms/domain, lib/features/audio/domain, test/domain, docs/SHUFFLE.md | Seeded tests cover shuffle, recurrence/DST, planner and inheritance | Complete: 45 unit tests |
| ANDROID | — | Android agent: android/, docs/ANDROID.md | Native persisted exact alarms, foreground playback, actions, reboot/time reconciliation; APK/emulator checks by root | Implemented; integration pending |
| IOS | — | iOS agent: ios/, docs/IOS.md | Apple source assessment; real local scheduling and honest limitations; unsigned build in macOS CI | Ready |
| DATA | DOMAIN | Application agent: alarms/application, audio/data; root: Drift schema/platform bridge | Persistence and scheduling reconciliation integration tests | In progress |
| ONLINE | DOMAIN | Online agent: features/online, test/online, docs/ONLINE_AUDIO.md | Provider licensing and verified offline cache tests | In progress |
| UI | INFRA, DATA | UI agent: presentation, main/app, widget tests | Alarm CRUD, theme/settings, active alarm, collections/import/history | In progress after green CI |
| QA | DOMAIN, ANDROID, IOS, DATA, UI | Root and review delegates | Analyze/tests/build, emulator lifecycle tests; record device gaps | Pending |
| RELEASE | QA | Root | Passing tagged prerelease CI and verified artifacts | Pending |

## Platform contract v1

Method channel `org.smartshuffle/alarm`:

- `schedule`: `{entries: [...], alarms: [...]}`; atomically replace pending plans while preserving an active ring. Return permission/scheduling status.
- `status`: capability/permission map, active entry and pending count.
- `requestPermissions`, `openBatterySettings`, `openExactAlarmSettings`, `openNotificationSettings`.
- `events`: return durable native events; `ackEvents`: `{ids: [...]}` acknowledges only replayed events.
- `snooze` / `dismiss`: `{alarmId: string}`; operate on the active alarm.
- `importSound`: optional native validated import (root may use picker plugin instead).

Entry: `{id, alarmId, fireAtMs, label, soundUris: [string], snoozeMinutes: int|null, vibration: bool, snoozeSoundUris: [[string]], recurrence: {hour, minute, weekdays: [1..7], timeZone: string}}`. Times are absolute UTC milliseconds. A missing file must reach bundled fallback. Native code must not invoke Dart to ring. `alarms` are enabled alarm definitions for extending scheduling after the finite shuffle horizon. Use per-alarm Android alarm-clock PendingIntents; persist the entire plan and rearm after each consumption.

Event: `{id, alarmId, occurrenceId, type: ring|snooze|dismiss|fallback|missed, atMs, soundUri?}`. Selection is at **schedule time**, native fallback/consumption is at **ring time**. iOS reports unsupported exact shuffle frequencies rather than claiming parity.

No worker edits package/lockfiles, shared progress, project-memory, Git index or another owner's files. Root integrates and validates. No subdelegation.
