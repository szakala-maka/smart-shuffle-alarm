import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/alarm.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/shuffle_engine.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

import '../online/support.dart' show TestProvider, TestValidator, track;
import 'alarm_service_test.dart' show FakeAlarmPlatform;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 12, 4, 6);
  late Directory directory;
  late AlarmDatabase database;
  late DriftOnlineAudioStore store;
  late LocalOnlineAudioFiles files;
  late FakeAlarmPlatform native;
  late AlarmService service;
  late OnlineAudioService online;
  late MockClient client;

  Future<OnlineCacheEntry> cache(String id) async {
    final bytes = _pcmWave(1000);
    expect(_decodePcmSamples(bytes), everyElement(1000));
    final source = OnlineTrack.fromJson({
      ...track(id: id, size: bytes.length).toJson(),
      'mimeType': 'audio/wav',
    });
    final entry = OnlineCacheEntry(
      id: OnlineAudioService.cacheId(source),
      track: source,
      fileKey:
          '${OnlineAudioService.cacheId(source)}-'
          '${crypto.sha256.convert(bytes)}.wav',
      sha256: crypto.sha256.convert(bytes).toString(),
      sizeBytes: bytes.length,
      lastAccess: now,
    );
    final staged = await files.stage(bytes, 'wav');
    await files.commit(staged, entry.fileKey);
    await files.discard(staged);
    await store.put(entry);
    await service.saveSound(entry.sound(files.uri(entry.fileKey)));
    return entry;
  }

  Alarm alarm(List<String> soundIds) => Alarm(
    id: 'a',
    label: 'Online alarm',
    recurrence: AlarmRecurrence(hour: 9, minute: 30, timeZone: 'UTC'),
    overrides: AlarmOverrides(
      soundIds: soundIds,
      shuffle: ShuffleConfig(
        mode: ShuffleMode.sequential,
        frequency: ShuffleFrequency.snooze,
      ),
    ),
  );

  Sound currentSound(OnlineCacheEntry entry) =>
      service.snapshot!.sounds.singleWhere((sound) => sound.id == entry.id);

  void expectFallbackOnly() {
    expect(native.entries, isNotEmpty);
    for (final entry in native.entries) {
      expect(entry['soundUris'], [bundledFallback.uri]);
    }
    final program = native.definitions.single['selectionProgram'] as Map;
    expect((program['sounds'] as Map).keys, [bundledFallback.uri]);
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('online-alarm-test-');
    database = AlarmDatabase(NativeDatabase.memory());
    store = DriftOnlineAudioStore(database);
    files = LocalOnlineAudioFiles(directory);
    native = FakeAlarmPlatform();
    service = AlarmService(
      repository: AlarmRepository(database),
      platform: CacheAwareAlarmPlatform(inner: native, database: database),
      clock: () => now,
      random: Random(17),
      detectTimeZone: () async => 'UTC',
      // An injected readable/decodable result cannot bypass online integrity.
      soundAvailability: (_) async => true,
    );
    client = MockClient((_) async => throw StateError('Unexpected networking'));
    online = OnlineAudioService(
      providers: [TestProvider()],
      http: OnlineHttp(client: client, userAgent: 'OnlineAlarmTests/1.0'),
      files: files,
      validator: TestValidator(),
      store: store,
      operationGate: OnlineAudioGate.forScope(database),
      clock: () => now,
    );
    await service.initialize();
  });

  tearDown(() async {
    await service.dispose();
    client.close();
    await database.close();
    await directory.delete(recursive: true);
  });

  test('actual cached playback is excluded from subsequent plans until policy permits it', () async {
    final entry = await cache('played');
    final uri = files.uri(entry.fileKey).toString();
    // Networking is disabled by default, but intact offline cache is eligible.
    await service.saveAlarm(alarm([entry.id]));
    expect(native.entries.first['soundUris'], [uri, bundledFallback.uri]);
    final occurrence = native.entries.first;
    native.queuedEvents = [
      {
        'id': 'actual-online-ring',
        'alarmId': 'a',
        'occurrenceId': occurrence['id'],
        'type': 'ring',
        'atMs': occurrence['fireAtMs'],
        'soundUri': uri,
      },
    ];
    await service.refresh();
    expect(await store.played(), {entry.track.identity});
    expect(service.snapshot!.history['a']!.records.single.soundId, entry.id);
    expect(currentSound(entry).available, isFalse);
    expectFallbackOnly();
    await service.setTheme('dark');
    expectFallbackOnly();

    await online.saveSettings(OnlineSettings(excludePlayed: false));
    await service.refresh();
    expect(currentSound(entry).available, isTrue);
    expect(native.entries.first['soundUris'], [uri, bundledFallback.uri]);
    expect(service.snapshot!.history['a']!.records, hasLength(1));
  });

  test('same-length decodable PCM modification is excluded before a new publication', () async {
    final entry = await cache('modified');
    await service.saveAlarm(alarm([entry.id]));
    expect(currentSound(entry).available, isTrue);
    final file = File.fromUri(files.uri(entry.fileKey));
    final replacement = _pcmWave(2000);
    expect(replacement.length, await file.length());
    expect(_decodePcmSamples(replacement), everyElement(2000));
    await file.writeAsBytes(replacement, flush: true);

    native.beforeSchedule = () async {
      expect(
        currentSound(entry).available,
        isTrue,
        reason: 'Snapshot is published after native scheduling',
      );
      final saved = await database.read('sounds', entry.id);
      expect(
        saved!['available'],
        isFalse,
        reason: 'Integrity rejection must commit before native publication',
      );
      final outbox = await database.read('outbox', 'schedule');
      expect(
        jsonEncode(outbox),
        isNot(contains(files.uri(entry.fileKey).toString())),
      );
    };
    await service.setTheme('dark');
    native.beforeSchedule = null;
    expect(currentSound(entry).available, isFalse);
    expectFallbackOnly();
    expect(await file.exists(), isTrue);
    expect(await store.list(), hasLength(1));
  });

  test(
    'missing metadata and size changes fail closed even with readable files',
    () async {
      final entry = await cache('metadata');
      await service.saveAlarm(alarm([entry.id]));
      await store.remove(entry.id);
      await service.refresh();
      expect(currentSound(entry).available, isFalse);
      expectFallbackOnly();

      await store.put(entry);
      await service.refresh();
      expect(currentSound(entry).available, isTrue);
      await File.fromUri(files.uri(entry.fileKey)).writeAsBytes([1, 2, 3]);
      await service.refresh();
      expect(currentSound(entry).available, isFalse);
      expectFallbackOnly();
    },
  );

  test('deleted catalog sound stays protected and records a retained snooze playback', () async {
    final entry = await cache('retained');
    final uri = files.uri(entry.fileKey).toString();
    await service.saveAlarm(alarm([entry.id]));
    final occurrence = native.entries.first;
    native.snoozes = [
      {
        'id': 'retained-snooze',
        'alarmId': 'a',
        'isSnooze': true,
        'soundUris': [uri, bundledFallback.uri],
      },
    ];
    await service.setAlarmEnabled('a', false);
    await service.deleteSound(entry.id);
    expect(await database.read('sounds', entry.id), isNull);
    expect(await store.protectedIds(), contains(entry.id));
    await online.saveSettings(OnlineSettings(cacheBytes: 0));
    expect((await online.evict()).withinBudget, isFalse);
    await expectLater(
      online.remove(entry.id),
      throwsA(isA<OnlineAudioException>()),
    );
    expect(await File.fromUri(files.uri(entry.fileKey)).exists(), isTrue);

    native.queuedEvents = [
      {
        'id': 'retained-online-ring',
        'alarmId': 'a',
        'occurrenceId': occurrence['id'],
        'type': 'ring',
        'atMs': (occurrence['fireAtMs'] as int) + 540000,
        'soundUri': uri,
        'actualSoundId': entry.id,
        'snoozeCursor': 1,
      },
    ];
    await service.refresh();
    expect(await store.played(), {entry.track.identity});
    expect(native.queuedEvents, isEmpty);
    expect(await store.protectedIds(), contains(entry.id));

    native.snoozes.clear();
    await service.refresh();
    expect(await store.protectedIds(), isEmpty);
    expect((await online.evict()).soundIds, [entry.id]);
    expect(await File.fromUri(files.uri(entry.fileKey)).exists(), isFalse);
    expect(await store.played(), {entry.track.identity});
  });

  test('disabled definition protects program-only cache choices while a snooze is pending', () async {
    final first = await cache('first');
    final second = await cache('second');
    await service.saveAlarm(alarm([first.id, second.id]));
    native.snoozes = [
      {
        'id': 'retained-snooze',
        'alarmId': 'a',
        'isSnooze': true,
        'soundUris': [files.uri(first.fileKey).toString(), bundledFallback.uri],
      },
    ];
    await service.setAlarmEnabled('a', false);
    expect(native.entries, isEmpty);
    expect(jsonEncode(await native.status()), isNot(contains(second.fileKey)));
    expect(jsonEncode(native.definitions), contains(second.fileKey));
    expect(await store.protectedIds(), {first.id, second.id});
    await online.saveSettings(OnlineSettings(cacheBytes: 0));
    expect((await online.evict()).soundIds, isEmpty);
    expect(await File.fromUri(files.uri(second.fileKey)).exists(), isTrue);
  });
}

// Small, valid mono 16-bit PCM WAVs. Changing samples preserves all container
// headers and the decoded duration, so a readability/decoder check still passes.
Uint8List _pcmWave(int sample) {
  final bytes = Uint8List(76);
  final data = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, ascii.encode('RIFF'));
  data.setUint32(4, bytes.length - 8, Endian.little);
  bytes.setRange(8, 16, ascii.encode('WAVEfmt '));
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 8000, Endian.little);
  data.setUint32(28, 16000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  bytes.setRange(36, 40, ascii.encode('data'));
  data.setUint32(40, bytes.length - 44, Endian.little);
  for (var offset = 44; offset < bytes.length; offset += 2) {
    data.setInt16(offset, sample, Endian.little);
  }
  return bytes;
}

List<int> _decodePcmSamples(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
  expect(ascii.decode(bytes.sublist(8, 16)), 'WAVEfmt ');
  expect(data.getUint16(20, Endian.little), 1);
  expect(data.getUint16(22, Endian.little), 1);
  expect(data.getUint16(34, Endian.little), 16);
  expect(data.getUint32(40, Endian.little), bytes.length - 44);
  return [
    for (var offset = 44; offset < bytes.length; offset += 2)
      data.getInt16(offset, Endian.little),
  ];
}
