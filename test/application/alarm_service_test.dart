import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/core/platform/alarm_platform.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/alarm.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/shuffle_engine.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';

class FakeAlarmPlatform implements AlarmPlatform {
  List<Json> queuedEvents = [];
  List<Json> entries = [];
  List<Json> definitions = [];
  List<Json> snoozes = [];
  Json? active;
  bool failSchedule = false;
  bool failAcknowledge = false;
  bool failEvents = false;
  bool exactPermission = true;
  int scheduleCalls = 0;
  int? nativeRevision;
  Future<void> Function()? beforeSchedule;
  Future<void> Function(List<String>)? beforeAcknowledge;

  @override
  Future<Json> status() async => {
    if (nativeRevision != null) 'nativeRevision': nativeRevision,
    'exactAlarms': exactPermission,
    'activeEntry': active,
    'pendingEntries': [...entries, ...snoozes],
    'pendingCount': entries.length + snoozes.length,
  };

  @override
  Future<Json> schedule({
    required List<Json> entries,
    required List<Json> alarms,
    int? expectedRevision,
  }) async {
    scheduleCalls++;
    await beforeSchedule?.call();
    if (expectedRevision != null && expectedRevision != nativeRevision) {
      return {...await status(), 'scheduleConflict': true};
    }
    if (failSchedule) throw StateError('OS scheduling interrupted');
    this.entries = entries;
    definitions = alarms;
    // Contract: replacing regular plans preserves active rings and snoozes.
    final existing = alarms.map((a) => a['id']).toSet();
    snoozes = snoozes.where((e) => existing.contains(e['alarmId'])).toList();
    if (nativeRevision != null) nativeRevision = nativeRevision! + 1;
    return status();
  }

  @override
  Future<List<Json>> events() async {
    if (failEvents) throw StateError('Native event store unavailable');
    return List.of(queuedEvents);
  }

  @override
  Future<void> acknowledge(List<String> ids) async {
    await beforeAcknowledge?.call(ids);
    if (failAcknowledge) {
      throw StateError('Crash before native acknowledgement');
    }
    queuedEvents.removeWhere((e) => ids.contains(e['id']));
  }

