import 'package:timezone/timezone.dart' as tz;

import '../../audio/domain/shuffle_engine.dart';
import '../../audio/domain/sound.dart';
import 'alarm.dart';

/// Local wall-clock recurrence. Call initializeTimeZones in the application first.
class RecurrenceCalculator {
  List<DateTime> next(
    AlarmRecurrence recurrence, {
    required DateTime after,
    int count = 14,
  }) {
    if (count < 0 || count > 10000) throw ArgumentError.value(count, 'count');
    if (count == 0) return const [];
    final location = tz.getLocation(recurrence.timeZone);
    final local = tz.TZDateTime.from(after, location);
    final start = recurrence.oneShotDate ?? local;
    var date = DateTime.utc(start.year, start.month, start.day);
    final result = <DateTime>[];
    // At most a week between weekly occurrences, plus one skipped civil day.
    for (var days = 0; days < count * 8 + 8 && result.length < count; days++) {
      if (recurrence.oneShotDate != null ||
          recurrence.weekdays.contains(date.weekday)) {
        final instant = resolveLocal(
          location,
          date.year,
          date.month,
          date.day,
          recurrence.hour,
          recurrence.minute,
        );
        if (instant.isAfter(after) &&
            (result.isEmpty || instant.isAfter(result.last))) {
          result.add(instant);
        }
      }
      if (recurrence.oneShotDate != null) break;
      date = date.add(const Duration(days: 1));
    }
    return List.unmodifiable(result);
  }

  /// Fold: earlier instant only. Gap: first valid local minute after the gap.
  DateTime resolveLocal(
    tz.Location location,
    int year,
    int month,
    int day,
    int hour,
    int minute,
  ) {
    var wall = DateTime.utc(year, month, day, hour, minute);
    final offsets = location.zones.map((zone) => zone.offset).toSet();
    for (var skipped = 0; skipped <= 1440; skipped++) {
      final matches = <DateTime>[];
      for (final offset in offsets) {
        final instant = DateTime.fromMillisecondsSinceEpoch(
          wall.millisecondsSinceEpoch - offset,
          isUtc: true,
        );
        final actual = tz.TZDateTime.from(instant, location);
        if (actual.year == wall.year &&
            actual.month == wall.month &&
            actual.day == wall.day &&
            actual.hour == wall.hour &&
            actual.minute == wall.minute) {
          matches.add(instant);
        }
      }
      if (matches.isNotEmpty) {
        matches.sort();
        return matches.first;
      }
      wall = wall.add(const Duration(minutes: 1));
    }
    throw StateError('No valid local minute within one civil day');
  }
}

class PlannedOccurrence {
  PlannedOccurrence({
    required this.id,
    required this.alarmId,
    required this.fireAt,
    required this.label,
    required Iterable<String> soundUris,
    required this.snoozeMinutes,
    required this.vibration,
    required Iterable<Iterable<String>> snoozeSoundUris,
    required this.recurrence,
  }) : soundUris = List.unmodifiable(soundUris),
       snoozeSoundUris = List.unmodifiable(
         snoozeSoundUris.map((uris) => List<String>.unmodifiable(uris)),
       );
  final String id;
  final String alarmId;
  final DateTime fireAt;
  final String label;
  final List<String> soundUris;
  final int? snoozeMinutes;
  final bool vibration;
  final List<List<String>> snoozeSoundUris;
  final AlarmRecurrence recurrence;
  DateTime? snoozeAt(DateTime actionAt) => snoozeMinutes == null
      ? null
      : actionAt.toUtc().add(Duration(minutes: snoozeMinutes!));
  Map<String, dynamic> toJson() => {
    'id': id,
    'alarmId': alarmId,
    'fireAtMs': fireAt.millisecondsSinceEpoch,
    'label': label,
    'soundUris': soundUris,
    'snoozeMinutes': snoozeMinutes,
    'vibration': vibration,
    'snoozeSoundUris': snoozeSoundUris,
    'recurrence': recurrence.toJson(),
  };
  factory PlannedOccurrence.fromJson(Map<String, dynamic> json) =>
      PlannedOccurrence(
        id: json['id'] as String,
        alarmId: json['alarmId'] as String,
        fireAt: DateTime.fromMillisecondsSinceEpoch(
          json['fireAtMs'] as int,
          isUtc: true,
        ),
        label: json['label'] as String,
        soundUris: (json['soundUris'] as List).cast<String>(),
        snoozeMinutes: json['snoozeMinutes'] as int?,
        vibration: json['vibration'] as bool,
        snoozeSoundUris: (json['snoozeSoundUris'] as List).map(
          (s) => (s as List).cast<String>(),
        ),
        recurrence: AlarmRecurrence.fromJson(
          Map<String, dynamic>.from(json['recurrence'] as Map),
        ),
      );
}

