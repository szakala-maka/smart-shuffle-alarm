# Android native alarms

## Implementation and verification

The Android ring path is Kotlin and does not start Flutter or call Dart. `AlarmEngine` owns transitions, `NativePlanStore` writes an `AtomicFile` snapshot, `AlarmReceiver` consumes exact alarms and handles system changes, and `AlarmPlaybackService` owns audio, vibration, wake locks and the foreground notification. `ActiveAlarmActivity` provides native snooze/dismiss controls over the lock screen. `NativeAlarmTimeline` handles recurrence with injectable time and device zone; `NativeStateRevision` guards optimistic schedule publication independently of Android APIs.

**Verification (2026-12-04):** final PR source1b15c96 passes55 native JVM tests in
[Android CI47397327171](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327171).
[Emulator acceptance47397327193](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327193)
passes API26/36/37 checks26/42/50, including actual reboot, locked-user generated
fallback and custom CE audio after unlock. All eight API37 audio phases show
current routed, unmuted alarm players under normal policy. Compile/target are37
with min26 retained. Physical audible/vibration and OEM behavior remain not
tested. See [acceptance](ACCEPTANCE.md) and [progress](PROGRESS.md) for exact
sources and release verification.

## Scheduling and persistence

- Minimum API 26; compile/target API 37 (stable SDK package `37.0`). Java/Kotlin JVM target 17. Gradle is limited to two workers and a 2 GB Java heap to bound build resource use.
- `AlarmManager.setAlarmClock()` arms the earliest pending occurrence for each alarm ID. Each alarm has its own immutable explicit broadcast `PendingIntent`, distinguished by a URI containing the alarm ID; hash collisions cannot overwrite another alarm.
- A complete schedule snapshot is validated before replacement. Regular pending plans are replaced, while active rings are retained. Native snoozes survive replacement for every alarm still present in definitions, including disabled one-shots. Deleting a definition cancels its pending snoozes. Editing one alarm does not clear unrelated active or snoozed alarms.
- Only changed per-alarm OS targets are replaced during schedule/action transitions. App resume and system reconciliation rearm all pending per-alarm targets because process death, restart or grant changes can invalidate OS state. Definitions with no future entries cause their former OS target to be canceled.
- The native store is `files/native_alarm_plan_v1.json` in device-protected app storage: `/data/user_de/0/org.smartshuffle.smart_shuffle_alarm/files/native_alarm_plan_v1.json` for the default package/user. It includes pending entries, active entries, definitions, recent consumed IDs and regular civil-time slots, a monotonic `nativeRevision`, OS schedule signatures, scheduling errors, unacknowledged events and per-alarm `programs` (one selection tape plus its persisted runtime state). Atomic replacement prevents half-written snapshots. A read/parse failure is reported/logged; it does not silently erase the existing file. Application backup is disabled.
- Up to 14 regular future occurrences per enabled recurring alarm are maintained, plus independent snoozes. One-shot dates do not become recurring alarms. After each delivery, snooze or dismiss, the next OS target is armed.
- Manual clock and timezone broadcasts rebuild the regular timing horizon from the new current time, including dates before the previous horizon after a backward clock change. Authoritative definition recurrence controls the timezone policy; native snoozes keep their absolute UTC target, active entries keep their reserved selection, and consumed civil-time slots cannot ring again under a new Dart/native ID. Up to 2048 consumed IDs and 2048 civil-time slots are retained; legacy numeric Dart/native IDs migrate using the old resolved-zone entries. A slot includes the local date, hour and minute, so editing the alarm time can create a new occurrence that day. Rebuilding timing never consumes a selection or activation.
- Locked/unlocked boot, package replacement, clock/timezone changes and exact-alarm grant broadcasts reconcile native state. App resume also reconciles. Entries overdue by at most 60 seconds during reconciliation become active; older pending entries emit `missed` events. A delivered exact-alarm callback rings its own persisted entry even if OS delivery was delayed.
- Because Android 15+ prohibits starting `mediaPlayback` foreground services directly from `BOOT_COMPLETED`, restoration of an already-active ring is delivered through a new exact alarm about 1.5 seconds after reconciliation. Both locked and unlocked boot use this path; the boot receiver never directly starts the service.

