import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

import 'support.dart';

Matcher errorCode(String code) =>
    isA<OnlineAudioException>().having((e) => e.code, 'code', code);

void main() {
  test(
    'download records exact attribution, measured size, hash and local URI',
    () async {
      final h = Harness();
      final input = track(digest: sha256.convert([1, 2, 3, 4]).toString());
      final entry = await h.service.download(input);
      expect(entry.sha256, input.expectedSha256);
      expect(entry.sizeBytes, 4);
      expect(entry.track.sourceUrl, input.sourceUrl);
      expect(entry.track.license.url, input.license.url);
      expect(h.files.staged, isEmpty);
      final sound = await h.service.resolveCachedOrFallback(entry.id);
      expect(sound.source, SoundSource.onlineCache);
      expect(Uri.parse(sound.uri).scheme, 'file');
      expect(sound.attribution, contains('Audio author'));
      expect(sound.attribution, contains(input.license.url.toString()));
      expect(sound.attribution, contains(input.sourceUrl.toString()));
      expect(h.requests, 1);
      expect(h.validator.validations, 1);
      await h.service.download(input);
      expect(h.requests, 1, reason: 'Intact cache hit does not download twice');
    },
  );

  test(
    'offline resolution makes no request and survives disabled networking',
    () async {
      final h = Harness();
      final entry = await h.service.download(track());
      await h.service.saveSettings(OnlineSettings(enabled: false));
      expect((await h.service.resolveCachedOrFallback(entry.id)).id, entry.id);
      expect(
        (await h.service.resolveCachedOrFallback('missing')).id,
        bundledFallback.id,
      );
      expect(h.requests, 1);
      expect(h.provider.searches, 0);
      await expectLater(
        h.service.search('bird'),
        throwsA(errorCode('disabled')),
      );
      await expectLater(
        h.service.download(track(id: '2')),
        throwsA(errorCode('disabled')),
      );
    },
  );

  test(
    'cache hits still enforce a newly supplied expected digest and size',
    () async {
      final h = Harness();
      await h.service.download(track());
      await expectLater(
        h.service.download(track(digest: '0' * 64)),
        throwsA(errorCode('checksum_mismatch')),
      );
      await expectLater(
        h.service.download(track(size: 5)),
        throwsA(errorCode('size_mismatch')),
      );
      expect(h.requests, 1);
    },
  );

  test(
    'unsupported licenses and malicious URLs are rejected before HTTP',
    () async {
      final h = Harness();
      for (final input in [
        track(licenseName: 'CC BY-SA 4.0'),
        track(licenseName: 'CC BY-NC 4.0'),
        track(licenseName: 'Unknown'),
        track(url: 'https://127.0.0.1/private'),
        track(url: 'https://upload.wikimedia.org.evil.test/audio.ogg'),
        track(url: 'http://upload.wikimedia.org/audio.ogg'),
        track(url: 'https://upload.wikimedia.org:8443/audio.ogg'),
        track(url: 'https://user@upload.wikimedia.org/audio.ogg'),
      ]) {
        await expectLater(
          h.service.download(input),
          throwsA(errorCode('invalid_track')),
        );
      }
      expect(h.requests, 0);
    },
  );

  test('failed download returns bundled fallback and refuses a remote fallback URI', () async {
    var requests = 0;
    final h = Harness(
      client: MockClient((_) async {
        requests++;
        return http.Response('missing', 404);
      }),
    );
    final sound = await h.service.prefetchOrFallback(
      track(),
      fallback: Sound(
        id: 'remote',
        name: 'Unsafe',
        uri: 'https://example.test/a.mp3',
      ),
    );
    expect(sound.id, bundledFallback.id);
    expect(requests, 1);
    expect(await h.service.list(), isEmpty);
    expect(h.files.saved, isEmpty);
  });

  test(
    'checksum, declared size, content type and decoder failures never cache',
    () async {
      final h = Harness();
      await expectLater(
        h.service.download(track(digest: '0' * 64)),
        throwsA(errorCode('checksum_mismatch')),
      );
      await expectLater(
        h.service.download(track(size: 3)),
        throwsA(errorCode('size_mismatch')),
      );
      expect(h.files.stages, 0);
      h.validator.reject = true;
      expect(
        (await h.service.prefetchOrFallback(track())).id,
        bundledFallback.id,
      );
      expect(h.files.staged, isEmpty);
      expect(h.files.saved, isEmpty);
      expect(await h.service.list(), isEmpty);
      final bad = Harness(
        client: MockClient(
          (_) async => http.Response.bytes(
            [1, 2, 3, 4],
            200,
            headers: {'content-type': 'text/html'},
          ),
        ),
      );
      await expectLater(
        bad.service.download(track()),
        throwsA(errorCode('unsupported_content_type')),
      );
    },
  );

  test('metadata size cap rejects before download; streamed cap rejects before staging', () async {
    final h = Harness();
    await h.service.saveSettings(
      OnlineSettings(enabled: true, maxDownloadBytes: 3),
    );
    await expectLater(
      h.service.download(track()),
      throwsA(errorCode('size_limit')),
    );
    expect(h.requests, 0);
    await expectLater(
      h.service.download(track(size: null)),
      throwsA(errorCode('size_limit')),
    );
    expect(h.files.stages, 0);
  });

  test(
    'missing or same-length corrupted cache resolves to fallback offline',
    () async {
      final h = Harness();
      final entry = await h.service.download(track());
      h.files.saved[entry.fileKey] = [4, 3, 2, 1];
      expect(
        (await h.service.resolveCachedOrFallback(entry.id)).id,
        bundledFallback.id,
      );
      h.files.saved.remove(entry.fileKey);
      expect(
        (await h.service.resolveCachedOrFallback(entry.id)).id,
        bundledFallback.id,
      );
      expect(h.requests, 1);
    },
  );

  test(
    'LRU eviction uses offline accesses and keeps protected + pinned audio',
    () async {
      final h = Harness();
      await h.service.saveSettings(
        OnlineSettings(enabled: true, cacheBytes: 16),
      );
      final a = await h.service.download(track(id: 'a'));
      h.now = h.now.add(const Duration(seconds: 1));
      final b = await h.service.download(track(id: 'b'));
      h.now = h.now.add(const Duration(seconds: 1));
      final c = await h.service.download(track(id: 'c'), pinned: true);
      final d = await h.service.download(track(id: 'd'));
      await h.service.protectScheduled({a.id});
      await expectLater(
        h.service.remove(a.id),
        throwsA(errorCode('protected_cache')),
      );
      await expectLater(
        h.service.remove(c.id),
        throwsA(errorCode('protected_cache')),
      );
      h.now = h.now.add(const Duration(seconds: 1));
      await h.service.resolveCachedOrFallback(b.id);
      await h.service.download(track(id: 'e'));
      final ids = (await h.service.list()).map((e) => e.id).toSet();
      expect(ids, containsAll([a.id, b.id, c.id]));
      expect(ids, isNot(contains(d.id)));
      expect(h.files.saved.containsKey(d.fileKey), isFalse);
    },
  );

  test(
    'protected-only budget exhaustion rejects incoming and preserves files',
    () async {
      final h = Harness();
      await h.service.saveSettings(
        OnlineSettings(enabled: true, cacheBytes: 4),
      );
      final a = await h.service.download(track(id: 'a'));
      await h.service.protectScheduled({a.id});
      await expectLater(
        h.service.download(track(id: 'b')),
        throwsA(errorCode('cache_full')),
      );
      expect((await h.service.list()).single.id, a.id);
      expect(h.files.saved.length, 1);
      expect(h.files.staged, isEmpty);
      await h.service.saveSettings(
        OnlineSettings(enabled: true, cacheBytes: 0),
      );
      expect((await h.service.evict()).withinBudget, isFalse);
      expect(h.files.saved.length, 1);
    },
  );

  test('exclude-played survives eviction and excludes search, download and selection', () async {
    final h = Harness();
    final a = await h.service.download(track(id: 'a'));
    await h.service.markPlayed(a.id);
    h.provider.results = [track(id: 'a'), track(id: 'b')];
    expect((await h.service.search('birds')).single.id, 'b');
    expect(
      (await h.service.resolveCachedOrFallback(a.id)).id,
      bundledFallback.id,
    );
    await h.service.evict();
    expect(await h.service.list(), isEmpty);
    expect(h.store.history, contains('wikimedia-commons:a'));
    await expectLater(
      h.service.download(track(id: 'a')),
      throwsA(errorCode('already_played')),
    );
    await h.service.saveSettings(
      OnlineSettings(enabled: true, excludePlayed: false),
    );
    expect((await h.service.search('birds')).length, 2);
  });

  test(
    'pinned played sounds remain stored but are excluded from selection',
    () async {
      final h = Harness();
      final a = await h.service.download(track(), pinned: true);
      await h.service.markPlayed(a.id);
      await h.service.evict();
      expect((await h.service.list()).single.id, a.id);
      expect(
        (await h.service.resolveCachedOrFallback(a.id)).id,
        bundledFallback.id,
      );
    },
  );

  test(
    'cancelling decoder cleans staging and releases mutation queue',
    () async {
      final h = Harness();
      final token = OnlineCancellation();
      h.validator.gate = Completer<void>();
      final operation = h.service.download(track(), cancellation: token);
      final assertion = expectLater(operation, throwsA(isA<OnlineCancelled>()));
      while (h.validator.validations == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      token.cancel();
      await assertion;
      h.validator.gate!.complete();
      h.validator.gate = null;
      expect(h.files.staged, isEmpty);
      expect(h.files.saved, isEmpty);
      await h.service.download(track(id: 'next'));
      expect((await h.service.list()).length, 1);
    },
  );

  test('commit or metadata failures clean partial files', () async {
    final h = Harness();
    h.files.failCommit = true;
    await expectLater(
      h.service.download(track()),
      throwsA(errorCode('commit_failed')),
    );
    expect(h.files.staged, isEmpty);
    h.files.failCommit = false;
    h.store.failPut = true;
    await expectLater(h.service.download(track()), throwsStateError);
    expect(h.files.staged, isEmpty);
    expect(h.files.saved, isEmpty);
  });

  test('concurrent downloads cannot race beyond the cache budget', () async {
    final h = Harness();
    await h.service.saveSettings(OnlineSettings(enabled: true, cacheBytes: 4));
    await Future.wait([
      h.service.download(track(id: 'a')),
      h.service.download(track(id: 'b')),
    ]);
    expect((await h.service.list()).length, 1);
    expect(h.files.saved.length, 1);
  });
}
