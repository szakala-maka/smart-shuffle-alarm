import 'dart:math';

import 'sound.dart';

enum ShuffleMode { random, noRepeat, sequential, weighted, daily, smart }

enum ShuffleFrequency { ring, day, snooze, dismiss, activations, manual }

enum SelectionTrigger { ring, snooze, dismiss, manual }

typedef DomainClock = DateTime Function();

class ShuffleConfig {
  ShuffleConfig({
    this.mode = ShuffleMode.noRepeat,
    this.frequency = ShuffleFrequency.ring,
    this.everyN = 1,
    this.recencyHalfLife = const Duration(days: 3),
    this.preventImmediateRepeat = true,
  }) {
    if (everyN < 1 || recencyHalfLife.inMilliseconds < 1) {
      throw ArgumentError('everyN and recencyHalfLife must be positive');
    }
  }
  final ShuffleMode mode;
  final ShuffleFrequency frequency;
  final int everyN;
  final Duration recencyHalfLife;
  final bool preventImmediateRepeat;
  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'frequency': frequency.name,
    'everyN': everyN,
    'recencyHalfLifeMs': recencyHalfLife.inMilliseconds,
    'preventImmediateRepeat': preventImmediateRepeat,
  };
  factory ShuffleConfig.fromJson(Map<String, dynamic> json) => ShuffleConfig(
    mode: ShuffleMode.values.byName(json['mode'] as String),
    frequency: ShuffleFrequency.values.byName(json['frequency'] as String),
    everyN: json['everyN'] as int? ?? 1,
    recencyHalfLife: Duration(
      milliseconds: json['recencyHalfLifeMs'] as int? ?? 259200000,
    ),
    preventImmediateRepeat: json['preventImmediateRepeat'] as bool? ?? true,
  );
}

class PlaybackRecord {
  const PlaybackRecord({
    required this.eventId,
    required this.soundId,
    required this.at,
  });
  final String eventId;
  final String soundId;
  final DateTime at;
  Map<String, dynamic> toJson() => {
    'eventId': eventId,
    'soundId': soundId,
    'atMs': at.millisecondsSinceEpoch,
  };
  factory PlaybackRecord.fromJson(Map<String, dynamic> json) => PlaybackRecord(
    eventId: json['eventId'] as String,
    soundId: json['soundId'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(json['atMs'] as int, isUtc: true),
  );
}

/// Actual playback only. Planned choices must never be appended to this value.
class PlaybackHistory {
  PlaybackHistory([Iterable<PlaybackRecord> records = const []])
    : records = List.unmodifiable(records);
  final List<PlaybackRecord> records;
  PlaybackHistory record(PlaybackRecord value) =>
      records.any((r) => r.eventId == value.eventId)
      ? this
      : PlaybackHistory([...records, value]);
  DateTime? lastPlayed(String soundId) {
    DateTime? latest;
    for (final record in records) {
      if (record.soundId == soundId &&
          (latest == null || record.at.isAfter(latest))) {
        latest = record.at;
      }
    }
    return latest;
  }

  String? get lastSoundId {
    PlaybackRecord? latest;
    for (final record in records) {
      if (latest == null || record.at.isAfter(latest.at)) latest = record;
    }
    return latest?.soundId;
  }

  Map<String, dynamic> toJson() => {
    'records': records.map((r) => r.toJson()).toList(),
  };
  factory PlaybackHistory.fromJson(Map<String, dynamic> json) =>
      PlaybackHistory(
        (json['records'] as List).map(
          (r) => PlaybackRecord.fromJson(Map<String, dynamic>.from(r as Map)),
        ),
      );
}

/// Persist confirmed state separately from an AlarmPlan's speculative cursor.
class ShuffleState {
  ShuffleState({
    this.currentSoundId,
    Iterable<String> bag = const [],
    Iterable<String> knownPool = const [],
    this.lastDayKey,
    this.activations = 0,
  }) : bag = List.unmodifiable(bag),
       knownPool = List.unmodifiable(knownPool) {
    if (activations < 0) throw ArgumentError.value(activations, 'activations');
  }
  final String? currentSoundId;
  final List<String> bag;
  final List<String> knownPool;
  final String? lastDayKey;
  final int activations;
  Map<String, dynamic> toJson() => {
    'currentSoundId': currentSoundId,
    'bag': bag,
    'knownPool': knownPool,
    'lastDayKey': lastDayKey,
    'activations': activations,
  };
  factory ShuffleState.fromJson(Map<String, dynamic> json) => ShuffleState(
    currentSoundId: json['currentSoundId'] as String?,
    bag: (json['bag'] as List? ?? []).cast<String>(),
    knownPool: (json['knownPool'] as List? ?? []).cast<String>(),
    lastDayKey: json['lastDayKey'] as String?,
    activations: json['activations'] as int? ?? 0,
  );
}

class ShuffleSelection {
  const ShuffleSelection({
    required this.sound,
    required this.state,
    required this.history,
  });
  final Sound sound;
  final ShuffleState state;