The native receiver, playback service and active alarm activity are Direct Boot aware. `LOCKED_BOOT_COMPLETED` re-registers future DP plans before first unlock. APK-bundled audio and the generated native tone can play while the user is locked. Custom imported files/content providers are skipped until first unlock; the selected program still consumes its activation once and playback events record the actual fallback. Drift, imported files and the Flutter main activity remain credential-protected. The native alarm screen keeps snooze/dismiss available and enables its main-app button only after first unlock.

Existing installations migrate their legacy CE plan on the first unlocked native read. The legacy AtomicFile backup (`.bak`) takes precedence over its base; orphan `.new` files are never promoted. Migration copies the full snapshot without changing its schema/revision, uses a DP AtomicFile write, and verifies a parseable, byte-identical read-back before deleting the CE base/backup/temporary files. Failed reads, invalid JSON, failed writes or verification failures preserve the source and surface an error. An existing DP snapshot is authoritative and is never replaced by legacy CE data. An upgrade that has not migrated yet still needs one unlock: an empty locked-boot reconciliation does not create a DP file that would hide the legacy plan. Reboot recovery must be tested with actual device reboot; a synthetic broadcast alone is insufficient.

## Channel contract

Channel: `org.smartshuffle/alarm`.

| Method | Arguments | Result |
| --- | --- | --- |
| `schedule` | `{entries: [...], alarms: [...], expectedRevision?: int}`; complete snapshot, including disabled definitions | Status map; stale revisions return `scheduleConflict: true` without mutation; permission failures appear in `schedulingErrors` |
| `status` | none | Status map |
| `events` | none | All unacknowledged durable event maps |
| `ackEvents` | `{ids: [eventId, ...]}` | null; removes exactly those events |
| `snooze`, `dismiss` | `{alarmId: string}` | bool; false when no matching active alarm or snooze is disabled |
| `manual` | `{alarmId: string}` | bool; consumes the next program selection for future playback, without increasing the activation count; emits a durable `manual` event |
| `requestPermissions` | none | Status after the notification permission prompt, or immediately if no prompt is needed |
| `openExactAlarmSettings` | none | bool indicating whether settings opened |
| `openNotificationSettings` | none | bool |
| `openFullScreenSettings` | none | bool; Android 14+ special full-screen intent settings |
| `openBatterySettings` | none | bool; system battery-optimization list |

`nativeRevision` is a nonnegative persisted integer, initially zero (also the read default for older stores). Read `status.nativeRevision` **before** fetching/replaying `events`, then send that value as `schedule.expectedRevision`. A mismatched supplied revision returns the ordinary current status plus `scheduleConflict: true` before validation, journal changes, plan/program replacement, OS cancellation/registration, or playback side effects. Replay/replan and retry with a fresh revision; the application bounds retries at three. A successful publication increments the revision and returns current status without `scheduleConflict`. Omitting the precondition retains legacy fixture compatibility; those callers do not receive race protection.

Revision changes also cover reconciliation that changes logical state, delivered fire transitions, selection reservation in `playbackEntry` (before the first ring event exists), successful playback/fallback state, snooze/dismiss actions and manual selection. Repeated no-op reconciliation, duplicate fire/selection/playback calls, `status`/`events` reads and `ackEvents` do not advance it. `ackEvents` deletes acknowledged journal entries only. OS registration signatures/permission diagnostics do not themselves advance it. Engine synchronization covers each complete read/transition/write sequence, while the pure publication helper makes precondition comparison and mutation atomic for a shared state object.

`importSound` is not implemented by this channel; use the application file picker/import pipeline, copy the file to app-private storage and validate it before scheduling. No audio-library/storage permission is needed for app-private imports.

Entries follow `docs/PROGRESS.md`: `id`, `alarmId`, `fireAtMs`, `label`, `soundUris`, `snoozeMinutes`, `vibration`, `snoozeSoundUris`, `recurrence`. `fireAtMs` is UTC epoch milliseconds. `snoozeMinutes: null` **disables snooze**; 1–1440 enables it. Nullable global/per-alarm inheritance must be resolved by Dart before constructing entries. `snoozeSoundUris` is an ordered array of fallback chains, one per planned snooze.