/// Speculative state for horizon extension, never a source of confirmed history.
class PlanningCursor {
  const PlanningCursor({
    required this.state,
    required this.projectedHistory,
    this.after,
  });
  final ShuffleState state;
  final PlaybackHistory projectedHistory;
  final DateTime? after;
  Map<String, dynamic> toJson() => {
    'state': state.toJson(),
    'projectedHistory': projectedHistory.toJson(),
    'afterMs': after?.millisecondsSinceEpoch,
  };
  factory PlanningCursor.fromJson(Map<String, dynamic> json) => PlanningCursor(
    state: ShuffleState.fromJson(
      Map<String, dynamic>.from(json['state'] as Map),
    ),
    projectedHistory: PlaybackHistory.fromJson(
      Map<String, dynamic>.from(json['projectedHistory'] as Map),
    ),
    after: json['afterMs'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            json['afterMs'] as int,
            isUtc: true,
          ),
  );
}

class AlarmPlan {
  AlarmPlan({
    required Iterable<PlannedOccurrence> entries,
    required this.cursor,
    required Map<String, ShuffleState> statesAfterRing,
    Map<String, List<ShuffleState>> statesAfterSnooze = const {},
  }) : entries = List.unmodifiable(entries),
       statesAfterRing = Map.unmodifiable(statesAfterRing),
       statesAfterSnooze = Map.unmodifiable(
         statesAfterSnooze.map(
           (id, states) =>
               MapEntry(id, List<ShuffleState>.unmodifiable(states)),
         ),
       );
  final List<PlannedOccurrence> entries;
  final PlanningCursor cursor;

  /// A native ring event can commit this occurrence's state, never the final cursor.
  final Map<String, ShuffleState> statesAfterRing;

  /// Indexed in the same order as each entry's snoozeSoundUris.
  final Map<String, List<ShuffleState>> statesAfterSnooze;
  Map<String, dynamic> toJson() => {
    'entries': entries.map((e) => e.toJson()).toList(),
    'cursor': cursor.toJson(),
    'statesAfterRing': statesAfterRing.map(
      (id, state) => MapEntry(id, state.toJson()),
    ),
    'statesAfterSnooze': statesAfterSnooze.map(
      (id, states) =>
          MapEntry(id, states.map((state) => state.toJson()).toList()),
    ),
  };
  factory AlarmPlan.fromJson(Map<String, dynamic> json) => AlarmPlan(
    entries: (json['entries'] as List).map(
      (e) => PlannedOccurrence.fromJson(Map<String, dynamic>.from(e as Map)),
    ),
    cursor: PlanningCursor.fromJson(
      Map<String, dynamic>.from(json['cursor'] as Map),
    ),
    statesAfterRing: (json['statesAfterRing'] as Map).map(
      (id, state) => MapEntry(
        id as String,
        ShuffleState.fromJson(Map<String, dynamic>.from(state as Map)),
      ),
    ),
    statesAfterSnooze: (json['statesAfterSnooze'] as Map? ?? {}).map(
      (id, states) => MapEntry(
        id as String,
        (states as List)
            .map(
              (state) => ShuffleState.fromJson(
                Map<String, dynamic>.from(state as Map),
              ),
            )
            .toList(),
      ),
    ),
  );
}

class AlarmPlanner {
  AlarmPlanner({
    required this.engine,
    required this.clock,
    RecurrenceCalculator? recurrence,
  }) : recurrence = recurrence ?? RecurrenceCalculator();
  final ShuffleEngine engine;
  final DomainClock clock;
  final RecurrenceCalculator recurrence;

