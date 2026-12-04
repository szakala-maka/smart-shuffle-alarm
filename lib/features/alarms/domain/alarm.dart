import '../../audio/domain/shuffle_engine.dart';

class AlarmSettings {
  AlarmSettings({
    this.snoozeEnabled = true,
    this.snoozeMinutes = 9,
    this.vibration = true,
    ShuffleConfig? shuffle,
    Iterable<String> soundIds = const [],
    this.collectionId,
  }) : shuffle = shuffle ?? ShuffleConfig(),
       soundIds = List.unmodifiable(soundIds) {
    if (snoozeMinutes < 1 || snoozeMinutes > 1440) {
      throw ArgumentError.value(snoozeMinutes, 'snoozeMinutes');
    }
  }
  final bool snoozeEnabled;
  final int snoozeMinutes;
  final bool vibration;
  final ShuffleConfig shuffle;
  final List<String> soundIds;
  final String? collectionId;
  Map<String, dynamic> toJson() => {
    'snoozeEnabled': snoozeEnabled,
    'snoozeMinutes': snoozeMinutes,
    'vibration': vibration,
    'shuffle': shuffle.toJson(),
    'soundIds': soundIds,
    'collectionId': collectionId,
  };
  factory AlarmSettings.fromJson(Map<String, dynamic> json) => AlarmSettings(
    snoozeEnabled: json['snoozeEnabled'] as bool? ?? true,
    snoozeMinutes: json['snoozeMinutes'] as int? ?? 9,
    vibration: json['vibration'] as bool? ?? true,
    shuffle: json['shuffle'] == null
        ? null
        : ShuffleConfig.fromJson(
            Map<String, dynamic>.from(json['shuffle'] as Map),
          ),
    soundIds: (json['soundIds'] as List? ?? []).cast<String>(),
    collectionId: json['collectionId'] as String?,
  );
}

/// Null means inherit. An empty soundIds list explicitly requests fallback only.
class AlarmOverrides {
  AlarmOverrides({
    this.snoozeEnabled,
    this.snoozeMinutes,
    this.vibration,
    this.shuffle,
    Iterable<String>? soundIds,
    this.collectionId,
  }) : soundIds = soundIds == null ? null : List.unmodifiable(soundIds) {
    if (snoozeMinutes != null &&
        (snoozeMinutes! < 1 || snoozeMinutes! > 1440)) {
      throw ArgumentError.value(snoozeMinutes, 'snoozeMinutes');
    }
  }
  final bool? snoozeEnabled;
  final int? snoozeMinutes;
  final bool? vibration;
  final ShuffleConfig? shuffle;
  final List<String>? soundIds;
  final String? collectionId;
  AlarmSettings resolve(AlarmSettings global) => AlarmSettings(
    snoozeEnabled: snoozeEnabled ?? global.snoozeEnabled,
    snoozeMinutes: snoozeMinutes ?? global.snoozeMinutes,
    vibration: vibration ?? global.vibration,
    shuffle: shuffle ?? global.shuffle,
    soundIds: soundIds ?? global.soundIds,
    collectionId:
        collectionId ?? (soundIds == null ? global.collectionId : null),
  );
  Map<String, dynamic> toJson() => {
    'snoozeEnabled': snoozeEnabled,
    'snoozeMinutes': snoozeMinutes,
    'vibration': vibration,
    'shuffle': shuffle?.toJson(),
    'soundIds': soundIds,
    'collectionId': collectionId,
  };
  factory AlarmOverrides.fromJson(Map<String, dynamic> json) => AlarmOverrides(
    snoozeEnabled: json['snoozeEnabled'] as bool?,
    snoozeMinutes: json['snoozeMinutes'] as int?,
    vibration: json['vibration'] as bool?,
    shuffle: json['shuffle'] == null
        ? null
        : ShuffleConfig.fromJson(
            Map<String, dynamic>.from(json['shuffle'] as Map),
          ),
    soundIds: (json['soundIds'] as List?)?.cast<String>(),
    collectionId: json['collectionId'] as String?,
  );
}

class AlarmRecurrence {
  AlarmRecurrence({
    required this.hour,
    required this.minute,
    required this.timeZone,
    Iterable<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
    this.oneShotDate,
  }) : weekdays = Set.unmodifiable(weekdays) {
    if (hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        this.weekdays.any((d) => d < 1 || d > 7) ||
        (this.weekdays.isEmpty && oneShotDate == null)) {
      throw ArgumentError('Invalid recurrence');
    }
  }
  final int hour;
  final int minute;
  final String timeZone;
  final Set<int> weekdays;

  /// Local calendar date; its time and zone are ignored. A one-shot overrides weekdays.
  final DateTime? oneShotDate;
  Map<String, dynamic> toJson() => {
    'hour': hour,
    'minute': minute,
    'timeZone': timeZone,
    'weekdays': weekdays.toList()..sort(),
    'oneShotDate': oneShotDate?.toIso8601String(),
  };
  factory AlarmRecurrence.fromJson(Map<String, dynamic> json) =>
      AlarmRecurrence(
        hour: json['hour'] as int,
        minute: json['minute'] as int,
        timeZone: json['timeZone'] as String,
        weekdays: (json['weekdays'] as List).cast<int>(),
        oneShotDate: json['oneShotDate'] == null
            ? null
            : DateTime.parse(json['oneShotDate'] as String),
      );
}

class Alarm {
  Alarm({
    required this.id,
    required this.recurrence,
    this.label = '',
    this.enabled = true,
    AlarmOverrides? overrides,
  }) : overrides = overrides ?? AlarmOverrides() {
    if (id.isEmpty) throw ArgumentError.value(id, 'id');
  }
  final String id;
  final String label;
  final bool enabled;
  final AlarmRecurrence recurrence;
  final AlarmOverrides overrides;
  Alarm copyWith({
    String? label,
    bool? enabled,
    AlarmRecurrence? recurrence,
    AlarmOverrides? overrides,
  }) => Alarm(
    id: id,
    label: label ?? this.label,
    enabled: enabled ?? this.enabled,
    recurrence: recurrence ?? this.recurrence,
    overrides: overrides ?? this.overrides,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'enabled': enabled,
    'recurrence': recurrence.toJson(),
    'overrides': overrides.toJson(),
  };
  factory Alarm.fromJson(Map<String, dynamic> json) => Alarm(
    id: json['id'] as String,
    label: json['label'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    recurrence: AlarmRecurrence.fromJson(
      Map<String, dynamic>.from(json['recurrence'] as Map),
    ),
    overrides: AlarmOverrides.fromJson(
      Map<String, dynamic>.from(json['overrides'] as Map? ?? {}),
    ),
  );
}