`alarms` contains **all definitions**, with `id` (or `alarmId`), `enabled`, and `recurrence`. For an enabled definition with corresponding entries, native code seeds its template from an entry. Definitions may additionally supply resolved `soundUris`, `snoozeMinutes`, `vibration`, `snoozeSoundUris` and `label`; these override the extension template. Supply these resolved fields when there are no corresponding entries. Raw domain override settings are not resolved again in native code. Disabled definitions preserve snoozes and never extend regular occurrences. An omitted definition represents deletion.

Each entry may additionally contain `selectionProgram`. A definition may provide the same field, including for a disabled consumed one-shot with a pending native snooze. The application should send `AlarmPlan.selectionProgram` on every definition. The definition takes precedence over an entry's program. Native stores the program once under `programs[alarmId]` and removes the duplicated payload from entry/template JSON. Identical program ID **and content** preserve runtime counters, the held choice and cursor across schedule replacement. A changed program starts from its supplied confirmed `initialState`; replay durable events before rebuilding it. Removing a definition removes its program and pending snoozes. A disabled definition without a new program preserves its previous native program.

Recurrence uses `hour`, `minute`, ISO weekdays 1–7, and a `timeZone` policy. A non-null `oneShotDate` (`YYYY-MM-DD` or ISO date-time) overrides weekdays. Empty weekdays without a one-shot date do not extend. A fixed IANA zone remains anchored to that zone when the device travels. `local` / `system` on the authoritative definition follow the device zone; the Dart planner resolves those aliases to an IANA zone in entries. Native always replaces the entry/template recurrence policy with the definition recurrence and applies the same policy to the persisted selection program, including daily mode. Explicit IANA definitions stay fixed. A timezone reconciliation changes the existing runtime program policy without resetting its cursor, counters or held sound. For a DST gap the next valid local minute is used; for a fold the earlier instant is used, once. Timezone reconciliation resolves pending civil dates under that authoritative policy, processes due/missed entries, and regenerates up to 14 future occurrences from the new current time. Clock-set reconciliation also regenerates from the new current time. Snoozes retain their absolute UTC target.

Status includes `nativeRevision`, `exactAlarms`, `notifications`, `notificationPermission`, `notificationChannelEnabled`, `fullScreenIntent`, `batteryOptimizationExempt`, `pendingCount`, `pendingEntries`, `scheduledAlarmCount`, `activeEntry`, `activeEntries`, `schedulingErrors`, `nativeExtendedCount`, `supportsExactShuffleFrequencies`, `shuffleSelection`, `nativeExtensionMode`, `snoozeCandidateMode`, `forceStopSupported`, and `requiresFirstUnlockAfterBoot`. `supportsSelectionProgram: true` and `supportedProgramFrequencies` advertise all six action triggers. `selectionPrograms[alarmId]` reports the persisted snapshot, frequency, choice count, remaining choices and daily map's first/last day keys. `remainingChoices` is null for daily mode because choices are reusable by date. `scheduledAlarmCount` describes the last completed reconciliation; it is not an OS-wide alarm query. Additional persisted entry metadata is allowed; Dart should ignore unknown fields. Simultaneous alarms are queued durably: only the entry about to begin playback consumes an activation, and dismissing/snoozing it advances playback to the next active entry.

Direct Boot status fields are `planStorage: "device_protected"`, `planStoragePath` (the absolute DP JSON path for the current Android user), `directBootSupported: true`, `requiresFirstUnlockAfterBoot: false`, and `customSoundsRequireFirstUnlock: true`. The false unlock requirement describes fallback ringing from an already-published DP plan; it does not promise that CE imports can play before unlock or that an unmigrated legacy plan is accessible.

Events have UUID `id`, `alarmId`, original `occurrenceId`, `type` (`ring`, `snooze`, `dismiss`, `fallback`, `missed`), `atMs`, optional `soundUri`, plus `isSnooze` and `snoozeCursor`. Snooze ring events retain the original occurrence ID and have an incremented cursor. `ring` is recorded after playback starts; its `soundUri` is the actual successful candidate. Replay events transactionally/idempotently in Dart before acknowledging their IDs. Unacknowledged events are not discarded by schedule replacement. `ackEvents` is the only event-deletion path.

