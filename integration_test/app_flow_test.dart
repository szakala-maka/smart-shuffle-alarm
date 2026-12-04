import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/core/platform/alarm_platform.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/alarm.dart';
import 'package:smart_shuffle_alarm/features/audio/data/sound_importer.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';

import 'fixtures/codec_samples.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'device codec, persistent sound copy, CRUD and OS reconciliation',
    (tester) async {
      final database = AlarmDatabase(NativeDatabase.memory());
      const platform = MethodChannelAlarmPlatform();
      final service = AlarmService(
        repository: AlarmRepository(database),
        platform: platform,
      );
      final directory = await Directory.systemTemp.createTemp(
        'smartshuffle-device-import-',
      );
      try {
        final initialized = await service.initialize();
        expect(
          initialized.lastError?.contains('Local timezone unavailable'),
          isNot(true),
          reason: 'Device timezone must exist in the bundled IANA database',
        );
        for (final sample in compressedAudioSamples.entries) {
          final encodedBytes = base64Decode(sample.value);
          final codecImporter = SoundImporter(
            picker: () async => PickedSound(
              name: sample.key,
              size: encodedBytes.length,
              bytes: Stream<List<int>>.value(encodedBytes),
            ),
            directory: () async => directory,
          );
          // Exercise the production platform decoder, not a header-only fake.
          final decoded = await codecImporter.importSound();
          expect(decoded, isNotNull, reason: 'Device decoder: ${sample.key}');
          expect(
            await File.fromUri(Uri.parse(decoded!.uri)).length(),
            encodedBytes.length,
          );
        }
        final data = await rootBundle.load('assets/sounds/bright.wav');
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final importer = SoundImporter(
          picker: () async => PickedSound(
            name: 'original-bright.wav',
            size: bytes.length,
            bytes: Stream<List<int>>.value(bytes),
          ),
          directory: () async => directory,
        );
        // Uses the production just_audio decoder on this emulator.
        final imported = (await importer.importSound())!;
        expect(await File.fromUri(Uri.parse(imported.uri)).exists(), isTrue);
        await service.saveSound(imported);
        await service.saveCollection(
          SoundCollection(
            id: 'device-collection',
            name: 'Device sounds',
            soundIds: [imported.id],
          ),
        );
        // Planner recurrence has minute precision. Rounding now+75 seconds down
        // gives native publication at least 15 seconds and at most 75 seconds.
        final future = DateTime.now().toUtc().add(const Duration(seconds: 75));
        var alarm = Alarm(
          id: 'device-flow',
          label: 'Device import',
          recurrence: AlarmRecurrence(
            hour: future.hour,
            minute: future.minute,
            timeZone: 'UTC',
            weekdays: [],
            oneShotDate: future,
          ),
          overrides: AlarmOverrides(collectionId: 'device-collection'),
        );
        final created = await service.saveAlarm(alarm);
        expect(created.schedulingPending, isFalse, reason: created.lastError);
        expect(
          created.pendingEntries.any((e) => e['alarmId'] == alarm.id),
          isTrue,
        );
        final scheduled = created.pendingEntries.firstWhere(
          (e) => e['alarmId'] == alarm.id,
        );
        expect((scheduled['soundUris'] as List).first, imported.uri);
        final deadline = DateTime.now().add(const Duration(seconds: 100));
        Map<String, dynamic>? observedRing;
        while (DateTime.now().isBefore(deadline)) {
          final events = await platform.events();
          final rings = events.where(
            (event) =>
                event['type'] == 'ring' &&
                event['alarmId'] == alarm.id &&
                event['soundUri'] == imported.uri,
          );
          if (rings.isNotEmpty) {
            observedRing = rings.last;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        expect(
          observedRing,
          isNotNull,
          reason: 'Actual private imported WAV playback',
        );
        final dismissed = await service.dismiss(alarm.id);
        expect(dismissed.activeEntry, isNull);
        expect(
          dismissed.history[alarm.id]!.records.any(
            (r) => r.soundId == imported.id,
          ),
          isTrue,
        );
        // The consumed one-shot is disabled. Publish a new future time before
        // exercising edits and deleted-file fallback for the same definition.
        final editedTime = DateTime.now().toUtc().add(
          const Duration(minutes: 10),
        );
        alarm = alarm.copyWith(
          label: 'Edited on device',
          recurrence: AlarmRecurrence(
            hour: editedTime.hour,
            minute: editedTime.minute,
            timeZone: 'UTC',
            weekdays: [],
            oneShotDate: editedTime,
          ),
        );
        expect(
          (await service.saveAlarm(alarm)).alarms.single.label,
          'Edited on device',
        );
        // The next reconciliation rejects a deleted private file without blocking.
        await File.fromUri(Uri.parse(imported.uri)).delete();
        final refreshed = await service.refresh();
        expect(
          refreshed.sounds.firstWhere((s) => s.id == imported.id).available,
          isFalse,
        );
        final fallback = refreshed.pendingEntries.firstWhere(
          (e) => e['alarmId'] == alarm.id,
        );
        expect((fallback['soundUris'] as List).first, bundledFallback.uri);
        final deleted = await service.deleteAlarm(alarm.id);
        expect(deleted.alarms, isEmpty);
        expect(deleted.pendingEntries, isEmpty);
      } finally {
        await platform.dismiss('device-flow');
        await platform.schedule(entries: [], alarms: []);
        await service.dispose();
        await database.close();
        await directory.delete(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
