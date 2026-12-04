import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/domain.dart';

void main() {
  final now = DateTime.utc(2026, 12, 4, 8);
  final pool = [
    for (final id in ['a', 'b', 'c'])
      Sound(id: id, name: id, uri: 'file:///$id.wav'),
  ];
  ShuffleEngine engine([int seed = 42]) =>
      ShuffleEngine(random: Random(seed), clock: () => now);

  test(
    'seeded random has reproducible choices and leaves history untouched',
    () {
      List<String> run() {
        final shuffle = engine();
        var state = ShuffleState();
        final history = PlaybackHistory();
        return [
          for (var i = 0; i < 20; i++)
            (() {
              final selection = shuffle.select(
                config: ShuffleConfig(mode: ShuffleMode.random),
                pool: pool,
                state: state,
                history: history,
              );
              state = selection.state;
              expect(identical(selection.history, history), isTrue);
              return selection.sound.id;
            })(),
        ];
      }

      expect(run(), run());
      expect(run().toSet().length, greaterThan(1));
    },
  );

  test(
    'no-repeat completes cycles and avoids repeating the cycle boundary',
    () {
      final shuffle = engine();
      var state = ShuffleState();
      final chosen = <String>[];
      for (var i = 0; i < 30; i++) {
        final result = shuffle.select(
          config: ShuffleConfig(),
          pool: pool,
          state: state,
          history: PlaybackHistory(),
        );
        state = result.state;
        chosen.add(result.sound.id);
      }
      for (var i = 0; i < chosen.length; i += 3) {
        expect(chosen.sublist(i, i + 3).toSet(), {'a', 'b', 'c'});
        if (i > 0) expect(chosen[i], isNot(chosen[i - 1]));
      }
    },
  );

  test('changed pool filters deleted ids and includes new members', () {
    final result = engine().select(
      config: ShuffleConfig(),
      pool: [pool[1], pool[2]],
      state: ShuffleState(
        currentSoundId: 'a',
        bag: ['a', 'b'],
        knownPool: ['a', 'b'],
      ),
      history: PlaybackHistory(),
    );
    expect(result.sound.id, isIn(['b', 'c']));
    expect(result.state.bag, isNot(contains('a')));
    expect({result.sound.id, ...result.state.bag}, {'b', 'c'});
  });

  test('sequential preserves caller collection order and wraps', () {
    final shuffle = engine();
    var state = ShuffleState();
    final ids = <String>[];
    for (var i = 0; i < 5; i++) {
      final selected = shuffle.select(
        config: ShuffleConfig(mode: ShuffleMode.sequential),
        pool: pool,
        state: state,
        history: PlaybackHistory(),
      );
      state = selected.state;
      ids.add(selected.sound.id);
    }
    expect(ids, ['a', 'b', 'c', 'a', 'b']);
  });

  test(
    'weighted seeded distribution respects 1:3 weights and zero exclusion',
    () {
      final shuffle = engine();
      var b = 0;
      final weighted = [
        Sound(id: 'a', name: 'a', uri: 'a', weight: 1),
        Sound(id: 'b', name: 'b', uri: 'b', weight: 3),
        Sound(id: 'zero', name: 'zero', uri: 'z', weight: 0),
      ];
      for (var i = 0; i < 10000; i++) {
        final choice = shuffle
            .select(
              config: ShuffleConfig(mode: ShuffleMode.weighted),
              pool: weighted,
              state: ShuffleState(),
              history: PlaybackHistory(),
            )
            .sound
            .id;
        expect(choice, isNot('zero'));
        if (choice == 'b') b++;
      }
      expect(b / 10000, closeTo(0.75, 0.02));
    },
  );

  test('zero and extremely large weights always produce a valid member', () {
    for (final weight in [0.0, 1.7e308]) {
      final result = engine().select(
        config: ShuffleConfig(mode: ShuffleMode.weighted),
        pool: [
          for (final id in ['a', 'b'])
            Sound(id: id, name: id, uri: id, weight: weight),
        ],
        state: ShuffleState(),
        history: PlaybackHistory(),
      );
      expect(result.sound.id, isIn(['a', 'b']));
    }
  });

  test('daily is stable across RNG, process state and pool ordering', () {
    Sound choose(int seed, Iterable<Sound> sounds) => engine(seed)
        .select(
          config: ShuffleConfig(mode: ShuffleMode.daily),
          pool: sounds,
          state: ShuffleState(),
          history: PlaybackHistory(),
          dayKey: '2026-12-4',
          dailySeed: 'alarm',
        )
        .sound;
    expect(choose(1, pool).id, choose(999, pool.reversed).id);
  });

  test('smart avoids immediate repeats and penalizes recent playback', () {
    final shuffle = engine();
    var recentCount = 0;
    final history = PlaybackHistory([
      PlaybackRecord(
        eventId: 'recent',
        soundId: 'a',
        at: now.subtract(const Duration(minutes: 1)),
      ),
      PlaybackRecord(eventId: 'last', soundId: 'c', at: now),
    ]);
    for (var i = 0; i < 1000; i++) {
      final choice = shuffle
          .select(
            config: ShuffleConfig(mode: ShuffleMode.smart),
            pool: pool,
            state: ShuffleState(currentSoundId: 'c'),
            history: history,
          )
          .sound
          .id;
      expect(choice, isNot('c'));
      if (choice == 'a') recentCount++;
    }
    expect(recentCount, lessThan(10));
  });

  test('smart all-zero recovery still obeys immediate-repeat rule', () {
    final result = engine().select(
      config: ShuffleConfig(mode: ShuffleMode.smart),
      pool: [
        for (final s in pool)
          Sound(id: s.id, name: s.name, uri: s.uri, weight: 0),
      ],
      state: ShuffleState(currentSoundId: 'a'),
      history: PlaybackHistory(),
    );
    expect(result.sound.id, isNot('a'));
  });

  for (final mode in ShuffleMode.values) {
    test(
      '$mode empty and unavailable pools reach fallback; duplicates are safe',
      () {
        final shuffle = engine();
        for (final sounds in [
          <Sound>[],
          [Sound(id: 'missing', name: 'missing', uri: 'x', available: false)],
        ]) {
          expect(
            shuffle
                .select(
                  config: ShuffleConfig(mode: mode),
                  pool: sounds,
                  state: ShuffleState(),
                  history: PlaybackHistory(),
                )
                .sound
                .id,
            bundledFallback.id,
          );
        }
        final result = shuffle.select(
          config: ShuffleConfig(mode: mode),
          pool: [pool.first, pool.first],
          state: ShuffleState(),
          history: PlaybackHistory(),
        );
        expect(result.sound.id, 'a');
      },
    );
  }

  for (final frequency in ShuffleFrequency.values) {
    test('$frequency has explicit activation semantics', () {
      final shuffle = engine();
      final config = ShuffleConfig(
        mode: ShuffleMode.sequential,
        frequency: frequency,
        everyN: 2,
      );
      var state = ShuffleState();
      String select(SelectionTrigger trigger, {String day = 'day1'}) {
        final result = shuffle.select(
          config: config,
          pool: pool,
          state: state,
          history: PlaybackHistory(),
          trigger: trigger,
          dayKey: day,
        );
        state = result.state;
        return result.sound.id;
      }

      expect(select(SelectionTrigger.ring), 'a');
      final second = select(SelectionTrigger.ring);
      expect(second, frequency == ShuffleFrequency.ring ? 'b' : 'a');
      if (frequency == ShuffleFrequency.day) {
        expect(select(SelectionTrigger.ring, day: 'day2'), 'b');
      }
      if (frequency == ShuffleFrequency.snooze) {
        expect(select(SelectionTrigger.snooze), 'b');
      }
      if (frequency == ShuffleFrequency.dismiss) {
        expect(select(SelectionTrigger.dismiss), 'b');
      }
      if (frequency == ShuffleFrequency.activations) {
        expect(select(SelectionTrigger.ring), 'b');
      }
      if (frequency == ShuffleFrequency.manual) {
        expect(select(SelectionTrigger.dismiss), 'a');
        expect(select(SelectionTrigger.manual), 'b');
      }
    });
  }

  test('removed current selection refreshes even in manual frequency', () {
    final result = engine().select(
      config: ShuffleConfig(frequency: ShuffleFrequency.manual),
      pool: [pool[1]],
      state: ShuffleState(currentSoundId: 'a'),
      history: PlaybackHistory(),
    );
    expect(result.sound.id, 'b');
  });

  test(
    'held frequency does not lose a member added before the next selection',
    () {
      final shuffle = engine();
      final config = ShuffleConfig(frequency: ShuffleFrequency.manual);
      final original = ShuffleState(
        currentSoundId: 'a',
        bag: ['b'],
        knownPool: ['a', 'b'],
      );
      final held = shuffle.select(
        config: config,
        pool: pool,
        state: original,
        history: PlaybackHistory(),
      );
      expect(held.sound.id, 'a');
      final selected = shuffle.select(
        config: config,
        pool: pool,
        state: held.state,
        history: PlaybackHistory(),
        trigger: SelectionTrigger.manual,
      );
      expect({selected.sound.id, ...selected.state.bag}, {'b', 'c'});
    },
  );

  test('out-of-order confirmed history finds the actual latest playback', () {
    final history = PlaybackHistory([
      PlaybackRecord(eventId: 'newer', soundId: 'a', at: now),
      PlaybackRecord(
        eventId: 'older',
        soundId: 'b',
        at: now.subtract(const Duration(days: 1)),
      ),
    ]);
    expect(history.lastSoundId, 'a');
    expect(history.lastPlayed('a'), now);
    expect(history.lastPlayed('missing'), isNull);
  });

  test('JSON round trips and immutable history replay deduplicates events', () {
    final record = PlaybackRecord(eventId: 'event', soundId: 'a', at: now);
    final history = PlaybackHistory().record(record).record(record);
    expect(history.records.length, 1);
    final restored = PlaybackHistory.fromJson(
      jsonDecode(jsonEncode(history.toJson())) as Map<String, dynamic>,
    );
    expect(restored.records.single.at, now);
    final state = ShuffleState(
      currentSoundId: 'a',
      bag: ['b'],
      knownPool: ['a', 'b'],
      activations: 2,
    );
    expect(ShuffleState.fromJson(state.toJson()).toJson(), state.toJson());
    expect(
      ShuffleConfig.fromJson(ShuffleConfig().toJson()).toJson(),
      ShuffleConfig().toJson(),
    );
    expect(Sound.fromJson(pool.first.toJson()).toJson(), pool.first.toJson());
    expect(() => state.bag.add('x'), throwsUnsupportedError);
    expect(() => history.records.clear(), throwsUnsupportedError);
  });
}