  @override
  Future<void> dismiss(String alarmId) async {}
  @override
  Future<void> snooze(String alarmId) async {}
  @override
  Future<Json> requestPermissions() => status();
  @override
  Future<void> openSettings(String method) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 12, 4, 6);
  late AlarmDatabase database;
  late AlarmRepository repository;
  late FakeAlarmPlatform platform;
  late AlarmService service;
  Directory? persistedDirectory;

  AlarmService makeService() => AlarmService(
    repository: repository,
    platform: platform,
    clock: () => now,
    random: Random(17),
    detectTimeZone: () async => 'Europe/Bucharest',
  );

  Alarm alarm(String id, {bool oneShot = false, AlarmOverrides? overrides}) =>
      Alarm(
        id: id,
        label: 'Wake up',
        recurrence: AlarmRecurrence(
          hour: 9,
          minute: 30,
          timeZone: 'local',
          oneShotDate: oneShot ? DateTime(2026, 12, 4) : null,
        ),
        overrides: overrides,
      );

  setUp(() async {
    database = AlarmDatabase(NativeDatabase.memory());
    repository = AlarmRepository(database);
    platform = FakeAlarmPlatform();
    service = makeService();
    await service.initialize();
  });
  tearDown(() async {
    await service.dispose();
    await database.close();
    await persistedDirectory?.delete(recursive: true);
    persistedDirectory = null;
  });

  test('device Etc zones preserve UTC and fixed-offset wall times', () async {
    final cases = {
      'Etc/UTC': DateTime.utc(2026, 12, 4, 9, 30),
      // IANA Etc/GMT signs are reversed: +2 means two hours west of UTC.
      'Etc/GMT+2': DateTime.utc(2026, 12, 4, 11, 30),
      'Etc/GMT-3': DateTime.utc(2026, 12, 4, 6, 30),
    };
    for (final entry in cases.entries) {
      await service.dispose();
      service = AlarmService(
        repository: repository,
        platform: platform,
        clock: () => now,
        random: Random(17),
        detectTimeZone: () async => entry.key,
      );
      final initialized = await service.initialize();
      expect(initialized.timeZone, entry.key);
      expect(initialized.lastError, isNull);
      final saved = await service.saveAlarm(alarm('device-zone'));
      expect(saved.lastError, isNull);
      expect(saved.planned.first.fireAt, entry.value, reason: entry.key);
      expect(saved.planned.first.recurrence.timeZone, entry.key);
    }
  });

  test(
    'seeds three bundled sounds and global assignment exactly once',
    () async {
      expect(service.snapshot!.sounds.map((s) => s.id), [
        'bundled-bright',
        'bundled-gentle',
        'bundled-pulse',
      ]);
      expect(service.snapshot!.settings.soundIds, hasLength(3));
      await service.initialize();
      expect(service.snapshot!.sounds, hasLength(3));
      expect(service.snapshot!.history, isEmpty);
    },
  );

  test('CRUD, inherited settings and theme survive service reopen', () async {
    await service.updateGlobalSettings(
      AlarmSettings(
        snoozeMinutes: 5,
        vibration: false,
        soundIds: ['bundled-pulse'],
      ),
    );
    await service.saveAlarm(
      alarm('a', overrides: AlarmOverrides(snoozeMinutes: 3)),
    );
    await service.setTheme('dark');
    expect(platform.entries.first['snoozeMinutes'], 3);
    expect(platform.entries.first['vibration'], false);
    expect(
      (platform.entries.first['soundUris'] as List).first,
      'asset:///sounds/pulse.wav',
    );
    expect(service.snapshot!.history['a']!.records, isEmpty);
    await service.dispose();
    service = makeService();
    await service.initialize();
    expect(service.snapshot!.theme, 'dark');
    expect(service.snapshot!.alarms.single.id, 'a');
    await service.saveAlarm(
      service.snapshot!.alarms.single.copyWith(label: 'Edited'),
    );
    expect(service.snapshot!.alarms.single.label, 'Edited');
    await service.setAlarmEnabled('a', false);
    expect(platform.entries, isEmpty);
    expect(platform.definitions.single['enabled'], false);
    await service.deleteAlarm('a');
    expect(service.snapshot!.alarms, isEmpty);
    expect(platform.definitions, isEmpty);
  });

  test('collection rename, membership, deletion and weights persist', () async {
    await service.saveCollection(
      SoundCollection(id: 'c', name: 'Morning', soundIds: ['bundled-bright']),
    );
    await service.saveAlarm(
      alarm('a', overrides: AlarmOverrides(collectionId: 'c')),
    );
    expect(
      platform.entries.first['soundUris'],
      contains('asset:///sounds/bright.wav'),
    );
    await service.saveCollection(
      SoundCollection(id: 'c', name: 'Renamed', soundIds: ['bundled-pulse']),
    );
    await service.updateSoundWeight('bundled-pulse', 4);
    expect(service.snapshot!.collections.single.name, 'Renamed');
    expect(
      service.snapshot!.sounds
          .where((s) => s.id == 'bundled-pulse')
          .single
          .weight,
      4,
    );
    await service.deleteCollection('c');
    expect(platform.entries.first['soundUris'], [bundledFallback.uri]);
    expect(service.snapshot!.alarms.single.overrides.collectionId, 'c');
  });

  test('missing imported sound is unavailable and falls back', () async {
    final directory = await Directory.systemTemp.createTemp(
      'alarm-sound-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/test.wav');
    await file.writeAsBytes([1, 2, 3]);
    await service.saveSound(
      Sound(id: 'local', name: 'Imported', uri: file.uri.toString()),
    );
    await service.saveAlarm(
      alarm('a', overrides: AlarmOverrides(soundIds: ['local'])),
    );
    expect(
      (platform.entries.first['soundUris'] as List).first,
      file.uri.toString(),
    );
    await file.delete();
    await service.refresh();
    expect(
      service.snapshot!.sounds.where((s) => s.id == 'local').single.available,
      false,
    );
    expect(platform.entries.first['soundUris'], [bundledFallback.uri]);
    await service.deleteSound('local');
    expect(service.snapshot!.sounds.any((s) => s.id == 'local'), false);
  });

  test(
    'event ID/history commit precedes ack; crash replay is idempotent',
    () async {
      await service.saveAlarm(alarm('a'));
      final entry = platform.entries.first;
      platform.queuedEvents = [
        {
          'id': 'native-1',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': (entry['soundUris'] as List).first,
        },
      ];
      platform.beforeAcknowledge = (ids) async {
        expect(await database.read('events', 'native-1'), isNotNull);
        expect((await repository.history('a')).records, hasLength(1));
      };
      platform.failAcknowledge = true;
      await service.refresh();
      expect(service.snapshot!.history['a']!.records, hasLength(1));
      expect(service.snapshot!.shuffleStates['a']!.activations, 1);
      await service.dispose();
      service = makeService();
      platform.failAcknowledge = false;
      await service.initialize();
      expect(service.snapshot!.history['a']!.records, hasLength(1));
      expect(service.snapshot!.shuffleStates['a']!.activations, 1);
      expect(platform.queuedEvents, isEmpty);
    },
  );

  test(
    'snooze action has no playback; snooze ring commits matching snapshot',
    () async {
      await service.saveAlarm(
        alarm(
          'a',
          overrides: AlarmOverrides(
            shuffle: ShuffleConfig(
              mode: ShuffleMode.sequential,
              frequency: ShuffleFrequency.snooze,
            ),
          ),
        ),
      );
      final entry = platform.entries.first;
      final chains = entry['snoozeSoundUris'] as List;
      platform.queuedEvents = [
        {
          'id': 'r1',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': (entry['soundUris'] as List).first,
        },
        {
          'id': 's1',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'snooze',
          'atMs': (entry['fireAtMs'] as int) + 1,
        },
        {
          'id': 'r2',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': (entry['fireAtMs'] as int) + 540000,
          'soundUri': (chains.first as List).first,
          'snoozeCursor': 1,
        },
      ];
      await service.refresh();
      expect(service.snapshot!.history['a']!.records, hasLength(2));
      expect(service.snapshot!.history['a']!.records.map((r) => r.eventId), [
        'r1',
        'r2',
      ]);
      expect(service.snapshot!.shuffleStates['a']!.activations, 2);
      expect(
        service.snapshot!.shuffleStates['a']!.currentSoundId,
        service.snapshot!.history['a']!.records.last.soundId,
      );
    },
  );

  test('consumed one-shot disables future rings and preserves native active/snooze', () async {
    await service.saveAlarm(alarm('once', oneShot: true));
    final entry = platform.entries.single;
    platform.active = entry;
    platform.snoozes = [
      {
        ...entry,
        'id': 'native-snooze',
        'isSnooze': true,
        'fireAtMs': (entry['fireAtMs'] as int) + 540000,
      },
    ];
    platform.queuedEvents = [
      {
        'id': 'once-ring',
        'alarmId': 'once',
        'occurrenceId': entry['id'],
        'type': 'ring',
        'atMs': entry['fireAtMs'],
        'soundUri': (entry['soundUris'] as List).first,
      },
    ];
    final snapshot = await service.refresh();
    expect(snapshot.alarms.single.enabled, false);
    expect(platform.entries, isEmpty);
    expect(platform.definitions.single['enabled'], false);
    expect(snapshot.activeEntry!['id'], entry['id']);
    expect(snapshot.pendingEntries.single['id'], 'native-snooze');
    expect(
      snapshot.nextAlarmAt!.millisecondsSinceEpoch,
      platform.snoozes.single['fireAtMs'],
    );
    expect(
      () => snapshot.activeEntry!['label'] = 'mutate',
      throwsUnsupportedError,
    );
  });

  test('outbox remains durable on failure and retries after restart', () async {
    platform.failSchedule = true;
    await service.saveAlarm(alarm('a'));
    expect(service.snapshot!.schedulingPending, true);
    final pending = await database.read('outbox', 'schedule');
    expect(pending!['entries'], isNotEmpty);
    final calls = platform.scheduleCalls;
    await service.dispose();
    service = makeService();
    platform.failSchedule = false;
    await service.initialize();
    expect(platform.scheduleCalls, greaterThan(calls));
    expect(service.snapshot!.schedulingPending, false);
    expect(await database.read('outbox', 'schedule'), isNull);
    expect(platform.entries, hasLength(14));
  });

  test('permission denial retains outbox despite channel success', () async {
    platform.exactPermission = false;
    await service.saveAlarm(alarm('a'));
    expect(service.snapshot!.schedulingPending, true);
    platform.exactPermission = true;
    await service.refresh();
    expect(service.snapshot!.schedulingPending, false);
  });

  test(
    'concurrent changes serialize; rejected mutation does not poison queue',
    () async {
      await expectLater(
        service.updateSoundWeight('bundled-gentle', -1),
        throwsArgumentError,
      );
      await Future.wait([
        service.saveAlarm(alarm('a')),
        service.saveAlarm(alarm('b')),
        service.setTheme('light'),
      ]);
      expect(service.snapshot!.alarms, hasLength(2));
      expect(service.snapshot!.theme, 'light');
      expect(platform.entries, hasLength(28));
      expect(
        () => service.snapshot!.settings.soundIds.add('bad'),
        throwsUnsupportedError,
      );
    },
  );

  test(
    'fallback records actual identity once and updates retained choice',
    () async {
      await service.saveAlarm(alarm('a'));
      final entry = platform.entries.first;
      platform.queuedEvents = [
        {
          'id': 'fallback-ring',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': bundledFallback.uri,
        },
        {
          'id': 'fallback-note',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'fallback',
          'atMs': entry['fireAtMs'],
          'soundUri': bundledFallback.uri,
        },
      ];
      await service.refresh();
      expect(
        service.snapshot!.history['a']!.records.single.soundId,
        bundledFallback.id,
      );
      expect(
        service.snapshot!.shuffleStates['a']!.currentSoundId,
        bundledFallback.id,
      );
    },
  );

  test(
    'cycling native snooze candidates never decreases activation count',
    () async {
      await service.saveAlarm(alarm('a'));
      final entry = platform.entries.first;
      final chains = entry['snoozeSoundUris'] as List;
      platform.queuedEvents = List.generate(
        11,
        (index) => <String, dynamic>{
          'id': 'cycle-$index',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': (entry['fireAtMs'] as int) + index * 540000,
          'snoozeCursor': index,
          'soundUri': index == 0
              ? (entry['soundUris'] as List).first
              : (chains[(index - 1) % chains.length] as List).first,
        },
      );
      await service.refresh();
      expect(service.snapshot!.history['a']!.records, hasLength(11));
      expect(service.snapshot!.shuffleStates['a']!.activations, 11);
    },
  );

  test(
    'unreadable event store defers replacement while preserving edits',
    () async {
      final calls = platform.scheduleCalls;
      platform.failEvents = true;
      await service.saveAlarm(alarm('a'));
      expect(platform.scheduleCalls, calls);
      expect(service.snapshot!.alarms.single.id, 'a');
      expect(service.snapshot!.schedulingPending, true);
      platform.failEvents = false;
      await service.refresh();
      expect(service.snapshot!.schedulingPending, false);
      expect(platform.entries, hasLength(14));
    },
  );

  test(
    'local sentinel follows detected zone while explicit zone stays fixed',
    () async {
      await service.saveAlarm(alarm('local'));
      await service.saveAlarm(
        alarm('fixed').copyWith(
          recurrence: AlarmRecurrence(
            hour: 9,
            minute: 30,
            timeZone: 'Europe/Bucharest',
          ),
        ),
      );
      await service.dispose();
      service = AlarmService(
        repository: repository,
        platform: platform,
        clock: () => now,
        random: Random(17),
        detectTimeZone: () async => 'America/New_York',
      );
      await service.initialize();
      final local = service.snapshot!.planned
          .where((e) => e.alarmId == 'local')
          .first;
      final fixed = service.snapshot!.planned
          .where((e) => e.alarmId == 'fixed')
          .first;
      expect(local.fireAt.hour, 14);
      expect(fixed.fireAt.hour, 7);
      expect(
        service.snapshot!.alarms
            .where((a) => a.id == 'local')
            .single
            .recurrence
            .timeZone,
        'local',
      );
      expect(
        platform.definitions
            .where((a) => a['id'] == 'local')
            .single['recurrence'],
        containsPair('timeZone', 'local'),
      );
    },
  );

  test(
    'malformed native event blocks later replay and stays unacknowledged',
    () async {
      await service.saveAlarm(alarm('a'));
      final entry = platform.entries.first;
      platform.queuedEvents = [
        {
          'id': 'unknown',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'future-unknown-type',
          'atMs': entry['fireAtMs'],
        },
        {
          'id': 'after-unknown',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': (entry['soundUris'] as List).first,
        },
      ];
      final calls = platform.scheduleCalls;
      await service.refresh();
      expect(platform.scheduleCalls, calls);
      expect(platform.queuedEvents, hasLength(2));
      expect(await database.read('events', 'unknown'), isNull);
      expect(service.snapshot!.history['a']!.records, isEmpty);
      expect(service.snapshot!.lastError, contains('retained for retry'));
      platform.queuedEvents.removeAt(0);
      await service.refresh();
      expect(
        service.snapshot!.history['a']!.records.single.eventId,
        'after-unknown',
      );
    },
  );

  test(
    'native ring/dismiss state wins and actual playback URI wins identity',
    () async {
      await service.saveAlarm(alarm('a'));
      final entry = platform.entries.first;
      final nativeRing = ShuffleState(
        currentSoundId: 'bundled-bright',
        activations: 37,
        bag: ['bundled-gentle'],
        knownPool: ['bundled-gentle', 'bundled-bright', 'bundled-pulse'],
      );
      final nativeDismiss = ShuffleState(
        currentSoundId: 'bundled-gentle',
        activations: 37,
        bag: ['bundled-pulse'],
        knownPool: nativeRing.knownPool,
      );
      platform.queuedEvents = [
        {
          'id': 'native-program-ring',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': 'asset:///sounds/pulse.wav',
          'selectedSoundId': 'bundled-bright',
          'shuffleState': nativeRing.toJson(),
          'programId': 'program-1',
          'programIndex': 8,
          'activation': 37,
        },
      ];
      await service.refresh();
      expect(
        service.snapshot!.history['a']!.records.single.soundId,
        'bundled-pulse',
      );
      expect(
        service.snapshot!.shuffleStates['a']!.currentSoundId,
        'bundled-pulse',
      );
      expect(service.snapshot!.shuffleStates['a']!.activations, 37);
      platform.queuedEvents = [
        {
          'id': 'native-program-dismiss',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'dismiss',
          'atMs': entry['fireAtMs'],
          'soundUri': 'asset:///sounds/pulse.wav',
          'shuffleState': nativeDismiss.toJson(),
        },
      ];
      await service.refresh();
      expect(service.snapshot!.history['a']!.records, hasLength(1));
      expect(
        service.snapshot!.shuffleStates['a']!.currentSoundId,
        'bundled-gentle',
      );
      expect(service.snapshot!.shuffleStates['a']!.bag, ['bundled-pulse']);
      expect(service.snapshot!.shuffleStates['a']!.activations, 37);
    },
  );

  test('manual reselect advances future choice and programs include disabled definitions', () async {
    await service.saveAlarm(
      alarm(
        'a',
        overrides: AlarmOverrides(
          shuffle: ShuffleConfig(
            mode: ShuffleMode.sequential,
            frequency: ShuffleFrequency.manual,
          ),
        ),
      ),
    );
    final entry = platform.entries.first;
    platform.queuedEvents = [
      {
        'id': 'manual-ring',
        'alarmId': 'a',
        'occurrenceId': entry['id'],
        'type': 'ring',
        'atMs': entry['fireAtMs'],
        'soundUri': (entry['soundUris'] as List).first,
      },
    ];
    await service.refresh();
    final before = service.snapshot!.shuffleStates['a']!.currentSoundId;
    await service.reselectSound('a');
    expect(service.snapshot!.shuffleStates['a']!.currentSoundId, isNot(before));
    expect(service.snapshot!.history['a']!.records, hasLength(1));
    expect(
      platform.definitions.single['selectionProgram'],
      isA<Map<String, dynamic>>(),
    );
    final program = service.snapshot!.planned.first.selectionProgram!;
    expect(() => program['frequency'] = 'ring', throwsUnsupportedError);
    expect(
      () => (program['initialState'] as Map)['activations'] = -1,
      throwsUnsupportedError,
    );
    await service.setAlarmEnabled('a', false);
    expect(platform.entries, isEmpty);
    expect(
      (platform.definitions.single['selectionProgram'] as Map)['frequency'],
      'manual',
    );
  });

  test('native action between replay and publication rejects stale plan and retries', () async {
    platform.nativeRevision = 0;
    await service.saveAlarm(alarm('a'));
    final entry = platform.entries.first;
    final native = ShuffleState(
      currentSoundId: 'bundled-bright',
      activations: 7,
    );
    platform.beforeSchedule = () async {
      platform.beforeSchedule = null;
      platform.nativeRevision = platform.nativeRevision! + 1;
      platform.queuedEvents.add({
        'id': 'racing-ring',
        'alarmId': 'a',
        'occurrenceId': entry['id'],
        'type': 'ring',
        'atMs': entry['fireAtMs'],
        'soundUri': 'asset:///sounds/bright.wav',
        'shuffleState': native.toJson(),
      });
    };
    final calls = platform.scheduleCalls;
    final snapshot = await service.setTheme('dark');
    expect(platform.scheduleCalls - calls, 2);
    expect(snapshot.theme, 'dark');
    expect(snapshot.schedulingPending, isFalse);
    expect(snapshot.shuffleStates['a']!.activations, 7);
    expect(snapshot.history['a']!.records.single.eventId, 'racing-ring');
    final program = platform.definitions.single['selectionProgram'] as Map;
    expect((program['initialState'] as Map)['activations'], 7);
    expect(platform.queuedEvents, isEmpty);
  });

  test(
    'continuous native conflicts stay bounded and retain saved edit',
    () async {
      platform.nativeRevision = 0;
      await service.saveAlarm(alarm('a'));
      platform.beforeSchedule = () async {
        platform.nativeRevision = platform.nativeRevision! + 1;
      };
      final calls = platform.scheduleCalls;
      final pending = await service.setTheme('dark');
      expect(platform.scheduleCalls - calls, 3);
      expect(pending.theme, 'dark');
      expect(pending.schedulingPending, isTrue);
      expect(pending.lastError, contains('changed during scheduling'));
      platform.beforeSchedule = null;
      expect((await service.refresh()).schedulingPending, isFalse);
    },
  );

  test('decoder fallback after a ring records changed audio without another activation', () async {
    await service.saveAlarm(alarm('a'));
    final entry = platform.entries.first;
    final native = ShuffleState(
      currentSoundId: 'bundled-gentle',
      activations: 1,
    );
    final retained = ShuffleState(
      currentSoundId: 'bundled-pulse',
      activations: 1,
    );
    Map<String, dynamic> event(
      String id,
      String type,
      String uri,
      int offset,
    ) => {
      'id': id,
      'alarmId': 'a',
      'occurrenceId': entry['id'],
      'type': type,
      'atMs': (entry['fireAtMs'] as int) + offset,
      'soundUri': uri,
      'snoozeCursor': 0,
      'shuffleState': native.toJson(),
      if (type == 'fallback') 'retainedShuffleState': retained.toJson(),
    };
    platform.queuedEvents = [
      event('initial', 'ring', 'asset:///sounds/gentle.wav', 0),
      event('changed', 'fallback', 'asset:///sounds/bright.wav', 1),
      event('duplicate', 'fallback', 'asset:///sounds/bright.wav', 2),
    ];
    final snapshot = await service.refresh();
    expect(snapshot.history['a']!.records.map((r) => r.soundId), [
      'bundled-gentle',
      'bundled-bright',
    ]);
    expect(snapshot.shuffleStates['a']!.activations, 1);
    expect(
      snapshot.shuffleStates['a']!.currentSoundId,
      'bundled-pulse',
      reason: 'Late audio must retain newer native choice',
    );
  });

  test(
    'retained native next choice is separate from actual ring identity',
    () async {
      await service.saveAlarm(alarm('a'));
      final entry = platform.entries.first;
      platform.queuedEvents = [
        {
          'id': 'late-ring',
          'alarmId': 'a',
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': 'asset:///sounds/gentle.wav',
          'shuffleState': ShuffleState(
            currentSoundId: 'bundled-gentle',
            activations: 1,
          ).toJson(),
          'retainedShuffleState': ShuffleState(
            currentSoundId: 'bundled-bright',
            activations: 1,
          ).toJson(),
        },
      ];
      final snapshot = await service.refresh();
      expect(snapshot.history['a']!.records.single.soundId, 'bundled-gentle');
      expect(snapshot.shuffleStates['a']!.currentSoundId, 'bundled-bright');
      expect(snapshot.shuffleStates['a']!.activations, 1);
    },
  );

  test('SQLite close/reopen retains alarm and settings', () async {
    await service.dispose();
    await database.close();
    final directory = await Directory.systemTemp.createTemp('alarm-db-test-');
    persistedDirectory = directory;
    final file = File('${directory.path}/alarms.sqlite');
    database = AlarmDatabase(NativeDatabase(file));
    repository = AlarmRepository(database);
    service = makeService();
    await service.initialize();
    await service.saveAlarm(alarm('durable'));
    await service.setTheme('dark');
    await service.dispose();
    await database.close();
    database = AlarmDatabase(NativeDatabase(file));
    repository = AlarmRepository(database);
    service = makeService();
    await service.initialize();
    expect(service.snapshot!.alarms.single.id, 'durable');
    expect(service.snapshot!.theme, 'dark');
  });
}
