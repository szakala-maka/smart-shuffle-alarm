import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/core/platform/alarm_platform.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/alarm.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

class _ObservedClient extends http.BaseClient {
  _ObservedClient(this.inner);
  final http.Client inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await inner.send(request);
    debugPrint(
      'Live Commons transport: host=${request.url.host}; '
      'status=${response.statusCode}; '
      'encoding=${response.headers['content-encoding']}; '
      'transferBytes=${response.contentLength}',
    );
    return response;
  }

  @override
  void close() => inner.close();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'live licensed download validates on device and rings from offline cache',
    (tester) async {
      final database = AlarmDatabase(NativeDatabase.memory());
      const native = MethodChannelAlarmPlatform();
      final platform = CacheAwareAlarmPlatform(
        inner: native,
        database: database,
      );
      final alarms = AlarmService(
        repository: AlarmRepository(database),
        platform: platform,
      );
      final directory = await Directory.systemTemp.createTemp(
        'smartshuffle-live-online-',
      );
      final client = _ObservedClient(http.Client());
      final transport = OnlineHttp(
        client: client,
        userAgent: 'SmartShuffleAlarm/0.1.0 (https://github.com/szakala-maka/smart-shuffle-alarm)',
      );
      final store = DriftOnlineAudioStore(database);
      final online = OnlineAudioService(
        providers: [WikimediaCommonsProvider(transport)],
        http: transport,
        files: LocalOnlineAudioFiles(directory),
        validator: JustAudioOnlineValidator(),
        store: store,
        operationGate: OnlineAudioGate.forScope(database),
      );
      const alarmId = 'live-online-alarm';
      try {
        final initial = await alarms.initialize();
        expect(initial.nativeStatus['exactAlarms'], isTrue);
        await online.saveSettings(OnlineSettings(enabled: true));
        final tracks =
            (await online.search('beep'))
                .where((track) => (track.sizeBytes ?? 0) <= 20 * 1024 * 1024)
                .toList()
              ..sort((a, b) => (a.sizeBytes ?? 0).compareTo(b.sizeBytes ?? 0));
        expect(tracks, isNotEmpty, reason: 'Live permitted Commons audio');
        final entry = await online.download(tracks.first);
        expect(entry.track.license.permitted, isTrue);
        expect(entry.track.attribution, contains(entry.track.license.artist));
        expect(entry.sha256, matches(RegExp(r'^[a-f0-9]{64}$')));
        expect((await store.list()).single.toJson(), entry.toJson());

        // Close the real transport before resolving or scheduling. Ringing must
        // consume the verified local copy with online discovery disabled.
        client.close();
        await online.saveSettings(OnlineSettings(enabled: false));
        final sound = await online.resolveCachedOrFallback(entry.id);
        expect(sound.id, entry.id);
        expect(sound.source, SoundSource.onlineCache);
        expect(
          await File.fromUri(Uri.parse(sound.uri)).length(),
          entry.sizeBytes,
        );
        await alarms.saveSound(sound);
        final future = DateTime.now().toUtc().add(const Duration(seconds: 75));
        final scheduled = await alarms.saveAlarm(
          Alarm(
            id: alarmId,
            label: 'Live cached Commons audio',
            recurrence: AlarmRecurrence(
              hour: future.hour,
              minute: future.minute,
              timeZone: 'UTC',
              weekdays: [],
              oneShotDate: future,
            ),
            overrides: AlarmOverrides(soundIds: [sound.id]),
          ),
        );
        expect(
          scheduled.schedulingPending,
          isFalse,
          reason: scheduled.lastError,
        );
        final pending = scheduled.pendingEntries.firstWhere(
          (entry) => entry['alarmId'] == alarmId,
        );
        expect((pending['soundUris'] as List).first, sound.uri);
        expect(await store.protectedIds(), contains(sound.id));
        await expectLater(
          online.remove(sound.id),
          throwsA(
            isA<OnlineAudioException>().having(
              (error) => error.code,
              'code',
              'protected_cache',
            ),
          ),
        );

        final deadline = DateTime.now().add(const Duration(seconds: 100));
        Json? ring;
        while (DateTime.now().isBefore(deadline)) {
          final matches = (await native.events()).where(
            (event) =>
                event['type'] == 'ring' &&
                event['alarmId'] == alarmId &&
                event['soundUri'] == sound.uri,
          );
          if (matches.isNotEmpty) {
            ring = matches.last;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        expect(ring, isNotNull, reason: 'Actual native cached-file playback');
        final dismissed = await alarms.dismiss(alarmId);
        expect(dismissed.activeEntry, isNull);
        expect(
          dismissed.history[alarmId]!.records.map((record) => record.soundId),
          contains(sound.id),
        );
        expect(await store.played(), contains(entry.track.identity));
        expect(
          (await online.resolveCachedOrFallback(entry.id)).id,
          bundledFallback.id,
          reason: 'Actual playback excludes the online identity from reuse',
        );
        debugPrint(
          'Live Commons mobile/native evidence: ${entry.track.attribution}; '
          'bytes=${entry.sizeBytes}; sha256=${entry.sha256}; '
          'actualUri=${ring!['soundUri']}; networkClosedBeforeSchedule=true',
        );
      } finally {
        client.close();
        await native.dismiss(alarmId);
        await native.schedule(entries: [], alarms: []);
        await alarms.dispose();
        await database.close();
        await directory.delete(recursive: true);
      }
    },
    skip: !const bool.fromEnvironment('LIVE_COMMONS'),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
