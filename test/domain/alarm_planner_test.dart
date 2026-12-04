import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/domain.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/domain.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  setUpAll(tzdata.initializeTimeZones);
  DateTime clock() => DateTime.utc(2026, 12, 4, 0);
  AlarmPlanner planner([int seed = 42]) => AlarmPlanner(
    engine: ShuffleEngine(random: Random(seed), clock: clock),
    clock: clock,
  );
  Alarm alarm({
    String zone = 'UTC',
    int hour = 8,
    int minute = 0,
    Iterable<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
    AlarmOverrides? overrides,
  }) => Alarm(
    id: 'alarm',
    label: 'Wake up',
    recurrence: AlarmRecurrence(
      hour: hour,
      minute: minute,
      timeZone: zone,
      weekdays: weekdays,
    ),
    overrides: overrides,
  );
  final sounds = [
    for (final id in ['a', 'b', 'c'])
      Sound(id: id, name: id, uri: 'file:///$id.wav'),
  ];
  AlarmSettings settings({ShuffleConfig? shuffle}) =>
      AlarmSettings(soundIds: ['a', 'b', 'c'], shuffle: shuffle);

  test('nullable overrides inherit and false/empty remain explicit', () {
    final global = AlarmSettings(
      snoozeMinutes: 15,
      vibration: true,
      soundIds: ['a'],
    );
    final resolved = AlarmOverrides(
      snoozeEnabled: false,
      vibration: false,
      soundIds: [],
    ).resolve(global);
    expect(resolved.snoozeMinutes, 15);
    expect(resolved.snoozeEnabled, isFalse);
    expect(resolved.vibration, isFalse);
    expect(resolved.soundIds, isEmpty);
    expect(
      AlarmOverrides.fromJson(AlarmOverrides().toJson())
          .resolve(global)
          .toJson(),
      global.toJson(),
    );
  });

  test('14 occurrence default, native contract, ordered fallback and JSON', () {
    final plan = planner().plan(
      alarm: alarm(),
      settings: settings(),
      sounds: sounds,
    );
    expect(plan.entries.length, 14);
    expect(plan.entries.first.fireAt, DateTime.utc(2026, 12, 4, 8));
    final first = plan.entries.first;
    expect(first.soundUris.last, bundledFallback.uri);
    expect(first.soundUris.toSet().length, first.soundUris.length);
    expect(
      first.toJson().keys,
      containsAll([
        'id',
        'alarmId',
        'fireAtMs',
        'label',
        'soundUris',
        'snoozeMinutes',
        'vibration',
        'snoozeSoundUris',
        'recurrence',
      ]),
    );
    expect(first.snoozeSoundUris.length, 8);
    expect(
      AlarmPlan.fromJson(
        jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>,
      ).toJson(),
      plan.toJson(),
    );
    expect(Alarm.fromJson(alarm().toJson()).toJson(), alarm().toJson());
  });

  test('planning never changes confirmed history or state and cursor extends horizon', () {
    final engine = planner();
    final state = ShuffleState();
    final history = PlaybackHistory();
    final plan = engine.plan(
      alarm: alarm(),
      settings: settings(),
      sounds: sounds,
      state: state,
      history: history,
      count: 3,
    );
    expect(history.records, isEmpty);
    expect(state.activations, 0);
    expect(plan.cursor.projectedHistory.records.length, 3);
    expect(plan.statesAfterRing[plan.entries.first.id]!.activations, 1);
    final next = engine.plan(
      alarm: alarm(),
      settings: settings(),
      sounds: sounds,
      cursor: plan.cursor,
      count: 2,
    );
    expect(next.entries.first.fireAt.isAfter(plan.entries.last.fireAt), isTrue);
    expect(next.cursor.state.activations, 5);
    expect(history.records, isEmpty);
  });

  test('weekly recurrence and strict after exclude current minute', () {
    final dates = RecurrenceCalculator().next(
      alarm(weekdays: [1, 3]).recurrence,
      after: DateTime.utc(2026, 12, 7, 8),
      count: 3,
    );
    expect(dates, [
      DateTime.utc(2026, 12, 9, 8),
      DateTime.utc(2026, 12, 14, 8),
      DateTime.utc(2026, 12, 16, 8),
    ]);
  });

  test('one shot has one future occurrence and none after firing', () {
    final recurrence = AlarmRecurrence(
      hour: 8,
      minute: 0,
      timeZone: 'UTC',
      weekdays: [],
      oneShotDate: DateTime.utc(2026, 12, 5),
    );
    expect(RecurrenceCalculator().next(recurrence, after: clock()).length, 1);
    expect(
      RecurrenceCalculator().next(
        recurrence,
        after: DateTime.utc(2026, 12, 5, 8),
      ),
      isEmpty,
    );
  });

  test('DST spring gap clamps forward to first valid minute', () {
    final dates = RecurrenceCalculator().next(
      alarm(zone: 'America/New_York', hour: 2, minute: 30).recurrence,
      after: DateTime.utc(2026, 3, 8),
      count: 2,
    );
    expect(dates, [
      DateTime.utc(2026, 3, 8, 7),
      DateTime.utc(2026, 3, 9, 6, 30),
    ]);
  });

  test('DST autumn fold selects earlier instant and never rings twice', () {
    final recurrence = alarm(
      zone: 'America/New_York',
      hour: 1,
      minute: 30,
    ).recurrence;
    expect(
      RecurrenceCalculator()
          .next(recurrence, after: DateTime.utc(2026, 11, 1), count: 1)
          .single,
      DateTime.utc(2026, 11, 1, 5, 30),
    );
    expect(
      RecurrenceCalculator()
          .next(recurrence, after: DateTime.utc(2026, 11, 1, 5, 45), count: 1)
          .single,
      DateTime.utc(2026, 11, 2, 6, 30),
    );
  });

  test(
    'timezone change recomputes local hour as a new absolute UTC instant',
    () {
      final utc = planner().plan(
        alarm: alarm(),
        settings: settings(),
        sounds: sounds,
        count: 1,
      );
      final bucharest = planner().plan(
        alarm: alarm(zone: 'Europe/Bucharest'),
        settings: settings(),
        sounds: sounds,
        count: 1,
      );
      expect(
        utc.entries.single.fireAt.difference(bucharest.entries.single.fireAt),
        const Duration(hours: 2),
      );
    },
  );

  test('snooze uses elapsed UTC arithmetic across DST and can be disabled', () {
    final entry = planner()
        .plan(alarm: alarm(), settings: settings(), sounds: sounds, count: 1)
        .entries
        .single;
    expect(
      entry.snoozeAt(DateTime.utc(2026, 3, 8, 6, 58)),
      DateTime.utc(2026, 3, 8, 7, 7),
    );
    final disabled = planner()
        .plan(
          alarm: alarm(overrides: AlarmOverrides(snoozeEnabled: false)),
          settings: settings(),
          sounds: sounds,
          count: 1,
        )
        .entries
        .single;
    expect(disabled.snoozeMinutes, isNull);
    expect(disabled.snoozeSoundUris, isEmpty);
    expect(disabled.snoozeAt(clock()), isNull);
  });

  test('snooze-only frequency supplies changing native snooze choices', () {
    final plan = planner().plan(
      alarm: alarm(),
      settings: settings(
        shuffle: ShuffleConfig(
          mode: ShuffleMode.sequential,
          frequency: ShuffleFrequency.snooze,
        ),
      ),
      sounds: sounds,
      count: 2,
      snoozeCount: 3,
    );
    expect(plan.entries.first.soundUris.first, sounds[0].uri);
    expect(plan.entries.first.snoozeSoundUris.map((uris) => uris.first), [
      sounds[1].uri,
      sounds[2].uri,
      sounds[0].uri,
    ]);
    expect(plan.entries[1].soundUris.first, sounds[0].uri);
    expect(plan.cursor.state.activations, 2);
  });

  test(
    'empty, missing collection, unavailable audio and disabled alarm are safe',
    () {
      for (final overrides in [
        AlarmOverrides(soundIds: []),
        AlarmOverrides(collectionId: 'missing'),
      ]) {
        final plan = planner().plan(
          alarm: alarm(overrides: overrides),
          settings: settings(),
          sounds: sounds,
          count: 1,
        );
        expect(plan.entries.single.soundUris, [bundledFallback.uri]);
      }
      final missing = planner().plan(
        alarm: alarm(),
        settings: settings(),
        sounds: [
          Sound(id: 'a', name: 'a', uri: 'file:///missing', available: false),
        ],
        count: 1,
      );
      expect(missing.entries.single.soundUris, [bundledFallback.uri]);
      expect(
        planner()
            .plan(
              alarm: alarm().copyWith(enabled: false),
              settings: settings(),
              sounds: sounds,
            )
            .entries,
        isEmpty,
      );
    },
  );

  test('collection assignments are resolved and copied immutably', () {
    final ids = ['b'];
    final collection = SoundCollection(
      id: 'collection',
      name: 'Favorites',
      soundIds: ids,
    );
    ids.clear();
    final plan = planner().plan(
      alarm: alarm(overrides: AlarmOverrides(collectionId: 'collection')),
      settings: settings(),
      sounds: sounds,
      collections: [collection],
      count: 1,
    );
    expect(plan.entries.single.soundUris.first, sounds[1].uri);
    expect(
      SoundCollection.fromJson(collection.toJson()).toJson(),
      collection.toJson(),
    );
  });

  test('invalid recurrence and invalid counts are rejected', () {
    expect(
      () => AlarmRecurrence(hour: 24, minute: 0, timeZone: 'UTC'),
      throwsArgumentError,
    );
    expect(
      () => AlarmRecurrence(hour: 0, minute: 0, timeZone: 'UTC', weekdays: []),
      throwsArgumentError,
    );
    expect(
      () => RecurrenceCalculator().next(
        alarm().recurrence,
        after: clock(),
        count: -1,
      ),
      throwsArgumentError,
    );
    expect(
      () => planner().plan(
        alarm: alarm(zone: 'invalid'),
        settings: settings(),
        sounds: sounds,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('explicit sounds override an inherited collection and preserve requested order', () {
    final selected = alarm(overrides: AlarmOverrides(soundIds: ['c', 'a']));
    final global = AlarmSettings(
      collectionId: 'global',
      shuffle: ShuffleConfig(mode: ShuffleMode.sequential),
    );
    final plan = planner().plan(
      alarm: selected,
      settings: global,
      sounds: sounds,
      collections: [
        SoundCollection(id: 'global', name: 'Global', soundIds: ['b']),
      ],
      count: 2,
    );
    expect(plan.entries.map((entry) => entry.soundUris.first), [
      sounds[2].uri,
      sounds[0].uri,
    ]);
  });

  test('skipped civil day advances safely and deduplicates the next day', () {
    final recurrence = AlarmRecurrence(
      hour: 0,
      minute: 0,
      timeZone: 'Pacific/Apia',
    );
    final dates = RecurrenceCalculator().next(
      recurrence,
      after: DateTime.utc(2011, 12, 30, 9),
      count: 2,
    );
    expect(dates, [
      DateTime.utc(2011, 12, 30, 10),
      DateTime.utc(2011, 12, 31, 10),
    ]);
  });

  test('snooze snapshots are isolated from the nominal next-ring cursor', () {
    final plan = planner().plan(
      alarm: alarm(),
      settings: settings(),
      sounds: sounds,
      count: 1,
      snoozeCount: 3,
    );
    final id = plan.entries.single.id;
    expect(plan.statesAfterRing[id]!.activations, 1);
    expect(plan.statesAfterSnooze[id]!.map((s) => s.activations), [2, 3, 4]);
    expect(plan.cursor.state.activations, 1);
    expect(() => plan.statesAfterSnooze[id]!.clear(), throwsUnsupportedError);
  });

  test('native program carries all frequencies and confirmed initial state', () {
    final initial = ShuffleState(currentSoundId: 'b', activations: 7);
    final history = PlaybackHistory();
    for (final frequency in ShuffleFrequency.values) {
      final plan = planner().plan(
        alarm: alarm(),
        settings: settings(
          shuffle: ShuffleConfig(
            mode: ShuffleMode.sequential,
            frequency: frequency,
            everyN: 3,
          ),
        ),
        sounds: sounds,
        state: initial,
        history: history,
        count: 2,
        programChoiceCount: 6,
      );
      final program = plan.selectionProgram!;
      expect(program['version'], 1);
      expect(program['frequency'], frequency.name);
      expect(program['everyN'], 3);
      expect(program['initialState'], initial.toJson());
      expect((program['initialSoundUris'] as List).first, sounds[1].uri);
      final choices = (program['choices'] as List).cast<Map<String, dynamic>>();
      // These are selection draws, not nominal ring/snooze branches. Native
      // decides whether the actual action consumes a draw or holds its choice.
      expect(choices.map((choice) => choice['soundId']), [
        'c',
        'a',
        'b',
        'c',
        'a',
        'b',
      ]);
      expect(choices.first['state']['activations'], 7);
      expect(choices.first['soundUris'].last, bundledFallback.uri);
      expect(choices.first['state']['currentSoundId'], 'c');
      expect(program['sounds'][sounds[2].uri], 'c');
      expect(
        () => (program['choices'] as List).clear(),
        throwsUnsupportedError,
      );
      expect(
        plan.entries.every((e) => identical(e.selectionProgram, program)),
        isTrue,
      );
    }
    expect(initial.activations, 7);
    expect(history.records, isEmpty);
  });

  test('native no-repeat tape preserves confirmed bag and complete cycles', () {
    final plan = planner().plan(
      alarm: alarm(),
      settings: settings(),
      sounds: sounds,
      state: ShuffleState(
        currentSoundId: 'a',
        bag: ['b', 'c'],
        knownPool: ['a', 'b', 'c'],
      ),
      count: 1,
      programChoiceCount: 8,
    );
    final choices = (plan.selectionProgram!['choices'] as List)
        .cast<Map<String, dynamic>>();
    final ids = choices.map((choice) => choice['soundId']).toList();
    expect(ids.take(2), ['b', 'c']);
    expect(ids.sublist(2, 5).toSet(), {'a', 'b', 'c'});
    expect(ids.sublist(5, 8).toSet(), {'a', 'b', 'c'});
    for (var i = 1; i < ids.length; i++) {
      expect(ids[i], isNot(ids[i - 1]));
    }
    expect(choices.first['state']['bag'], ['c']);
  });

  test(
    'daily program maps calendar dates in alarm zone independently of actions',
    () {
      final plan = planner().plan(
        alarm: alarm(zone: 'America/New_York'),
        settings: settings(shuffle: ShuffleConfig(mode: ShuffleMode.daily)),
        sounds: sounds,
        after: DateTime.utc(2026, 3, 8, 3),
        count: 1,
        programChoiceCount: 2,
        programDayCount: 4,
      );
      final program = plan.selectionProgram!;
      final daily = program['dailyChoices'] as Map;
      // At 03:00 UTC it is still the previous calendar day in New York.
      expect(daily.keys, ['2026-3-7', '2026-3-8', '2026-3-9', '2026-3-10']);
      expect(program['firstDayKey'], '2026-3-7');
      expect(program['lastDayKey'], '2026-3-10');
      for (final day in daily.keys.cast<String>()) {
        final expected = ShuffleEngine(random: Random(999), clock: clock)
            .select(
              config: ShuffleConfig(mode: ShuffleMode.daily),
              pool: sounds,
              state: ShuffleState(),
              history: PlaybackHistory(),
              trigger: SelectionTrigger.manual,
              dayKey: day,
              dailySeed: 'alarm',
            );
        expect(daily[day]['soundId'], expected.sound.id);
      }
      expect(daily['2026-3-9']['index'], 2);
    },
  );

  test(
    'disabled alarm retains a program for pending native one-shot snoozes',
    () {
      final plan = planner().plan(
        alarm: alarm().copyWith(enabled: false),
        settings: settings(),
        sounds: sounds,
        state: ShuffleState(currentSoundId: 'a', activations: 1),
        programChoiceCount: 2,
      );
      expect(plan.entries, isEmpty);
      expect(plan.selectionProgram!['initialState']['activations'], 1);
      expect((plan.selectionProgram!['choices'] as List).length, 2);
    },
  );

  test(
    'selection program has stable content identity and legacy JSON still loads',
    () {
      AlarmPlan build() => planner().plan(
        alarm: alarm(),
        settings: settings(),
        sounds: sounds,
        count: 1,
        programChoiceCount: 2,
      );
      final first = build();
      expect(first.selectionProgram, build().selectionProgram);
      final changed = planner().plan(
        alarm: alarm(),
        settings: settings(
          shuffle: ShuffleConfig(frequency: ShuffleFrequency.manual),
        ),
        sounds: sounds,
        count: 1,
        programChoiceCount: 2,
      );
      expect(
        first.selectionProgram!['id'],
        isNot(changed.selectionProgram!['id']),
      );
      final legacy = first.toJson()..remove('selectionProgram');
      for (final entry in legacy['entries'] as List) {
        (entry as Map).remove('selectionProgram');
      }
      expect(AlarmPlan.fromJson(legacy).selectionProgram, isNull);
      expect(
        AlarmPlan.fromJson(legacy).entries.single.selectionProgram,
        isNull,
      );
    },
  );

  test('native program rejects empty or excessive horizons', () {
    for (final choices in [0, -1, 10001]) {
      expect(
        () => planner().plan(
          alarm: alarm(),
          settings: settings(),
          sounds: sounds,
          programChoiceCount: choices,
        ),
        throwsArgumentError,
      );
    }
    for (final days in [0, -1, 3661]) {
      expect(
        () => planner().plan(
          alarm: alarm(),
          settings: settings(),
          sounds: sounds,
          programDayCount: days,
        ),
        throwsArgumentError,
      );
    }
  });
}
