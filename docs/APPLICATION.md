# Application and audio integration

Backend-only integration. Native Android/iOS ring behavior is outside this
module's unit-test evidence; no UI or emulator validation is implied here.

## Public API

Import `features/alarms/application/application.dart`:

```dart
final service = AlarmService(
  repository: AlarmRepository(database),
  platform: const MethodChannelAlarmPlatform(),
);
final subscription = service.snapshots.listen(handleSnapshot);
final initial = await service.initialize();
await service.refresh(); // resume, clock/timezone change, return from settings
await subscription.cancel();
await service.dispose(); // does not close the database or stop native playback
```

One service owns the mutation queue for one database. Do not construct multiple
live services for the same database. All mutators return `Future<AlarmSnapshot>`:

- `saveAlarm(Alarm)`, `deleteAlarm(id)`, `setAlarmEnabled(id, bool)`.
- `updateGlobalSettings(AlarmSettings)`, `setTheme('light'|'dark'|'system')`.
- `saveCollection(SoundCollection)`, `deleteCollection(id)`; saving a collection
  replaces its name/membership and supports both create and rename.
- `saveSound(Sound)`, `deleteSound(id)`, `updateSoundWeight(id, double)`.
- `snooze(alarmId)`, `dismiss(alarmId)`, `requestPermissions()`.
- `reselectSound(alarmId)` explicitly advances future selection, including manual
  frequency, without inventing playback or altering an active native occurrence.

`AlarmSnapshot` exposes immutable `alarms`, `sounds`, `collections`, `settings`,
`theme`, `timeZone`, `planned`, `history`, `shuffleStates`, `nativeStatus`,
`activeEntry`, and `pendingEntries`, plus `nextAlarmAt`, `schedulingPending`, and
`lastError`. Collections, state/history values, and nested native JSON cannot be
mutated. The broadcast stream does not replay its last value to new subscribers;
read `service.snapshot` for the latest value.

Invalid inputs/database failures throw. Native scheduling, event retrieval,
acknowledgement, status, and timezone-detection failures are surfaced through
`lastError`; durable edits remain saved and `schedulingPending` signals an
unresolved native schedule. A desired plan is not evidence that the OS accepted
it. The future UI must display permission and scheduling failures.

## Persistence, planning and event replay

`AlarmRepository` wraps the root-owned Drift document database and provides
typed `alarms()`, `sounds()`, `collections()`, `settings()`, `theme()`,
`history(alarmId)`, and `shuffleState(alarmId)`, plus `transaction()` and
idempotent `initialize()`. Initialization seeds gentle, bright, and pulse WAVs
and assigns their IDs globally only when global settings do not already exist.
Per-alarm null overrides inherit global values. Explicit empty sound assignments
mean fallback only.

| Document collection | Meaning |
| --- | --- |
| alarms, sounds, collections, settings | Configuration and last detected IANA zone |
| history, shuffle | Confirmed playback and state per alarm |
| events | Durable native event-ID deduplication ledger |
| occurrence_progress | Confirmed ring count per original occurrence |
| plans | Speculative AlarmPlan, including ring and snooze snapshots |
| occurrences | Versioned per-occurrence snapshots retained across replacements |
| outbox | Desired full native replacement, key schedule |
| deployed | Last successfully acknowledged native replacement |

An edit, availability refresh, plan snapshots, and desired outbox commit in one
SQLite transaction. Scheduling is attempted after that commit. Failure, denied
exact-alarm permission, or reported scheduling errors leave the outbox intact.
On restart, the existing outbox is retried before making a fresh horizon, unless
fresh native events supersede it. Scheduling is an idempotent replacement, so a
crash after native acceptance but before removing the outbox safely retries.
There is no background retry timer: retries happen on initialization, refresh,
and subsequent edits/permission flows.

Before each plan, the application refreshes online sound eligibility from
`online_cache`, `online_settings`, and `online_played`. An online sound requires
permitted license metadata, an unplayed provider/track identity when
`excludePlayed` is enabled, and a local file matching its durable cache key,
byte count, download cap, and SHA-256. Missing metadata and modified files become
unavailable before the outbox commits, including same-length PCM modifications
that still decode. Networking opt-in does not disable intact offline cache.
The injectable `soundAvailability` callback applies to other local sounds;
online integrity checks remain mandatory. No provider or HTTP call is involved.

