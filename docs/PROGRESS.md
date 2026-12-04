# Progress

## 2026-12-04 — Phase 0 in progress

- Requirements: `docs/REQUIREMENTS.md` (the user's attached specification).
- Existing staged README and icon preserved. No commits or remotes existed at inspection.
- Flutter 3.50.1 stable / Dart 3.14.0 detected; pin this version throughout the repository and CI.
- Windows host: iOS compilation and physical-device ring behavior are **not tested**; macOS CI is required.
- GitHub CLI absent from initial PATH. Authentication/repository creation and CI remain **not tested**.
- Flutter's Android/iOS skeleton generated; generated counter UI is not a delivered feature. UI implementation is gated on public repository and green CI.
- Unblocked work: pure Dart domain, native platform implementation, CI configuration, documentation and tests.
- Verification claims use unit-tested / integration-tested / emulator-tested / physical-device-tested / not tested, with evidence.

## Task graph

| ID | Depends on | Owner / files | Acceptance / validation | Status |
| --- | --- | --- | --- | --- |
| INFRA | — | Root: packages, lockfile, CI, repository, docs/PROGRESS.md | Public repo verified; main CI green | In progress |
| DOMAIN | — | Domain agent: lib/features/alarms/domain, lib/features/audio/domain, test/domain, docs/SHUFFLE.md | Seeded tests cover shuffle, recurrence/DST, planner and inheritance | Ready |
| ANDROID | — | Android agent: android/, docs/ANDROID.md | Native persisted exact alarms, foreground playback, actions, reboot/time reconciliation; APK/emulator checks by root | Ready |
| IOS | — | iOS agent: ios/, docs/IOS.md | Apple source assessment; real local scheduling and honest limitations; unsigned build in macOS CI | Ready |
| DATA | DOMAIN | Root: Drift, platform bridge, application services | Persistence and scheduling reconciliation integration tests | Pending |
| UI | INFRA, DATA | Root or next delegate: presentation | Alarm CRUD, theme/settings, active alarm, collections/import/history | Gated |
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
