# Shuffle domain and planning

The domain imports Dart libraries and `timezone` only. File checks, decoding,
database transactions, platform scheduling, and network operations belong to
the data and platform layers. The application must initialize the timezone
database before planning. An unknown zone fails explicitly; silently treating a
local alarm as UTC could ring at the wrong hour.

## Public interface

- `alarms/domain/domain.dart` exports `Alarm`, `AlarmRecurrence`,
  `AlarmSettings`, `AlarmOverrides`, `RecurrenceCalculator`, `AlarmPlanner`,
  `PlannedOccurrence`, `AlarmPlan`, and `PlanningCursor`.
- `audio/domain/domain.dart` exports `Sound`, `SoundCollection`, `SoundSource`,
  `ShuffleConfig`, `ShuffleState`, `PlaybackHistory`, `PlaybackRecord`,
  `ShuffleEngine`, selection enums/results, and cache policy models.
- Models own immutable copies of collections and expose `toJson`/`fromJson` for
  persisted values. Enum names form part of that version-1 JSON schema.
- Construct `ShuffleEngine(random: Random(seed), clock: clock)` and
  `AlarmPlanner(engine: engine, clock: clock)`. Tests inject both sources.
- Call `planner.plan(alarm: alarm, settings: globalSettings, sounds: library,
  collections: collections, history: confirmedHistory, state: confirmedState)`.
  The default horizon is 14 occurrences, each with 8 preselected snooze choices.
  The plan and its entries also expose an optional `selectionProgram`, with
  256 action-indexed selection draws and, for daily mode, 366 date-indexed choices.
  `programChoiceCount` and `programDayCount` configure these bounded horizons.

Nullable override fields inherit global settings; `false` and an empty list
remain explicit choices. The nullable `shuffle` field overrides the whole
configuration. Editing one shuffle field should first copy the resolved config.
An empty sound assignment, deleted collection, or pool without available members
selects the bundled fallback. Collections resolve against IDs, never filenames.
An explicit per-alarm sound list also clears an inherited collection assignment;
an explicit per-alarm collection takes precedence over that list. Sequential
order follows the assignment's ID order rather than the library's storage order.

## Selection modes

| Mode | Rule |
| --- | --- |
| Random | Uniform draw over available unique sound IDs. Repeats allowed. |
| No repeat | Fisher-Yates shuffled bag; drain every member before refilling. Avoid an immediate repeat across cycle boundaries when there is another member. |
| Sequential | Follow caller pool order, wrapping to the first member. A deleted current member restarts at the first available sound. |
| Weighted | Proportional draw from nonnegative user weights. Scale by the largest weight before summation to avoid overflow. All-zero pools draw uniformly. |
| Daily | Stable FNV-1a hash of alarm seed plus local calendar day, over sound IDs sorted lexically. Independent of RNG state and pool order. A changed pool can change the daily choice. |
| Smart | Base weight times the recency factor below, with the immediate previous sound removed when alternatives exist. |

Smart recency factor is `1 - 2^(-elapsed / halfLife)`, default half-life three
days. Never-played sounds have factor 1. Negative elapsed time is clamped to 0.
The immediate-repeat rule sets the previous sound's effective weight to 0.
If all effective weights are zero, draw uniformly among sounds allowed by that
rule. A singleton pool always remains playable. Speculative smart planning uses
a separate projected history, never committed playback history.

Unavailable sounds are excluded before selection and duplicate IDs are collapsed.
The no-repeat bag removes deleted IDs and mixes newly added IDs into its remaining
members. Newly added IDs remain detectable even when the frequency holds the
current choice. No-repeat cycles across a changing pool are intentionally
defined by this reconciliation rather than an obsolete collection snapshot.

## Frequencies and events

| Frequency | Selection trigger |
| --- | --- |
| Ring | Every audible activation, including snooze playback. |
| Day | First event on a different local calendar day. |
| Snooze | Each snooze activation; ordinary scheduled rings hold the current sound. |
| Dismiss | A dismissal selects the sound for the next activation. |
| Every N activations | Select at activation 1, N+1, 2N+1, etc.; ring and snooze increment the counter. |
| Manual | Explicit manual selection. |

An uninitialized or removed current sound is resolved immediately for every
frequency. A manual trigger always requests a new selection. The engine's
`select` method returns a new state and the unchanged history. Record actual
playback separately using `history.record(PlaybackRecord(...))`; duplicate native
event IDs do not append duplicate history. `lastPlayed` handles out-of-order
event delivery by comparing timestamps.

## Planning and the native boundary

Selection happens at **schedule time**. The returned occurrence JSON matches
`docs/PROGRESS.md`'s platform contract: absolute UTC milliseconds, sound URI
fallback chain, nullable snooze minutes, vibration, recurrence metadata, and
ordered snooze URI chains. The selected URI comes first, other available local
pool members follow, and `asset:///sounds/fallback.wav` is always present. If the
pool is empty that fallback is the sole URI. Native code must handle decode or
file failures and provide the bundled sound without invoking Dart.

`AlarmPlan.cursor` contains **speculative** state, projected history, and horizon
end time. Persist it separately for extending an unchanged plan. A refresh caused
by an edit, actual event, or timezone change must start from confirmed state and
history. Do not copy the cursor into confirmed state or the user's history.
`statesAfterRing[occurrenceId]` and `statesAfterSnooze[occurrenceId][snoozeIndex]`
provide occurrence-specific snapshots for replay. Actual selected audio may
differ after native fallback; event replay must record the observed sound and
reconcile `currentSoundId` accordingly. Only acknowledge events after the
history/state transaction is durable.