Program-backed playback/action events add `programId`, zero-based `programIndex` (-1 when holding the initial state), `programCursor` (number of requested selection draws), `activation` (total ring plus snooze activations), `selectedSoundId`, `shuffleState`, `programExhausted`, and `selectionDayKey`. `actualSoundId` is added after audio starts; `soundUri` remains the successful URI. `shuffleState` is the consumed choice's Dart-generated state with actual counters/day overlaid, and with actual `currentSoundId` after fallback. Ring/fallback events may also carry `retainedShuffleState`: a separate copy of the current runtime state **after** actual playback identity is recorded. A decoder callback from an older activation can arrive after a manual selection or program replacement; its entry `shuffleState` still describes that consumed activation, while `retainedShuffleState` preserves the newer choice for future playback. Dart commits the retained state when present and uses `actualSoundId`/`soundUri` for playback history. A later successful fallback can add an actual playback history record without counting another activation; duplicate same-URI fallback callbacks are not journaled again. For `dismiss`, the snapshot describes the **next** choice while `soundUri`/`actualSoundId` describe the playback just dismissed. A `manual` event also describes the newly held next choice and has no played URI. Use these native snapshots ahead of nominal `statesAfterRing`/`statesAfterSnooze`; do not overwrite a dismiss snapshot with the previous played URI. A `missed` entry consumes no selection and no activation.

## Audio and shuffle limits

The foreground service calls `startForeground()` with the `mediaPlayback` type before requesting audio focus. It loops a native `MediaPlayer` with `USAGE_ALARM`, a player wake lock, and an independently renewed bounded partial wake lock. Vibration repeats only if the occurrence enables it. Swiping the app task does not stop the service. A sticky service can recover persisted active state after ordinary process death, subject to OS/OEM restart behavior.

Ring-time candidates are tried in this order: the entry's `soundUris`, the next pending regular entry's candidates, a deterministic self-authored local WAV, then the platform alarm ringtone. Before first unlock, only APK asset/resource candidates and the generated tone are eligible; the platform ringtone may depend on CE-backed OEM providers and is also skipped. Decoder errors, missing files and a five-second preparation timeout advance to the next candidate. If all fail, the service keeps the notification/vibration and retries its native tone. Network URIs are rejected. Alarm volume and Do Not Disturb remain under user control; an alarm-stream volume of zero or a policy blocking alarms can silence sound.

Supported URI forms: absolute local paths, `file:`, granted `content:`, `android.resource:`, and Flutter `asset://` / `flutter-asset://` or `assets/...` paths. `asset:///sounds/fallback.wav` first tries `flutter_assets/sounds/fallback.wav`, then `flutter_assets/assets/sounds/fallback.wav`; thus it supports the repository's `assets/sounds/fallback.wav`. Compressed APK assets are copied to device-protected cache before decoding. Prefer app-private imported copies over revocable content grants; those imported files remain credential-protected. The generated WAV is `cache/self_made_native_alarm_v1.wav` under the DP context and records the existing `native-fallback://self-made` playback URI. It is regenerated on demand if evicted and needs no committed binary, Dart, plugin or Flutter engine to ring.

**Selection is at schedule time; program consumption and fallback are at ring time.** `AlarmPlanner` produces an ordered selection tape (default 256 selection draws) independently from the 14 nominal recurrence entries. Native `NativeSelectionProgram` contains no RNG and never runs Dart: it consumes the next precomputed chain when an actual action requests a change. Every ring includes snooze playback; snooze frequency changes only at snooze playback; dismiss changes the next held choice; manual holds until explicit selection. Every N uses the persisted actual activation count across both scheduled and snoozed playback. Day frequency compares the actual local calendar date in the alarm zone. Daily selection **mode** uses a separate precomputed date map (default 366 civil days), so arbitrary snoozes and skipped dates do not shift its choice. An absent current choice initializes immediately for all frequencies.

The foreground service persists a selection before attempting playback, once per active entry. Process restart restores that selection rather than consuming it twice. Pending/queued entries and missed alarms do not increment the activation count; pressing snooze merely schedules a future activation. Reconciliation, recurrence extension, boot and time changes retain the runtime state. A snooze crossing midnight consults its actual playback date. Native snoozes survive disabled one-shot schedule replacement as before.

The finite tape never wraps: after exhaustion, native holds the last safe local chain and reports `programExhausted: true`. Daily mode holds a local chain when the actual day lies outside its precomputed map. Recurrence timing continues independently beyond both horizons. Legacy entries without a program retain the previous repeat-last-choice extension and cycling `snoozeSoundUris` behavior. `nativeExtensionMode` is `selection_program_then_hold_local_choice`; `snoozeCandidateMode` is `selection_program_or_legacy_cycle`.

