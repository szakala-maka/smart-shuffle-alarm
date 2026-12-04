import '../../audio/domain/shuffle_engine.dart';
import '../../audio/domain/sound.dart';
import '../domain/alarm.dart';
import '../domain/alarm_planner.dart';

/// A value emitted only after database commits. Nested platform JSON is frozen.
class AlarmSnapshot {
  AlarmSnapshot({
    required Iterable<Alarm> alarms,
    required Iterable<Sound> sounds,
    required Iterable<SoundCollection> collections,
    required this.settings,
    required this.theme,
    required this.timeZone,
    required Iterable<PlannedOccurrence> planned,
    required Map<String, PlaybackHistory> history,
    required Map<String, ShuffleState> shuffleStates,
    required Map<String, dynamic> nativeStatus,
    required this.schedulingPending,
    this.lastError,
  }) : alarms = List.unmodifiable(alarms),
       sounds = List.unmodifiable(sounds),
       collections = List.unmodifiable(collections),
       planned = List.unmodifiable(planned.map(_freezeOccurrence)),
       history = Map.unmodifiable(history),
       shuffleStates = Map.unmodifiable(shuffleStates),
       nativeStatus = _freezeMap(nativeStatus);

  final List<Alarm> alarms;
  final List<Sound> sounds;
  final List<SoundCollection> collections;
  final AlarmSettings settings;
  final String theme;
  final String timeZone;
  final List<PlannedOccurrence> planned;
  final Map<String, PlaybackHistory> history;
  final Map<String, ShuffleState> shuffleStates;
  final Map<String, dynamic> nativeStatus;
  final bool schedulingPending;
  final String? lastError;

  Map<String, dynamic>? get activeEntry {
    final entry = nativeStatus['activeEntry'];
    return entry is Map<String, dynamic> ? entry : null;
  }

  List<Map<String, dynamic>> get pendingEntries => List.unmodifiable(
    (nativeStatus['pendingEntries'] as List? ?? const <Object>[]).map(
      (e) => e as Map<String, dynamic>,
    ),
  );

  /// Native pending entries include snoozes, even for consumed one-shot alarms.
  DateTime? get nextAlarmAt {
    final times = pendingEntries
        .map((e) => e['fireAtMs'])
        .whereType<int>()
        .toList();
    if (times.isEmpty) {
      times.addAll(planned.map((e) => e.fireAt.millisecondsSinceEpoch));
    }
    if (times.isEmpty) return null;
    times.sort();
    return DateTime.fromMillisecondsSinceEpoch(times.first, isUtc: true);
  }
}

Map<String, dynamic> _freezeMap(Map<String, dynamic> value) =>
    Map.unmodifiable(value.map((key, value) => MapEntry(key, _freeze(value))));

Object? _freeze(Object? value) {
  if (value is Map) return _freezeMap(Map<String, dynamic>.from(value));
  if (value is List) return List<Object?>.unmodifiable(value.map(_freeze));
  return value;
}

PlannedOccurrence _freezeOccurrence(PlannedOccurrence entry) =>
    PlannedOccurrence(
      id: entry.id,
      alarmId: entry.alarmId,
      fireAt: entry.fireAt,
      label: entry.label,
      soundUris: entry.soundUris,
      snoozeMinutes: entry.snoozeMinutes,
      vibration: entry.vibration,
      snoozeSoundUris: entry.snoozeSoundUris,
      recurrence: entry.recurrence,
      selectionProgram: entry.selectionProgram == null
          ? null
          : _freezeMap(entry.selectionProgram!),
    );
