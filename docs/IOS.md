# iOS scheduling

Verification (2026-12-04): final PR source1b15c96 passes144 host tests, unsigned
simulator compilation and all five native RunnerTests in [macOS CI47397327187](https://github.com/szakala-maka/smart-shuffle-alarm/actions/runs/47397327187).
Xcode26.6 uses SDK26.5. The downloaded ZIP is valid, contains ARM64/x86_64
simulator code, declares minimum iOS15/version0.1.0+1, and has no app signature;
the actual binary links AlarmKit. Raw xcresult was retained; all five per-test success lines were
inspected. This is simulator compilation and native model/persistence testing.
Actual notification/AlarmKit delivery, permission UI, silent/Focus behavior and
physical-device ringing remain not tested. No Clock-app parity is claimed.

Earlier a5b3865 run47389803859 passed144 host tests and unsigned simulator
compilation, but its native-test step was cancelled by the30-minute whole-job
deadline. The finite45-minute budget preserves tests, assertions and per-test
timeouts; the final run above completed all five tests and artifact packaging.
The earlier cancellation is not a pass. Exact merged-main run47401087640 also
succeeded; see [acceptance](ACCEPTANCE.md) for source and release verification.

## Apple-source assessment and decision

Use real **AlarmKit on iOS/iPadOS 26+**, compiled with an SDK that contains AlarmKit. Use **UserNotifications on iOS 15–25**, or when an older SDK cannot import AlarmKit. Both backends schedule actual OS alerts; neither uses a background Dart timer, network access at delivery, Critical Alerts, or a background-audio workaround.

Apple sources fetched on 2026-12-04:

| Source | Findings applied here |
| --- | --- |
| [WWDC25: Wake up to the AlarmKit API](https://developer.apple.com/videos/play/wwdc2025/230/) | AlarmKit alerts break through silent mode and Focus. It supports custom sounds by name in the main bundle or the app's `Library/Sounds`. Authorization is per app, can be requested explicitly, and can be changed in Settings. Fixed schedules are absolute; relative schedules account for time-zone changes. |
| [Scheduling an alarm with AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit) | Missing/empty `NSAlarmKitUsageDescription` prevents scheduling. `requestAuthorization()` returns the authorization state. A countdown presentation requires a widget extension; omitting it can cause alarms to be dismissed or fail to alert. Custom App Intents can handle alert buttons. |
| [AlarmConfiguration initializer](https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration/init(countdownduration:schedule:attributes:stopintent:secondaryintent:sound:)) | Verified iOS 26 signature: `init(countdownDuration: Alarm.CountdownDuration? = nil, schedule: Alarm.Schedule? = nil, attributes: AlarmAttributes<Metadata>, stopIntent: (any LiveActivityIntent)? = nil, secondaryIntent: (any LiveActivityIntent)? = nil, sound: AlertConfiguration.AlertSound = .default)`. |
| [AlarmManager.alarms](https://developer.apple.com/documentation/alarmkit/alarmmanager/alarms) | Throwing getter returns the daemon's current alarms. A fired/stopped one-shot is removed; apps must persist their own occurrences to detect that an alarm disappeared. Its absence is not proof of audible playback. |
| [AlarmManager.stop(id:)](https://developer.apple.com/documentation/alarmkit/alarmmanager/stop(id:)) / [cancel(id:)](https://developer.apple.com/documentation/alarmkit/alarmmanager/cancel(id:)) | Verified synchronous throwing APIs for stopping an alert and cancelling a scheduled alarm. |
| [AlertSound.named(_:)](https://developer.apple.com/documentation/activitykit/alertconfiguration/alertsound/named(_:)) | Verified named-sound API passed to AlarmKit's configuration. |
| [LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent) | The system can launch the app process and perform the intent without opening the app. No Flutter method call is required for a native alert action. |
| [UNNotificationSound](https://developer.apple.com/documentation/usernotifications/unnotificationsound) | Supported custom notification audio includes PCM in WAV/AIFF/CAF; files must be **less than 30 seconds**. Unsupported/long/missing resources can result in a system default sound. Named files must already exist locally. |
| [Scheduling and handling local notifications](https://developer.apple.com/library/archive/documentation/NetworkingInternet/Conceptual/RemoteNotificationsPG/SchedulingandHandlingLocalNotifications.html) | The OS delivers scheduled notifications while the app is not running. Delivery does not call the app's foreground delegate while it is killed/backgrounded. Notification actions can launch it in the background. |
| [WWDC21: Time Sensitive notifications](https://developer.apple.com/videos/play/wwdc2021/10091/) | Time-sensitive notifications can bypass Focus/summary only if allowed by the user. Unlike Critical Alerts, they do not bypass the silent switch. Enable the time-sensitive capability; users can turn it off. |
| [UILocalNotification legacy documentation](https://developer.apple.com/documentation/uikit/uilocalnotification) | Apple explicitly documents the historical soonest-firing **64** local-notification limit here. This implementation conservatively enforces the requirement's 64-request budget for UserNotifications; it does not infer a 64-alarm AlarmKit guarantee from that legacy API. |

Some Apple documentation HTML endpoints were unreadable to the portable-web fetcher. Their authoritative DocC JSON was fetched successfully with `Invoke-RestMethod https://developer.apple.com/tutorials/data/documentation/<documentation-path>.json`, including the exact signatures, platform availability, usage description, sound requirements, and legacy cap. WWDC and archived notification pages were fetched as readable HTML. Search-result snippets were not used as API evidence.

AlarmKit is suitable for the app's stronger wake-up behavior. A scheduled occurrence uses `Alarm.Schedule.fixed(Date)`, `AlarmPresentation.Alert`, `AlarmAttributes<ShuffleAlarmMetadata>`, and `AlarmManager.shared.schedule(id:configuration:)`. There is no AlarmKit stub. The source uses the documented iOS 26.0 alert initializer with `stopButton`; Apple marks that parameter deprecated as of 26.1, so newer systems may choose their own stop-button presentation. This is a known deprecation, not an assertion that the custom stop label is always displayed.

The optional Snooze button uses `.custom` and a `LiveActivityIntent` which schedules a **new fixed alarm** at the action time plus the snooze interval, then stops the old alert. No AlarmKit countdown or Live Activity is requested, so no widget target is needed for this implementation. Apple's configuration docs say secondary intents are only available after the first unlock. This custom-snooze design, intent parameter extraction, app relaunch, and same-identifier schedule replacement remain **not tested** on an iOS device.

## Files and integration

- `ios/Runner/AppDelegate.swift`: self-contained native models, persistence, sound preparation, both backends, notification delegate, channel and App Intents. Already listed in Runner's Sources phase; no new Swift source registration is necessary.
- `ios/Runner/SceneDelegate.swift`: existing `FlutterSceneDelegate` remains the scene entry point.
- `ios/Runner/Info.plist`: `NSAlarmKitUsageDescription` explains alarm scheduling.
- `ios/Runner/Runner.entitlements`: time-sensitive notification capability. The three Runner configurations reference it using `CODE_SIGN_ENTITLEMENTS`. No Critical Alerts entitlement is requested.
- `ios/Flutter/AppFrameworkInfo.plist`: minimum OS 15.0. All project deployment-target declarations are 15.0.
- `ios/RunnerTests/RunnerTests.swift`: native model/validation, deterministic identifier/order, recovery serialization, and disabled-one-shot snooze-retention test cases; **not run** on Windows.

The current Flutter implicit-engine skeleton is preserved. `didInitializeImplicitFlutterEngine` first registers generated plugins, then obtains a registrar and registers `org.smartshuffle/alarm` using its messenger. Native notification registration and persistence initialize during app launch independently of Dart. All channel/lifecycle/action mutations share a serial task queue on the main actor.

The native UserNotifications delegate is owned by this scheduler. A future plugin that also assigns `UNUserNotificationCenter.current().delegate` must explicitly forward these callbacks; replacing the delegate would break native event/action handling.

## Method channel contract

Channel: **`org.smartshuffle/alarm`**. Arguments/results use Flutter's standard method codec.

| Method | Arguments | Result/behavior |
| --- | --- | --- |
| `schedule` | `{entries: [...], alarms: [...]}` | Replace regular plans, retaining observed active alerts and in-flight snoozes for definitions that still exist. Disabled definitions retain their snoozes; deletion cancels pending snoozes. `alarms` includes **all definitions**, enabled and disabled. Only enabled definitions receive regular entries. Returns status. |
| `status` | none | Reconcile observable OS state and return capabilities, permissions, actual pending count, entry maps and limitations. Reconciliation errors are exposed in `lastError`. |
| `requestPermissions` | none | Explicitly request AlarmKit authorization on the AlarmKit backend, otherwise notification alert/sound/badge authorization. Returns status. A denied AlarmKit request is reported; it does not silently downgrade that plan to a notification. |
| `events` | none | Return durable, unacknowledged native event maps after reconciliation. |
| `ackEvents` | `{ids: [string]}` | Remove only matching durable events. Persisted deduplication keys survive acknowledgement. Returns null. Dart must commit event IDs/history before acknowledgement. |
| `snooze` / `dismiss` | `{alarmId: string}` | Act on the most recent observed active occurrence for that alarm. Returns status. Missing active occurrence or disabled snooze returns `native_alarm_error`. |
| `openNotificationSettings` | none | Open this app's public iOS Settings URL; returns `{opened, destination: "appSettings", platformSpecific: true}`. |
| `openBatterySettings` / `openExactAlarmSettings` | none | iOS has no corresponding Android screen. Open app Settings and return `platformSpecific: false`; no exact-alarm/battery exemption is implied. |
| `importSound` | optional | Not implemented by this bridge; the Flutter picker/import layer owns import. Scheduling still validates/decodes prepared local candidates. |
| `alarmStateChanged` (native → Flutter) | none | Best-effort invalidation hint after a delivery/action state change has been persisted. Flutter immediately acknowledges the hint and asynchronously refreshes from durable native status/events. |

Native invalidation covers newly observed notification foreground delivery (`willPresent`), notification taps/actions, AlarmKit alerting observations, snooze/dismiss App Intents, recovered actions, newly recorded `missed` observations, and disappearance of a previously active alert. It is emitted on the main actor only after a successful state-file write and backup-exclusion update. Duplicate observations use the existing durable event keys and active phase, so repeated observations do not emit another hint. Schedule-time `fallback`, ordinary plan replacement, unchanged status/events reads, and event acknowledgement do not emit hints; a read/replacement that discovers a new actual delivery still does. This prevents refresh → plan publication → refresh feedback.

Flutter's mounted home owns the reverse method handler and lifecycle observer, including while another route covers it or active controls are displayed. Native hints, resume, and manual refresh share one serial refresh gate. Signals during a refresh retain a dirty flag: any burst becomes at most one follow-up read for that in-flight refresh, so a change arriving after its native read is not lost. There is no periodic reconciliation or scheduling timer. Unmounting removes the handler/observer and drops a queued follow-up; an already running service operation can finish. No live engine/handler is required for delivery or actions: a dropped hint is recovered through the normal initialization/resume reconciliation of persisted state/events.

Entry fields are `{id, alarmId, fireAtMs, label, soundUris, snoozeMinutes, vibration, snoozeSoundUris, recurrence}`. `fireAtMs` is absolute UTC milliseconds. A non-null snooze duration must be 1–1440 minutes; null disables it. Recurrence, when supplied, has `{hour, minute, weekdays: [1..7], timeZone}`; other Dart recurrence metadata is ignored by the native decoder. The date comes from the planner. Native iOS does not independently reinterpret local recurrence/DST or extend definitions beyond the supplied finite plan.

UserNotifications calendar triggers have second precision here; fractional milliseconds are discarded. The normal minute-based recurrence plan is unaffected.

Events are `{id, alarmId, occurrenceId, type, atMs, soundUri, isSnooze, snoozeCursor}`. Types are `ring`, `snooze`, `dismiss`, `fallback`, `missed`. A snooze has its own OS/entry ID, while **`occurrenceId` remains the original planned occurrence ID** so application history can look up the archived plan. `snoozeCursor` is 0 for the regular alert, 1 for the first snooze ring, and increments thereafter. Native snooze sounds consume the supplied `snoozeSoundUris` in order, then **cycle the finite sequence** after exhaustion. No new random draw occurs. An empty snooze plan reuses the current regular sound chain.

Important status fields:

- `backend`: `alarmKit` or `notification`; `authorized`, `alarmKitPermission`, `notificationPermission`, `soundEnabled`, `timeSensitiveEnabled`.
- `pendingCount`: currently observed OS pending requests/alarms; `pendingEntries`: future installed native entry maps, including snoozes. `deferredCount` is the overflow retained only in native persistence.
- `activeEntry`: most recent observed active entry or null; `activeEntries`: all observed active entry maps. These maps include `isSnooze`, `snoozeCursor`, and original `occurrenceId`. For notification fallback, active means an observed delivered notification, **not proof that audio is still playing**.
- `scheduledThroughMs`, `horizonExhausted`, `needsReplan`, `snoozePlanExhausted`, `eventCount`, `lastError`.
- `notificationLimit: 64`, `regularPlanLimit: 56`, `snoozeReservedSlots: 8`, `selectionTime: "schedule"`, `ringTimeFallback: false`, `perAlarmVibrationSupported: false`, `criticalAlertsUsed: false`.
- `bypassesSilent` / `bypassesFocus` describe the AlarmKit capability when authorized, not a physical-device test result. The notification backend returns false for both; time-sensitive Focus delivery is conditional.
- `shuffleFrequencies` reports planned-horizon, preplanned-snooze, and application-replan limitations explicitly.

## Budget, persistence and recovery

Regular plans are ordered by absolute time, then occurrence ID, and limited to **56 installed entries globally**. Eight slots are reserved for pending snoozes. Requests from other notification features reduce the regular-notification budget; a snooze also checks the actual app-wide pending count before scheduling. Overflow is durable but deferred until the app or a native action next executes. AlarmKit uses the same conservative local planning budget; Apple's AlarmKit API can additionally throw `maximumLimitReached`. No fixed Apple AlarmKit maximum is claimed.

Native state is an atomically replaced JSON file at `Application Support/NativeAlarms/state.json`, excluded from backup and protected until first user authentication. It contains entries, all alarm definitions, selected sound metadata, durable events/deduplication keys, and replacement/action recovery journals. A corrupt or unsupported store is reported and preserved; it is not silently overwritten.

An OS scheduling batch is **not atomic**: iOS provides no multi-request transaction. The native bridge serializes callers and persists the desired replacement before OS changes. It removes obsolete pending requests before registering replacements to avoid temporarily exceeding 64, preserves observed active alerts, and attempts to restore the previous plan on an ordinary scheduling error. An interrupted replacement/action is reconciled on the next launch/execution. A process killed during a partially applied batch can leave a scheduling gap until that reconciliation. Parent application outbox replay is still required. No claim of crash-proof Clock behavior is made.

Snooze journals the selected new occurrence before registering it and stopping the old alert. The action and new ID can be replayed after interruption. Dismiss removes the selected delivered alert and pending snoozes for that alarm, leaving future regular recurrences intact. Notification/App Intent payloads retain enough entry information to handle an action from an older plan. Unknown or acknowledged duplicate events do not need to be reapplied by Dart.

`ring` is recorded only from a foreground notification callback, an observed delivered notification, AlarmKit's observed alerting state, or an explicit user action proving delivery. Background delivery does not grant arbitrary execution time. An elapsed occurrence absent from the daemon/delivered list produces `missed`, meaning **delivery could not be confirmed**, not that iOS necessarily failed to present it. A later action can supply stronger evidence and a `ring` event. Dismissal/playback history may be incomplete while the app is killed. `fallback` records schedule-time candidate resolution, not a successful audible ring.

## Sound preparation

Candidates are tried in order **at scheduling time**. Supported URIs are app-container `file://` URLs/absolute paths and bundled asset forms such as `asset:///sounds/fallback.wav`, `asset:///assets/sounds/bright.wav`, and `assets/sounds/pulse.wav`. Network and external security-scoped files are not accessed at alert time. The picker must copy imported files into app storage first.

The native path decodes candidates with `AVAudioFile`, accepts a duration strictly less than 30 seconds, at most two channels and 96 kHz, and converts supported decodable input into 16-bit PCM CAF under `Library/Sounds`. Input size is capped at 20 MB. Content-addressed names prevent a later import/edit from changing an already scheduled sound. This allows imported MP3/AAC/M4A where the device decoder supports them, without passing their original compressed bytes to UserNotifications.

After the supplied chain, native tries self-made bundled `assets/sounds/fallback.wav`, then `gentle.wav`, then the system default. Invalid, missing, oversized or long audio never blocks scheduling. These native sound-preparation/decoding behaviors are **not tested** on Apple frameworks here. Copies currently remain in `Library/Sounds`; pruning unused native sound copies is a future storage-maintenance task.

Deleting the original import after scheduling does not remove its prepared copy. Deleting/corrupting the prepared copy after scheduling cannot trigger a new native fallback chain while the app is killed; the OS controls any default behavior. Normal permission, volume, output-device and system policy still apply. The `vibration` field is preserved but iOS does not expose equivalent per-alarm vibration control in this implementation.

## Exact and limited shuffle behavior

| Frequency | What can be exact | Limit while the app is not running |
| --- | --- | --- |
| Every ring | Each installed regular occurrence uses its planner-selected sound; each planned snooze uses its indexed chain. | No fresh ring-time shuffle; exhausted snooze plans cycle. Changes in actual activation counts need replanning. |
| Every day / daily | Planner-selected daily choice for the supplied absolute dates and selected time-zone policy. | Travel, clock changes and new dates beyond the horizon need Dart replanning. |
| Every snooze | First supplied snooze sequence is consumed natively, including notification/App Intent actions. | Beyond its length the finite sequence repeats; it does not preserve unlimited no-repeat/smart-shuffle semantics. |
| Every dismiss | Only the plan already prepared before dismissal. | The action records an event and sets `needsReplan`; unrelated future entries cannot be recomputed by Dart until the app runs. |
| Every N activations | Only a precomputed sequence assuming the planned activation history. | Extra snoozes, missed observations and dismissals can invalidate that count; replay and application replan are needed. |
| Manual | Supplied fixed sound choice for installed occurrences. | A manual edit takes effect after a successful new native schedule. |

The OS retains registered alarms/notifications outside the process. It does **not** promise to relaunch the application for every occurrence, reboot, time-zone change, manual clock change, or exhaustion of this queue. Native lifecycle notifications reconcile when execution is available and expose `needsReplan`. Absolute UTC schedules retain the planner's DST decision and do not become floating local-time alarms when the device travels. On app open the parent must replay events, re-plan recurrence with its clock/time-zone logic, and resubmit the plan. After the finite installed horizon, there is no alarm guarantee until more entries are scheduled. Notification fallback can be silent under silent mode, user-disabled sounds/time-sensitive delivery, Focus, or other system policy. AlarmKit's stronger documented behavior still needs physical-device testing with the real app.

## Validation and release checks

- **Host widget regression coverage (2026-12-04):** `flutter test --no-pub test/presentation/native_signal_test.dart` passed all **3** tests. The tests inject incoming standard-codec method-channel messages into the real-IO presentation harness. They cover resumed foreground delivery while an editor route is open, active Dismiss/Snooze controls, one-time event replay/acknowledgement, clearing native active state, a deterministic signal arriving after an old native read, burst coalescing, handler/observer disposal during an in-flight refresh, remounting, and absence of timer reconciliation. This uses an injected SQLite-backed service and never the default `path_provider` service. `dart analyze lib/app.dart test/presentation/native_signal_test.dart` reported **no issues**. Host results do not validate native callback execution or Apple framework compilation.
- **Host presentation regressions (2026-12-04):** `flutter test --no-pub test/widget_test.dart test/presentation` passed all **16** tests, including the three native-signal regressions and existing resume, active-control, editor, permission, and layout flows.
- **Not tested (iOS) — static checks passed:** executed stdlib Python through PowerShell `@'...script...'@ | python -` (exit 0). `plistlib` parsed Info.plist, AppFrameworkInfo.plist and Runner.entitlements; checked the nonempty AlarmKit usage description, minimum OS 15.0, sole time-sensitive entitlement, all three deployment targets, all three entitlement build settings, and existing AppDelegate Sources registration. A separate lexical check found balanced Swift delimiters/conditional-compilation markers; it does not parse/type-check Swift.
- **Not tested (Apple decoding/playback) — bundled WAV metadata passed:** stdlib Python `wave` inspection (exit 0) found `fallback.wav`, `gentle.wav`, `bright.wav`, and `pulse.wav` each 4.000 seconds, mono, uncompressed 16-bit PCM at 22050 Hz. This verifies file/container properties only. Edited Swift/docs whitespace inspection also passed.
- **Not tested — Swift compile:** `swift` and `xcodebuild` were not found on the Windows workstation (`Get-Command swift, xcodebuild -ErrorAction SilentlyContinue` produced no tool paths). No iOS builds/packages were invoked or installed by this worker.
- **Not tested — native tests:** five tests cover wire round-trip, invalid snooze/recurrence, stable future ordering/IDs, recovery serialization, and disabled-vs-deleted snooze retention. After the simulator build on macOS, run `python3 tool/ios_native_tests.py`; it selects an available iPhone simulator with iOS 26+ and invokes `xcodebuild test -only-testing:RunnerTests`, writing `build/qa/ios-native-tests.xcresult`. CI is configured to run this command; configuration/static checks are not a native execution result.
- **Not tested — runtime/physical device:** authorization grant/deny/revoke; silent/Focus behavior; custom audio decoding/copy; foreground/background/killed app alerts; App Intent metadata extraction; snooze with the app killed; disabled one-shot snooze retention; deletion; 56+8 cap; time/DST/travel; reboot before/after first unlock; partial replacement recovery and event replay/ack.
- Required CI: `flutter build ios --simulator --no-codesign` using a macOS runner and an iOS 26+ SDK to compile the AlarmKit branch. A successful unsigned simulator build will not prove physical-device ring behavior, signing, entitlements on a real profile, or an installable/distributable IPA.

Compilation risks to resolve in macOS CI: the Flutter 3.50 implicit-engine registrar bridge, SDK-dependent AlarmKit/App Intents existential typing and generated metadata, and the AVAudioFile conversion configuration. APIs were checked against current Apple source declarations; none of those checks substitutes for compiling this Swift implementation.

## Hosted build runner

The required macOS job now uses `macos-26-intel`. Run 47356556864 was cancelled
before any step executed: GitHub reported that no hosted runner acquired the
job, with an ARM capacity notice. This is infrastructure failure, not a Swift
build/test result. GitHub's [current runner reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
lists `macos-latest` as ARM and `macos-26-intel` as a standard Intel runner.
The SDK26+ guard, unsigned simulator build and RunnerTests remain required;
Intel execution is now verified by run47364544095, including all five native tests; physical delivery remains unverified.
