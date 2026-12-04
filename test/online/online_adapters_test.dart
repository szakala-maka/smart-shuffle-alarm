import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Drift metadata, settings, played and schedule protection survive reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'online-audio-store-',
      );
      final file = File('${directory.path}/metadata.sqlite');
      var database = AlarmDatabase(NativeDatabase(file));
      try {
        var store = DriftOnlineAudioStore(database);
        expect((await store.settings()).enabled, isFalse);
        final h = Harness();
        final entry = await h.service.download(track());
        await store.put(entry);
        await store.saveSettings(
          OnlineSettings(
            enabled: true,
            cacheBytes: 12345,
            maxDownloadBytes: 1234,
            excludePlayed: false,
          ),
        );
        await store.markPlayed(entry.track.identity);
        await store.protect({entry.id});
        await database.close();
        database = AlarmDatabase(NativeDatabase(file));
        store = DriftOnlineAudioStore(database);
        expect((await store.list()).single.toJson(), entry.toJson());
        expect((await store.settings()).policy.maxBytes, 12345);
        expect((await store.settings()).maxDownloadBytes, 1234);
        expect((await store.settings()).policy.excludePlayed, isFalse);
        expect(await store.played(), {entry.track.identity});
        expect(await store.protectedIds(), {entry.id});
        await store.remove(entry.id);
        expect(await store.list(), isEmpty);
        expect(await store.played(), {entry.track.identity});
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('real files + in-memory Drift cache downloads, resolves and detects corruption', () async {
    final directory = await Directory.systemTemp.createTemp(
      'online-audio-files-',
    );
    final database = AlarmDatabase(NativeDatabase.memory());
    final client = MockClient(
      (_) async => http.Response.bytes(
        [1, 2, 3, 4],
        200,
        headers: {'content-type': 'audio/ogg'},
      ),
    );
    try {
      final store = DriftOnlineAudioStore(database);
      final files = LocalOnlineAudioFiles(directory);
      final api = OnlineAudioService(
        providers: [TestProvider()],
        http: OnlineHttp(client: client, userAgent: 'OnlineUnitTests/1.0'),
        files: files,
        validator: TestValidator(),
        store: store,
      );
      await api.saveSettings(OnlineSettings(enabled: true));
      final entry = await api.download(track());
      expect(
        (await directory.list().toList()).length,
        1,
        reason: 'Staging directory is gone after commit',
      );
      final sound = await api.resolveCachedOrFallback(entry.id);
      expect(await File.fromUri(Uri.parse(sound.uri)).readAsBytes(), [
        1,
        2,
        3,
        4,
      ]);
      expect(sound.source, SoundSource.onlineCache);
      await File.fromUri(files.uri(entry.fileKey)).writeAsBytes([9, 8, 7, 6]);
      expect(
        (await api.resolveCachedOrFallback(entry.id)).id,
        bundledFallback.id,
      );
      await api.remove(entry.id);
      expect(await directory.list().toList(), isEmpty);
      expect(await api.list(), isEmpty);
    } finally {
      client.close();
      await database.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'local file adapter rejects traversal and only discards tracked staging',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'online-audio-paths-',
      );
      try {
        final files = LocalOnlineAudioFiles(directory);
        expect(
          () => files.uri('../outside.ogg'),
          throwsA(isA<OnlineAudioException>()),
        );
        await expectLater(
          files.remove('C:/outside.ogg'),
          throwsA(isA<OnlineAudioException>()),
        );
        await files.discard(directory.path);
        expect(await directory.exists(), isTrue);
        final staged = await files.stage([1, 2, 3, 4], 'ogg');
        final key = 'online-${'a' * 64}-${'b' * 64}.ogg';
        await files.commit(staged, key);
        await files.discard(staged);
        await expectLater(
          files.read(key, 3),
          throwsA(isA<OnlineAudioException>()),
        );
        expect(await files.read(key, 4), [1, 2, 3, 4]);
        await files.remove(key);
        expect(await files.read(key, 4), isNull);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'optional user credentials use secure storage and can be removed',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final credentials = SecureProviderCredentials(
        const FlutterSecureStorage(),
      );
      expect(await credentials.read('future-provider'), isNull);
      await credentials.write('future-provider', 'test-only-value');
      expect(await credentials.read('future-provider'), 'test-only-value');
      await credentials.write('future-provider', null);
      expect(await credentials.read('future-provider'), isNull);
      expect(() => credentials.read('../bad'), throwsArgumentError);
    },
  );
}
