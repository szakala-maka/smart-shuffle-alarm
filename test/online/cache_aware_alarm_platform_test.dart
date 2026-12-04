import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

import '../application/alarm_service_test.dart' show FakeAlarmPlatform;
import 'support.dart' show track;

void main() {
  late AlarmDatabase database;
  late FakeAlarmPlatform native;
  late CacheAwareAlarmPlatform platform;
  final first = Sound(
    id: 'cached-a',
    name: 'A',
    uri: 'file:///cache/a.wav',
    source: SoundSource.onlineCache,
  );
  final second = Sound(
    id: 'cached-b',
    name: 'B',
    uri: 'file:///cache/b.wav',
    source: SoundSource.onlineCache,
  );
  Future<Set<String>> protected() async =>
      ((await database.read('online_settings', 'protected'))!['ids'] as List)
          .cast<String>()
          .toSet();
  setUp(() async {
    database = AlarmDatabase(NativeDatabase.memory());
    native = FakeAlarmPlatform();
    platform = CacheAwareAlarmPlatform(inner: native, database: database);
    await database.put('sounds', first.id, first.toJson());
    await database.put('sounds', second.id, second.toJson());
  });
  tearDown(() => database.close());

  test('replacement protects new pool and retained native snooze', () async {
    native.snoozes = [
      {
        'id': 'snooze',
        'alarmId': 'a',
        'soundUris': [first.uri],
      },
    ];
    await platform.schedule(
      entries: [
        {
          'soundUris': [second.uri],
        },
      ],
      alarms: [
        {'id': 'a', 'enabled': false},
      ],
    );
    expect(await protected(), {first.id, second.id});
    native.snoozes.clear();
    await platform.schedule(entries: [], alarms: []);
    expect(await protected(), isEmpty);
  });

  test('failed publication retains both old and desired protection', () async {
    native.entries = [
      {
        'soundUris': [first.uri],
      },
    ];
    native.failSchedule = true;
    await expectLater(
      platform.schedule(
        entries: [
          {
            'soundUris': [second.uri],
          },
        ],
        alarms: [],
      ),
      throwsStateError,
    );
    expect(await protected(), {first.id, second.id});
  });

  test(
    'cache mutation waits while plan publication owns shared gate',
    () async {
      final gate = OnlineAudioGate.forScope(database);
      final acquired = Completer<void>();
      final release = Completer<void>();
      final holding = gate.run(() async {
        acquired.complete();
        await release.future;
      });
      await acquired.future;
      var published = false;
      final publishing = platform
          .schedule(
            entries: [
              {
                'soundUris': [second.uri],
              },
            ],
            alarms: [],
          )
          .then((_) => published = true);
      await Future<void>.delayed(Duration.zero);
      expect(published, isFalse);
      expect(native.scheduleCalls, 0);
      release.complete();
      await holding;
      await publishing;
      expect(await protected(), {second.id});
    },
  );

  test(
    'ack marks only actual cached playback after durable application commit',
    () async {
      final metadata = OnlineCacheEntry(
        id: first.id,
        track: track(),
        fileKey: 'key',
        sha256: 'digest',
        sizeBytes: 4,
        lastAccess: DateTime.utc(2026),
      );
      await database.put('online_cache', first.id, metadata.toJson());
      await database.put('events', 'ring', {
        'type': 'ring',
        'soundUri': first.uri,
      });
      await platform.acknowledge(['ring']);
      expect(await database.read('online_played', metadata.track.identity), {
        'identity': metadata.track.identity,
      });
      await database.clear('online_played');
      await database.put('events', 'fallback', {
        'type': 'ring',
        'soundUri': bundledFallback.uri,
        'selectedSoundId': first.id,
      });
      await platform.acknowledge(['fallback']);
      expect(await database.list('online_played'), isEmpty);
    },
  );
}