`supportsExactShuffleFrequencies` remains **false** because finite programs eventually hold a local choice instead of providing unlimited fresh selections. All six frequency triggers are represented within their program horizons. Smart mode's recency weighting uses schedule-time projected history; it is not recalculated against arbitrary later playback times or fallback history while Dart is absent. Replay and replenish programs on app resume. Force-stop remains unsupported; custom audio still requires first unlock.

## Permissions and device constraints

The manifest declares `SCHEDULE_EXACT_ALARM` through API32, `USE_EXACT_ALARM`
on API33+, `POST_NOTIFICATIONS`, `USE_FULL_SCREEN_INTENT`,
`RECEIVE_BOOT_COMPLETED`, `FOREGROUND_SERVICE`,
`FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK`, and `VIBRATE`.

`requestPermissions` requests only Android13+ notification runtime permission.
Android12/12L exact access and Android14+ full-screen access are separate settings
flows. On Android13+ this dedicated alarm clock uses the normal install-time
`USE_EXACT_ALARM` permission; it does not ask users for legacy special access.
Status exposes `exactAlarmPermission` (`use_exact_alarm`, `schedule_exact_alarm`,
or `not_required`) as well as the actual `exactAlarms` capability. The exact
settings method opens special access only on API31/32. If scheduling is denied,
plans remain persisted for reconciliation, but are **not scheduled**. Revoking
API31/32 special access can terminate the process and remove OS alarms.