  AlarmPlan plan({
    required Alarm alarm,
    required AlarmSettings settings,
    required Iterable<Sound> sounds,
    PlaybackHistory? history,
    ShuffleState? state,
    PlanningCursor? cursor,
    Iterable<SoundCollection> collections = const [],
    int count = 14,
    int snoozeCount = 8,
    DateTime? after,
  }) {
    if (count < 0 || count > 10000) {
      throw ArgumentError.value(count, 'count');
    }
    if (snoozeCount < 0 || snoozeCount > 100) {
      throw ArgumentError.value(snoozeCount, 'snoozeCount');
    }
    final effective = alarm.overrides.resolve(settings);
    var simulatedHistory =
        cursor?.projectedHistory ?? history ?? PlaybackHistory();
    var simulatedState = cursor?.state ?? state ?? ShuffleState();
    final start = after ?? cursor?.after ?? clock();
    final dates = recurrence.next(
      alarm.recurrence,
      after: start,
      count: alarm.enabled ? count : 0,
    );
    final collection = collections
        .where((c) => c.id == effective.collectionId)
        .firstOrNull;
    final selectedIds = effective.collectionId == null
        ? effective.soundIds
        : collection?.soundIds ?? <String>[];
    // Empty assignment is explicitly fallback only, never the entire library.
    final available = <String, Sound>{};
    for (final sound in sounds) {
      if (sound.available) available.putIfAbsent(sound.id, () => sound);
    }
    final pool = [
      for (final id in selectedIds.toSet())
        if (available.containsKey(id)) available[id]!,
    ];
    final location = tz.getLocation(alarm.recurrence.timeZone);
    final entries = <PlannedOccurrence>[];
    final states = <String, ShuffleState>{};
    final snoozeStates = <String, List<ShuffleState>>{};
    String dayKey(DateTime value) {
      final local = tz.TZDateTime.from(value, location);
      return '${local.year}-${local.month}-${local.day}';
    }

    List<String> chain(Sound sound) => <String>{
      sound.uri,
      ...pool.where((s) => s.id != sound.id).map((s) => s.uri),
      bundledFallback.uri,
    }.toList();
    for (final date in dates) {
      final id = '${alarm.id}:${date.millisecondsSinceEpoch}';
      final choice = engine.select(
        config: effective.shuffle,
        pool: pool,
        state: simulatedState,
        history: simulatedHistory,
        at: date,
        dayKey: dayKey(date),
        dailySeed: alarm.id,
      );
      simulatedState = choice.state;
      states[id] = simulatedState;
      simulatedHistory = simulatedHistory.record(
        PlaybackRecord(eventId: 'plan:$id', soundId: choice.sound.id, at: date),
      );
      var snoozeState = simulatedState;
      var snoozeHistory = simulatedHistory;
      final snoozes = <List<String>>[];
      snoozeStates[id] = [];
      if (effective.snoozeEnabled) {
        for (var i = 1; i <= snoozeCount; i++) {
          final at = date.add(Duration(minutes: effective.snoozeMinutes * i));
          final next = engine.select(
            config: effective.shuffle,
            pool: pool,
            state: snoozeState,
            history: snoozeHistory,
            trigger: SelectionTrigger.snooze,
            at: at,
            dayKey: dayKey(at),
            dailySeed: alarm.id,
          );
          snoozes.add(chain(next.sound));
          snoozeState = next.state;
          snoozeStates[id]!.add(snoozeState);
          snoozeHistory = snoozeHistory.record(
            PlaybackRecord(
              eventId: 'plan:$id:snooze:$i',
              soundId: next.sound.id,
              at: at,
            ),
          );
        }
      }
      entries.add(
        PlannedOccurrence(
          id: id,
          alarmId: alarm.id,
          fireAt: date,
          label: alarm.label,
          soundUris: chain(choice.sound),
          snoozeMinutes: effective.snoozeEnabled
              ? effective.snoozeMinutes
              : null,
          vibration: effective.vibration,
          snoozeSoundUris: snoozes,
          recurrence: alarm.recurrence,
        ),
      );
    }
    return AlarmPlan(
      entries: entries,
      statesAfterRing: states,
      statesAfterSnooze: snoozeStates,
      cursor: PlanningCursor(
        state: simulatedState,
        projectedHistory: simulatedHistory,
        after: dates.isEmpty ? start : dates.last,
      ),
    );
  }
}