Native events replay in native durable order. Each event's effects and ID commit
in one transaction before `ackEvents`; a crash or acknowledgement failure cannot
double-append history or advance shuffle state twice. A malformed event remains
unacknowledged, and later events wait behind it. If events cannot be read, native
replacement waits; user edits may still be saved with a pending outbox.

Only `ring` events append playback history. `snooze` is an action, and `fallback`
is diagnostic alongside a ring that already identifies the actual sound URI.
`dismiss` can advance a dismiss-frequency choice without inventing playback.
Native ring/dismiss `shuffleState` overlays take precedence over legacy
per-occurrence snapshots. Ring and snooze rings otherwise commit their matching
state snapshot, never the final planning cursor or projected history. Old
versions remain available when an
event arrives from a plan replaced during a scheduling crash. Actual fallback
identity overrides the planned choice. Native extension beyond the Dart horizon
records only confirmed playback identity and advances the activation counter;
it cannot reconstruct speculative choices Dart never made.

Consumed (`ring` or `missed`) one-shots become disabled. All extant definitions,
including disabled alarms, are sent so native code can preserve active rings and
pending snoozes while suppressing regular future rings. Resume never calls
native dismiss or cancels an active occurrence. Deleting a sound removes its
catalog entry without deleting a file that a native ring/snooze may still need.
`CacheAwareAlarmPlatform` resolves retained URIs through durable cache metadata
after catalog deletion, both for eviction protection and actual-played tracking.
Desired protection includes definition programs, so disabled alarms with pending
snoozes retain their other reachable cached choices even without regular entries.
Deleted collections leave a dangling assignment that resolves to fallback;
they do not silently substitute the global pool. Event IDs, history, occurrence
versions, and orphaned imported files currently have no automatic retention
policy; cleanup must account for native in-flight references.

## Timezone policy

`flutter_timezone` detects the device's IANA identifier at initialization and
each reconciliation/edit. `timezone` data is initialized at the application
boundary; the domain stays independent of Flutter.

- `AlarmRecurrence.timeZone == 'local'` (or `'system'`) follows the current device
  wall clock, including travel. Resolve the sentinel to the detected IANA zone
  before calling the domain planner. Keep the sentinel in stored definitions so
  Android can resolve it again after timezone broadcasts without Dart running.
- An explicit IANA zone, such as `Europe/Bucharest`, stays fixed when travelling.
- Store a one-shot's local calendar date unchanged; planned instants are UTC.
- DST gaps use the first valid local minute after the gap. Folds use the earlier
  instant once. Reconciliation replaces future plans after timezone changes.
- Detection failure retains the last persisted valid zone; first-install
  fallback is UTC with `lastError` and `timeZone` exposed to the UI.

## Native JSON

Channel `org.smartshuffle/alarm` receives the domain entry contract:

```text
{id, alarmId, fireAtMs, label, soundUris: [string], snoozeMinutes: int|null,
 vibration: bool, snoozeSoundUris: [[string]],
 recurrence: {hour, minute, weekdays: [1..7], timeZone, oneShotDate?},
 selectionProgram?: {...}}
```

`schedule` receives `{entries, alarms}`. Regular entries only belong to enabled
alarms; definitions include resolved playback settings and `enabled`. Selection
is at schedule time; native fallback and playback occur at ring time.
`events` provides `{id, alarmId, occurrenceId, type, atMs, soundUri?}` and may
include `snoozeCursor` (zero for the original ring). Older native implementations
without the cursor use the durable per-occurrence ring count. `ackEvents` receives
only committed IDs. Status supplies `activeEntry`/`activeEntries` and
`pendingEntries`, including snoozes, which drive the next-alarm display.

Every definition, including a disabled alarm with no regular entries, explicitly
carries `AlarmPlan.selectionProgram`. Each occurrence carries the same program.
The v1 program contains `id`, `frequency`, `everyN`, `mode`, `timeZone`,
`initialState`, `initialSoundUris`, precomputed `choices`, and `dailyChoices`.
Native events can report `programId`, `programIndex`, `activation`,
`selectedSoundId`, `shuffleState`, and `programExhausted`. These are retained in
the durable event ledger. `soundUri` identifies actual ring playback and wins
over the selected identity when native fallback was needed. For a dismiss,
`shuffleState.currentSoundId` is the next selected choice; the action's previous
playback URI must not overwrite it. Replay/reconciliation produces a fresh
program using confirmed state, not the speculative end of the old program.

## Import and preview