This permission is appropriate because scheduling user alarms is the app's core
function. [Android's exact-alarm guidance](https://developer.android.com/develop/background-work/services/alarms/schedule)
and [permission definition](https://developer.android.com/reference/android/Manifest.permission#USE_EXACT_ALARM)
describe the alarm-clock use case and its distribution-policy eligibility.
Do not copy the normal permission into unrelated apps to bypass user approval.

API37 evidence showed a Direct Boot player being muted on transition out of
the foreground before any dismiss request, despite special exact access. AOSP
`android-17.0.0_r2` records the native track's exemption at construction;
`HardeningEnforcer.blockFocusMethod` returns before refreshing the special-access
cache when foreground operations are already allowed. The normal alarm permission
supplies the alarm exemption independently of that lazy cache. Sources:
[HardeningEnforcer.java](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r2/services/core/java/com/android/server/audio/HardeningEnforcer.java),
[Tracks.cpp](https://android.googlesource.com/platform/frameworks/av/+/refs/tags/android-17.0.0_r2/services/audioflinger/Tracks.cpp).
The exact framework build on the emulator is not established by those source
references; fresh runtime verification must demonstrate the fix.

Acceptance includes API32 denial/grant reconciliation and API36/37 scheduling
with the legacy special-access app-op denied. API37 additionally checks the
**same** active fallback player immediately after first unlock, before dismiss
or replacement, using normal audio policy. All existing rejection checks remain.

The alarm notification uses a high-importance, public alarm channel, ongoing controls, and an explicit full-screen activity PendingIntent. On Android 15+ that specific activity PendingIntent opts into creator background-launch delegation. OS full-screen policy determines whether the activity opens or a heads-up notification appears. Denied notification/channel/full-screen access is exposed; native alarm audio is not suppressed solely because notification permission was denied. Device manufacturers may require additional autostart/unrestricted-battery settings. Battery guidance should explain these settings; the implementation opens the standard settings list and never changes exemptions silently.

**Force-stop is unsupported by Android.** Swiping Recents, ordinary background process death, and Settings → Force stop are different cases. Force-stop puts the package into the stopped state; Android suppresses delivery, and Android 15+ cancels PendingIntents. No receiver/service can promise ringing in that state. Explicitly opening the app reconciles plans again. Treat a force-stop test that suppresses ringing as the expected platform result, not a feature to bypass.

Sources consulted 2026-12-04:

- [Foreground service background-start exemptions](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start): exact alarms requested by the user are an exemption.
- [Android 15 target behavior](https://developer.android.com/about/versions/15/behavior-changes-15#fgs-boot-completed): boot restrictions for `mediaPlayback`; requesting audio focus requires a foreground app or foreground service.
- [Activity security and PendingIntent background-launch opt-ins](https://developer.android.com/guide/components/activities/secure-bal).
- [Android 15 stopped-package behavior](https://developer.android.com/about/versions/15/behavior-changes-all#stopped-state): pending-intent cancellation and user interaction required to leave stopped state.

## Audio diagnostic timing

Native snooze/dismiss events include optional `actionRequestedAtMs`, captured
before serialized store/program work. `atMs` retains its existing journal-time
meaning; replay ordering and scheduling are unchanged. The audio acceptance
classifier can use an explicit request to correlate a previous player's known
full/reason0 teardown diagnostic even if its journal record comes later. Both
the stop commit and diagnostic must fall within two seconds of that request,
before the current activation, without an intervening ring. Legacy events use
only `atMs`; no earlier request is inferred. Pre-request/current-activation,
unknown and unbounded diagnostics remain failures, and current routed/unmuted
playback under normal policy is still required. CI must establish the actual
request ordering before a pre-commit diagnostic can be treated as teardown.

## Build and signing

The Flutter skeleton pins its Gradle/AGP/Kotlin versions; this implementation applies its declared Kotlin plugin. Use the repository's pinned Flutter version and lockfile. Gradle/Flutter toolchain compatibility still requires an actual integration build.

Release signing uses all four environment variables: `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. The path should point to a real keystore supplied by CI or the developer. If any value is absent, release signing is null: build an **unsigned** APK/AAB. A debug key is never used to impersonate release signing. Do not print or commit signing credentials. Unsigned artifacts cannot be installed until signed; use debug builds for emulator work.

From the project root, after the parent has released build resources:

```powershell
flutter build apk --debug
flutter build apk --release
flutter build appbundle --release
```

## Emulator/device validation procedure (not executed here)

Use one API 26 emulator and one API 36 emulator, one at a time on this workstation. Select the actual running serial with `adb devices`; all device commands below must target that serial. Do not reboot a shared emulator without coordinating with its owner.

```powershell
$serial = 'emulator-5554' # substitute the allocated device
$package = 'org.smartshuffle.smart_shuffle_alarm'
adb -s $serial install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s $serial shell am start -n "$package/.MainActivity"
adb -s $serial shell dumpsys alarm
adb -s $serial logcat -d -s SmartShuffleAlarm ActivityManager ActivityTaskManager
adb -s $serial shell run-as $package cat "/data/user_de/0/$package/files/native_alarm_plan_v1.json"
```

For debug-only permission setup on supported API levels, `adb -s $serial shell pm grant $package android.permission.POST_NOTIFICATIONS` and `adb -s $serial shell appops set $package SCHEDULE_EXACT_ALARM allow` can grant access. Also test the actual in-app settings/prompt paths, denial, revocation and restoration; grant commands do not verify those flows. Check full-screen access in system special-app-access settings on API 34+.

Create an alarm a few minutes ahead through the application or a Flutter integration test using the real channel. Record the persisted entry and its per-alarm OS target in `dumpsys alarm`. Test:

1. Foreground, Home/background, then Recents swipe-away delivery. For ordinary process death, background the app and use `adb -s $serial shell am kill $package` **before the alarm rings**, then confirm its process is gone and the exact callback starts native playback.
2. Snooze, process death, snooze delivery and dismiss. Check the cursor/actual URI in durable events. Repeat with `snoozeMinutes: null`; no snooze control should be available.
3. Disable a consumed one-shot while snoozed and send the complete snapshot with its disabled definition: the snooze must remain. Delete that definition and confirm the snooze target is canceled. Edit a different alarm and confirm the first alarm's active/snoozed state survives.
4. Missing/unplayable primary file, then all missing planned candidates: confirm a `fallback` event and actual native tone playback. Test a valid imported private file and a compressed Flutter asset separately.
5. On a disposable device, set a secure credential, publish a future DP plan with a CE-only imported WAV and no APK candidate, reboot, and confirm `dumpsys user` reports `RUNNING_LOCKED` before the due time. Query the DUMP-protected debug status without opening Flutter: confirm the DP path/capability flags, fallback ring event with `native-fallback://self-made`, native controls and DP cache file. Unlock, schedule another occurrence with the same CE URI, and confirm actual CE playback. Test an APK asset separately. Also reboot during an active ring and verify restoration through the real exact callback, checking for foreground-service exceptions. Exercise legacy CE migration after unlock and compare revision, programs, pending/active/snoozed state and unacknowledged events before/after.
6. Create a local daily 07:00 alarm at Dec 4 08:00, set the clock back to Dec 3 08:00, and confirm the next target is Dec 4 (not Dec 5). Travel from Bucharest to London with local/system 09:00 alarms and an explicit Bucharest control; inspect UTC targets and the daily program policy. Retain active/snoozed/consumed cases during these changes and confirm counters stay unchanged until actual playback. Also check forward clock changes, DST gap/fold and a one-shot date; overdue entries become `missed` instead of looping.
7. Send a short program with distinct known choices. Verify ring/snooze/dismiss/manual/day/N actions consume the expected program indices and actual activation counts without Dart. Reconcile or resend the identical program between actions and verify no reset. Cross local midnight and skip a date with daily mode. Exhaust the program and confirm hold-local fallback, `programExhausted`, and continued 14-occurrence native recurrence extension. Separately test a legacy fixture and verify its original snooze-cycle behavior.
8. Read a revision, cause a real ring/reservation/snooze/dismiss/manual/fallback transition, then submit that old `expectedRevision` with a distinguishable replacement program. Confirm `scheduleConflict: true`, unchanged state/journal/OS target and no playback side effects. Retry after fresh replay and confirm successful publication. Acknowledge only selected event UUIDs; verify remaining events survive app restart and the revision stays unchanged by acknowledgement. Interrupt/kill the process during transitions and verify the snapshot remains parseable.
9. Run `adb -s $serial shell am force-stop $package` with an alarm pending. Expect suppressed delivery. Reopen explicitly and verify reconciliation. Record this platform limitation separately from ordinary process death.

For every result, record the API/image, command or UI action, planned/delivered timestamps, audible/vibration/full-screen observations, logcat excerpts and verification level. Emulator audio, screen locking and OEM battery behavior do not establish physical-device reliability. Physical-device validation remains required.

For disposable CI Direct Boot testing, the PIN-panel helper observes the existing
`pinEntry`/`pin_entry` resource IDs and retries wake/swipe presentation gestures
when they are absent. It keeps the30-second deadline, bounds each command by the
remaining time, and never types credentials itself. The caller enters the public
test PIN once only after the actual field is found, then requires
`RUNNING_UNLOCKED`. Scenario and cleanup hierarchies are saved separately as
`keyguard-ui-scenario.xml` and `keyguard-ui-cleanup.xml`; successful readiness
counts are recorded. Locked playback, post-unlock CE playback, audio and credential
cleanup assertions remain required. Helper unit tests are separate from real
emulator acceptance; see [progress](PROGRESS.md) for executed results.

Debug builds include `DebugAlarmFixtureReceiver`, exported only in `src/debug/AndroidManifest.xml`, marked Direct Boot aware, and protected by the signature/development `android.permission.DUMP` permission (available to adb shell). Its action is `org.smartshuffle.smart_shuffle_alarm.QA`; commands are `schedule` (JSON `payload` with complete `entries`/`alarms`), `status`, `reconcile`, `snooze`, `dismiss`, and `manual` (actions require `alarmId`). Ordered-broadcast `resultCode` is 1 on success with status JSON in `resultData`, or 0 with exception class/message. These commands use real production APIs against the same DP store before/after unlock and never initialize Flutter. A locked fixture can publish a nonempty native plan; it does not decrypt CE audio, bypass force-stop, simulate a boot or fake delivery/playback. `reconcile` returns production reconciliation/status; real due alarms still deliver via AlarmManager. The receiver is absent from release sources/manifests. Preserve the debug INTERNET permission used by Flutter tooling.

The pure JVM suites contain 55 tests: 20 in `NativeSelectionProgramTest`, 11 in `NativeAlarmTimelineTest`, 7 in `NativeStateRevisionTest`, 15 in `NativePlanStorageTest`, and 2 in `NativeRingAudioPolicyTest`. The original suites cover frequency triggers, persisted state/reconciliation, actual N counts, local midnight/daily mapping with travel and fixed-zone controls, finite exhaustion, actual fallback identity, late callbacks with newer retained state, Dart-shaped definition/entry timezone policy, backward/forward clock changes, active/snooze/consumed protections, DST resolution, and optimistic publication with competing threads. The new suites use real temporary files and injected DP IO to test migration gates, full-state/revision preservation, legacy AtomicFile backup precedence, failed/mismatched read-back, corruption and source retention, locked empty-reconcile protection, locked fixture publication, and custom-audio eligibility before/after unlock. DP writes still use Android AtomicFile in production; the pure tests do not emulate or claim to verify Android's fsync/rename implementation. They use the existing JUnit 4 and ordinary JVM `org.json` test dependencies. From `android`, run `.\gradlew.bat :app:testDebugUnitTest` after coordinating resources with the parent. These new tests are authored but **not executed by this implementation agent**; they do not prove OS scheduling, method-channel/device concurrency, Direct Boot delivery or audible playback. The parent records actual compilation and test evidence in `docs/PROGRESS.md`.

## Android17 / API37 acceptance

The [Android17 release announcement](https://android-developers.googleblog.com/2026/06/Android-17.html)
and [SDK setup](https://developer.android.com/about/versions/17/setup-sdk) establish
API37 as the released major target. Older release-index pages still listing36
were insufficient evidence of the latest target. The build retains the pinned
Flutter/AGP/Kotlin versions; SDK37 is installed alongside existing SDKs.

CI retains API26 and36 and adds required **Native alarms API37**. The emulator
action accepts the exact SDK package string `37.0`, while the job/report assert
runtime API37. The verifier rejects a mislabeled older image, omitted Direct
Boot execution or missing API37 audio-policy observations.

Google's [background audio hardening guidance](https://developer.android.com/about/versions/17/changes/bg-audio)
requires a foreground service and exempts alarm-stream playback from WIU gating
when exact-alarm permission is granted. The service already starts its
mediaPlayback FGS before playback and uses `USAGE_ALARM` audio/focus attributes.
API37 acceptance captures `dumpsys audio` and hardening logs after foreground,
background, process-death, snooze, fallback, reboot, locked-boot and post-unlock
rings, and fails on a package-specific hardening rejection. These diagnostics
complement actual native events; they do not prove physical audibility.

API37 logs also describe **bypassed** restrictions. In stable AOSP
[`HardeningEnforcer`](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r2/services/core/java/com/android/server/audio/HardeningEnforcer.java#462),
"would be ignored" means focus was not blocked. In
[`AudioService`](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r2/services/core/java/com/android/server/audio/AudioService.java#1035),
"would be muted" means enforcement was bypassed; exemption/reason `4` is ALARM.
The acceptance parser permits only these two exact full-level alarm exemptions
for this package/UID. It rejects actual blocking, other exemptions and unknown
messages, and independently requires a current, routed `USAGE_ALARM` player
with `state:started`, `mutedState:none`, and the default hardening policy.
Historical playback records cannot satisfy this check. Nine Python regression
tests run in the required quality workflow. No additional permission or audio
policy override is needed.

Route publication is observed over a short bounded readiness window. All raw
observations are retained, and a route must appear on the current unmuted alarm
player before acceptance. Active or uncorrelated rejection/mute, and any policy
override, fail immediately; a permanently absent route also fails. Four readiness
regressions cover these distinctions. A started player alone is insufficient.

AudioService can also log a mute while an explicitly dismissed player is being
released. The verifier retains and classifies only the known full/reason0 alarm
mute within2seconds after a durable native dismiss/snooze, before the current
scheduled activation, with no intervening ring. All other uncorrelated or active
playback errors remain fatal. Eight correlation regressions cover pre-dismiss,
expired/current-window, unknown, timestamp, timezone and year-boundary cases.
This does not permit muting an intended active alarm; every accepted phase still
needs its own current routed/unmuted player.

Direct Boot acceptance reacquires root after reboot because adbd's root setting
can reset and `wait-for-device` can return while its transport is still
restarting. Recovery retries only transient closed/offline/timeout failures,
uses a finite deadline, and requires `id -u` to prove root; production-build
denial and unknown errors remain fatal. Credential cleanup attempts the same
bounded recovery before clearing the disposable PIN. This never runs against
the shared local emulator. The required quality workflow also runs six transport
regressions; real locked-user/custom-audio/cleanup evidence remains mandatory.