  /// Unchanged; commit an observed native playback event explicitly.
  final PlaybackHistory history;
}

class ShuffleEngine {
  ShuffleEngine({required this.random, required this.clock});
  final Random random;
  final DomainClock clock;

  ShuffleSelection select({
    required ShuffleConfig config,
    required Iterable<Sound> pool,
    required ShuffleState state,
    required PlaybackHistory history,
    SelectionTrigger trigger = SelectionTrigger.ring,
    DateTime? at,
    String? dayKey,
    String dailySeed = '',
  }) {
    final now = at ?? clock();
    final day = dayKey ?? '${now.year}-${now.month}-${now.day}';
    final unique = <String, Sound>{};
    for (final sound in pool) {
      if (sound.available) unique.putIfAbsent(sound.id, () => sound);
    }
    final sounds = unique.values.toList();
    final ids = unique.keys.toList();
    final current = unique[state.currentSoundId];
    final activation =
        trigger == SelectionTrigger.ring || trigger == SelectionTrigger.snooze;
    final count = state.activations + (activation ? 1 : 0);
    final change =
        current == null ||
        trigger == SelectionTrigger.manual ||
        switch (config.frequency) {
          ShuffleFrequency.ring => activation,
          ShuffleFrequency.day => state.lastDayKey != day,
          ShuffleFrequency.snooze => trigger == SelectionTrigger.snooze,
          ShuffleFrequency.dismiss => trigger == SelectionTrigger.dismiss,
          ShuffleFrequency.activations =>
            activation && state.activations % config.everyN == 0,
          ShuffleFrequency.manual => false,
        };
    var bag = state.bag.where(unique.containsKey).toList();
    Sound selected = current ?? bundledFallback;
    if (change && sounds.isNotEmpty) {
      switch (config.mode) {
        case ShuffleMode.random:
          selected = sounds[random.nextInt(sounds.length)];
        case ShuffleMode.noRepeat:
          final added = ids
              .where((id) => !state.knownPool.contains(id) && !bag.contains(id))
              .toList();
          if (bag.isEmpty && added.isEmpty || state.knownPool.isEmpty) {
            bag = [...ids]..shuffle(random);
          } else if (added.isNotEmpty) {
            bag = [...bag, ...added]..shuffle(random);
          }
          // Avoid a repeat at cycle boundaries, without dropping any member.
          if (bag.length > 1 && bag.first == state.currentSoundId) {
            final first = bag.removeAt(0);
            bag.add(first);
          }
          selected = unique[bag.removeAt(0)]!;
        case ShuffleMode.sequential:
          final index = ids.indexOf(state.currentSoundId ?? '');
          selected = sounds[(index + 1) % sounds.length];
        case ShuffleMode.weighted:
          selected = _weighted(sounds, sounds.map((s) => s.weight).toList());
        case ShuffleMode.daily:
          // FNV-1a is stable across VM processes; String.hashCode is not.
          final stable = [...sounds]..sort((a, b) => a.id.compareTo(b.id));
          var hash = 2166136261;
          for (final unit in '$dailySeed|$day'.codeUnits) {
            hash = ((hash ^ unit) * 16777619) & 0xffffffff;
          }
          selected = stable[hash % stable.length];
        case ShuffleMode.smart:
          final previous = state.currentSoundId ?? history.lastSoundId;
          final weights = sounds.map((s) {
            if (config.preventImmediateRepeat &&
                sounds.length > 1 &&
                s.id == previous) {
              return 0.0;
            }
            final last = history.lastPlayed(s.id);
            final elapsed = last == null
                ? null
                : max(0, now.difference(last).inMilliseconds);
            final penalty = elapsed == null
                ? 1.0
                : 1 - pow(0.5, elapsed / config.recencyHalfLife.inMilliseconds);
            return (s.weight * penalty).toDouble();
          }).toList();
          final eligible = [
            for (var i = 0; i < sounds.length; i++)
              if (!(config.preventImmediateRepeat &&
                  sounds.length > 1 &&
                  sounds[i].id == previous))
                sounds[i],
          ];
          if (weights.every((w) => w == 0)) {
            selected = eligible[random.nextInt(eligible.length)];
          } else {
            selected = _weighted(sounds, weights);
          }
      }
    }
    return ShuffleSelection(
      sound: selected,
      history: history,
      state: ShuffleState(
        currentSoundId: selected.id,
        bag: bag,
        knownPool: change ? ids : state.knownPool,
        lastDayKey: day,
        activations: count,
      ),
    );
  }

  Sound _weighted(List<Sound> sounds, List<double> weights) {
    // Scale before summing to prevent finite large weights overflowing.
    final largest = weights.reduce(max);
    if (largest == 0) return sounds[random.nextInt(sounds.length)];
    final normalized = weights.map((w) => w / largest).toList();
    var target = random.nextDouble() * normalized.reduce((a, b) => a + b);
    for (var i = 0; i < sounds.length; i++) {
      target -= normalized[i];
      if (target < 0) return sounds[i];
    }
    return sounds.last;
  }
}