The nominal snooze branches remain available for legacy/native notification
consumers. Projected snooze history does not affect the following nominal ring.
Android program-backed playback instead consumes one per-alarm selection tape
according to actual actions. It holds the chosen sound for manual/dismiss/snooze
frequencies, counts both scheduled and snoozed activations for every N, skips
missed entries without consuming a draw, and maps actual local dates for daily
mode. An arbitrary number of snoozes within the tape's horizon no longer relies
on a speculative occurrence branch. Native recurrence extends timing beyond
the fourteen entries without resetting the program.

The version-1 JSON program is `{version, id, frequency, everyN, mode, timeZone,
initialState, initialSoundUris, sounds, choices, dailyChoices}`. Each choice is
`{index, soundId, soundUris, state}`; `state` is a full Dart-generated
`ShuffleState`, including its remaining bag and known pool. `sounds` maps URI to
sound ID. A daily map uses unpadded `YYYY-M-D` keys matching `ShuffleEngine`,
and includes `firstDayKey`/`lastDayKey` in the program. Initial and per-choice
states are speculative until consumed; native overlays actual activation count
and day. Forced manual draws build the tape without inflating confirmed
activations. Choice times/projected history are schedule-time estimates; smart
weights cannot be recalculated from arbitrary actual intervals while Dart is
absent. Native never draws random numbers or calculates a new sound choice.

Send `AlarmPlan.selectionProgram` on all alarm definitions, including disabled
ones with pending native snoozes. Entries carry it as well for compatibility with
existing channel callers. Identical content preserves native program state on
reconciliation; replacement must follow event replay. Program events carry
`programId`, `programIndex`, `programCursor`, `activation`, `shuffleState`,
`selectedSoundId`, `actualSoundId` after playback, and `programExhausted`.
Replay `shuffleState` ahead of nominal branch snapshots. A dismiss snapshot
contains the **next** selected sound, whereas its played URI belongs to the
previous activation. Record actual playback in history only for ring events.
See `ANDROID.md` for the channel and durable-state contract.

Programs remain finite. Native holds the last local fallback chain and reports
exhaustion rather than wrapping the tape. A daily map only covers its declared
dates. Replenish after replay on app resume; do not claim unlimited killed-app
shuffle parity. Legacy payloads still cycle finite snooze branches. iOS
notifications select their sound at scheduling and do not autonomously consume
Android's action-indexed program.

Randomness is injected rather than persisted as a VM-specific `Random` internal
state. Persisted plans preserve already selected choices. Identical inputs,
seed, and call sequence reproduce results; rebuilding from a fresh unseeded RNG
may choose a different future plan. Stable daily mode does not have this limit.

## Calendar policy

Weekdays use ISO 1 (Monday) through 7 (Sunday). One-shot dates use their calendar
components in the configured IANA zone, overriding weekdays. Recurrence is
strictly after the given clock instant. Calendar days advance as civil dates,
not elapsed 24-hour durations. UTC output therefore preserves local hours across
DST and changes when the configured timezone changes.

- Spring gap: clamp to the first valid minute after the gap. In New York on
  2026-03-08, 02:30 becomes 03:00.
- Autumn fold: choose the earlier instant only. Replanning between the two
  occurrences skips the later duplicate and advances to the following day.
- An entirely skipped civil date advances to its first valid following minute;
  equal instants from adjacent dates are deduplicated.
- Snooze uses elapsed UTC minutes from the actual action timestamp, preserving
  its duration through clock-offset transitions.

## Cache policy

`CachePolicy.evict` is pure: it returns IDs to delete and the remaining byte
count. It first removes unverified files and, when configured, played files,
then evicts least-recently-accessed files until within budget. Ties use IDs for
determinism. Pinned files and IDs referenced by pending native plans are always
protected, including when invalid or larger than the budget. The caller must
handle `withinBudget == false` rather than removing scheduled audio. Validation,
checksums, retries, disk operations, and provider downloads are outside this
policy.

## Verification

Seeded tests in `test/domain/` cover all modes/frequencies, weight distribution,
smart recency, changed/missing/empty pools, history deduplication, JSON round trips,
inheritance, the native payload, speculative state isolation, recurrence, timezone
changes, DST gaps/folds, snooze arithmetic, and cache protection. Run
`flutter test test/domain` and scoped `dart analyze` after dependency resolution.
On 2026-12-04, `flutter test test/domain` completed with **45 tests passed**
(**unit-tested**). Tests include a wholly skipped civil date in Pacific/Apia,
held-frequency pool changes, assignment order, and separate snooze snapshots.
`dart analyze lib/features/alarms/domain lib/features/audio/domain test/domain`
completed with **No issues found**. `dart format` on those owned directories
reported 10 files with 0 changes on the final pass.
Native consumption and real ring behavior are **not tested** by these domain
tests; platform integration and physical-device verification remain separate.

After adding the Android selection-program planner, `flutter test test/domain`
completed with **51 tests passed** (**unit-tested**, 2026-12-04). The six added
tests cover all frequency payloads/confirmed initial state, no-repeat tape
continuation, daily calendar mapping across DST, disabled-alarm program retention,
stable content IDs/legacy JSON and bounded horizon validation. Scoped
`dart analyze lib/features/alarms/domain lib/features/audio/domain test/domain`
completed with **No issues found**; formatting the two changed Dart files passed.
Android JVM tests, compilation and emulator behavior are **not tested by this
implementation agent** and must be recorded separately by the parent.