Import `features/audio/data/data.dart`. `SoundImporter().importSound()` invokes
the system `file_picker` for MP3/WAV/M4A/AAC, returns null on cancellation, or
returns a `Sound` to register with `service.saveSound(sound)`. It streams a
1-byte to 50-MiB bounded copy into application-support `imported_sounds`, checks
declared versus actual length, prepares the private copy using just_audio's
platform decoder, requires a positive decoded duration, then renames it into
place. Failed reads, unsupported codecs, size violations, and failed preparation
remove partial files. Source files are never removed. Tests can inject the
picker, decoder, directory, and size bound.

Decoder preparation validates platform readability and duration; it does not
decode every frame or prove that another native platform will play every file.
File existence/readability is checked again on reconciliation. Missing imported
files become unavailable and the domain/native chain reaches the bundled
fallback. Explicit Android library scanning is intentionally omitted.

`SoundPreviewService.play(sound)` supports bundled assets and local files through
just_audio. Its future completes when stopped/finished and propagates decoder
errors; `stop()`, `playerState`, and `dispose()` support preview UI lifecycle.
Preview uses media playback and does not alter native alarm state.

## Concurrent native actions

Android status provides `nativeRevision`. Reconciliation reads that revision before
fetching events, then publishes `expectedRevision` with the rebuilt plan. A native
transition during replay/planning returns `scheduleConflict` without changing the
native schedule. The service replays and replans up to three attempts; continuous
conflicts keep the saved edit and durable outbox pending for a later retry.

A ring records the actual successful URI/identity. A decoder fallback after playback
starts adds the replacement sound to history without another activation. Native
`retainedShuffleState` preserves a later manual/dismiss choice when a playback
callback arrives afterward. Planned occurrences never count as heard audio.

## Verification

Scoped commands: `dart analyze lib/features/alarms/application
lib/features/audio/data test/application` and `flutter test test/application`.
Tests use a fake native platform and actual in-memory/file-backed Drift SQLite.
Coverage includes CRUD/reopen persistence, inheritance, themes, collections,
weights, deleted-file fallback, commit-before-ack replay, snooze snapshots,
consumed one-shots, active/snooze preservation, durable outbox retry, permission
denial, serialization, timezone policy, malformed events, native state overlay,
manual reselection, program immutability, and importer bounds/cleanup.

**Unit-tested** (2026-12-04): `flutter test test/application --reporter expanded`
completed with **22 tests passed** using the fake native platform, real Drift
SQLite, and injected importer decoder. The earlier SQLite cleanup failure was
fixed by closing the Windows database before deleting its temporary directory.
`dart analyze lib/features/alarms/application lib/features/audio/data
test/application` completed with **No issues found**. Owned Dart files were
formatted with `dart format`.

**Integration-tested** (2026-12-04): `flutter test test/application test/online
--no-pub --concurrency=1 --reporter expanded` passed **72 tests**, including five
new cross-feature regressions with real files/SQLite and a fake native platform:
actual playback followed by exclude-played replanning, valid same-length PCM
mutation, absent metadata/size mismatch, catalog deletion plus retained-snooze
protection/played acknowledgment, and disabled definition-only program choices.
The PCM test decodes samples in-process; it does not exercise a platform codec.

Real system picker, native just_audio decoder/preview, native scheduling,
background/killed-app ringing, and iOS delivery are **not tested** by these
scoped tests. Parent-owned integrated checks establish their own evidence.

## Device codec verification

**Emulator integration-tested (API36, 2026-12-04):**
`flutter test integration_test/app_flow_test.dart -d emulator-5554 --no-pub --timeout 120s`
passed. Production just_audio prepared self-authored MP3, M4A, AAC and bundled WAV
private copies. The same test exercises collection assignment, alarm CRUD/native
reconciliation and deleted-file fallback. This does not automate the real picker
UI or prove every frame of every possible imported stream is decodable.

The later joined API36 run (`--timeout 180s`, build/qa/device-import-ring.log)
passed actual native playback of the private imported WAV: exact URI observed
in a durable ring event, then dismiss and committed history verified before
edit/deleted-file fallback/deletion. This closes the difference between decoder
preparation and native ring-time consumption of that imported file.

## Device timezone aliases

The application initializes timezone's full bundled IANA database. Android may
report `Etc/UTC` or an `Etc/GMT` identifier; the smaller default database in the
pinned dependency omits these entries. The full database retains their exact
wall-time meaning, including IANA's reversed Etc/GMT sign convention, without
changing dependency versions. Unknown identifiers still retain the previous
zone with an explicit warning. Application regressions cover Etc/UTC and both
fixed-offset directions.
