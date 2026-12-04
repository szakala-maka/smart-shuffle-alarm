import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../../audio/domain/cache_policy.dart';
import '../../audio/domain/sound.dart';
import '../data/online_http.dart';
import '../domain/online_audio.dart';
import 'online_audio_gate.dart';

/// Foreground prefetch/cache API. No provider or HTTP call is reachable from
/// resolveCachedOrFallback: it supplies file URIs to the schedule-time planner.
/// Use one instance per store; mutations are serialized within this instance.
class OnlineAudioService {
  OnlineAudioService({
    required Iterable<OnlineAudioProvider> providers,
    required this.http,
    required this.files,
    required this.validator,
    required this.store,
    this.operationGate,
    DateTime Function()? clock,
  }) : providers = {for (final provider in providers) provider.id: provider},
       clock = clock ?? DateTime.now;
  final Map<String, OnlineAudioProvider> providers;
  final OnlineHttp http;
  final OnlineAudioFiles files;
  final OnlineAudioValidator validator;
  final OnlineAudioStore store;
  final OnlineAudioGate? operationGate;
  final DateTime Function() clock;
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    if (operationGate != null) return operationGate!.run(action);
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<OnlineSettings> settings() => store.settings();
  Future<List<OnlineCacheEntry>> list() => store.list();
  Future<void> saveSettings(OnlineSettings settings) => _serial(() async {
    if (!providers.containsKey(settings.providerId)) {
      throw const OnlineAudioException('unknown_provider');
    }
    await store.saveSettings(settings);
    await _evict(settings.policy);
  });

  Future<List<OnlineTrack>> search(
    String query, {
    int limit = 10,
    OnlineCancellation? cancellation,
  }) async {
    final settings = await store.settings();
    if (!settings.enabled) throw const OnlineAudioException('disabled');
    final provider = providers[settings.providerId];
    if (provider == null) throw const OnlineAudioException('unknown_provider');
    final tracks = await provider.search(
      query,
      limit: limit,
      cancellation: cancellation,
    );
    final played = settings.policy.excludePlayed
        ? await store.played()
        : <String>{};
    return tracks
        .where(
          (track) =>
              !played.contains(track.identity) && _valid(track, provider),
        )
        .toList();
  }

  bool _valid(OnlineTrack track, OnlineAudioProvider provider) =>
      track.providerId == provider.id &&
      track.id.isNotEmpty &&
      track.id.length <= 200 &&
      track.title.isNotEmpty &&
      track.license.permitted &&
      trustedHttps(track.downloadUrl, provider.mediaHosts) &&
      trustedHttps(track.sourceUrl, provider.sourceHosts) &&
      onlineAudioExtensions.containsKey(track.mimeType) &&
      (track.sizeBytes == null || track.sizeBytes! > 0) &&
      (track.expectedSha256 == null ||
          RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(track.expectedSha256!));

  static String cacheId(OnlineTrack track) =>
      'online-${crypto.sha256.convert(utf8.encode(track.identity))}';

  Future<OnlineCacheEntry> download(
    OnlineTrack track, {
    bool pinned = false,
    OnlineCancellation? cancellation,
  }) => _serial(() async {
    final token = cancellation ?? OnlineCancellation();
    token.check();
    final settings = await store.settings();
    if (!settings.enabled) throw const OnlineAudioException('disabled');
    final provider = providers[track.providerId];
    if (provider == null || !_valid(track, provider)) {
      throw const OnlineAudioException('invalid_track');
    }
    if (settings.policy.excludePlayed &&
        (await store.played()).contains(track.identity)) {
      throw const OnlineAudioException('already_played');
    }
    final id = cacheId(track);
    final entries = await store.list();
    final existing = entries.where((entry) => entry.id == id).firstOrNull;
    if (existing != null &&
        await _intact(existing, settings.maxDownloadBytes)) {
      token.check();
      if (track.expectedSha256 != null &&
          track.expectedSha256!.toLowerCase() != existing.sha256) {
        throw const OnlineAudioException('checksum_mismatch');
      }
      if (track.sizeBytes != null && track.sizeBytes != existing.sizeBytes) {
        throw const OnlineAudioException('size_mismatch');
      }
      final updated = existing.update(
        lastAccess: clock().toUtc(),
        pinned: pinned || existing.pinned,
      );
      await store.put(updated);
      return updated;
    }
    if (existing != null &&
        (existing.pinned || (await store.protectedIds()).contains(id))) {
      throw const OnlineAudioException('protected_cache_unavailable');
    }
    if (track.sizeBytes != null &&
        track.sizeBytes! > settings.maxDownloadBytes) {
      throw const OnlineAudioException('size_limit');
    }
    final response = await http.get(
      track.downloadUrl,
      hosts: provider.mediaHosts,
      maxBytes: settings.maxDownloadBytes,
      cancellation: token,
    );
    if (response.contentType != null &&
        response.contentType != 'application/octet-stream' &&
        onlineAudioExtensions[response.contentType] !=
            onlineAudioExtensions[track.mimeType]) {
      throw const OnlineAudioException('unsupported_content_type');
    }
    final bytes = response.bytes;
    if (track.sizeBytes != null && bytes.length != track.sizeBytes) {
      throw const OnlineAudioException('size_mismatch');
    }
    final digest = crypto.sha256.convert(bytes).toString();
    if (track.expectedSha256 != null &&
        track.expectedSha256!.toLowerCase() != digest) {
      throw const OnlineAudioException('checksum_mismatch');
    }
    token.check();
    final extension = onlineAudioExtensions[track.mimeType]!;
    final stagedPath = await files.stage(bytes, extension);
    final fileKey = '$id-$digest.$extension';
    var committed = false;
    var stored = false;
    try {
      try {
        await validator.validate(stagedPath, token);
      } on OnlineCancelled {
        rethrow;
      } on Exception {
        throw const OnlineAudioException('decode_failed');
      }
      token.check();
      final entry = OnlineCacheEntry(
        id: id,
        track: track,
        fileKey: fileKey,
        sha256: digest,
        sizeBytes: bytes.length,
        lastAccess: clock().toUtc(),
        pinned: pinned,
      );
      // Protect the prospective entry while calculating space; fail before
      // deleting anything if protected/pinned entries cannot fit the budget.
      await _evict(settings.policy, incoming: entry);
      await files.commit(stagedPath, fileKey);
      committed = true;
      await store.put(entry);
      stored = true;
      if (existing != null && existing.fileKey != fileKey) {
        await files.remove(existing.fileKey);
      }
      return entry;
    } finally {
      await files.discard(stagedPath);
      if (committed && !stored) await files.remove(fileKey);
    }
  });

  Future<bool> _intact(OnlineCacheEntry entry, int maxBytes) async {
    try {
      final bytes = await files.read(entry.fileKey, maxBytes);
      return bytes != null &&
          entry.sizeBytes > 0 &&
          bytes.length == entry.sizeBytes &&
          (entry.track.expectedSha256 == null ||
              entry.track.expectedSha256!.toLowerCase() == entry.sha256) &&
          crypto.sha256.convert(bytes).toString() == entry.sha256;
    } on Exception {
      return false;
    }
  }

  /// Always offline. Verifies file size/hash before handing a URI to the
  /// planner; native playback still needs its bundled missing-file fallback.
  Future<Sound> resolveCachedOrFallback(String id, {Sound? fallback}) =>
      _serial(() async {
        final safeFallback = _fallback(fallback);
        final settings = await store.settings();
        final played = settings.policy.excludePlayed
            ? await store.played()
            : <String>{};
        final entry = (await store.list())
            .where((entry) => entry.id == id)
            .firstOrNull;
        if (entry == null ||
            played.contains(entry.track.identity) ||
            !entry.track.license.permitted ||
            !await _intact(entry, settings.maxDownloadBytes)) {
          return safeFallback;
        }
        await store.put(entry.update(lastAccess: clock().toUtc()));
        return entry.sound(files.uri(entry.fileKey));
      });

  Sound _fallback(Sound? candidate) {
    if (candidate == null || !candidate.available) return bundledFallback;
    final scheme = Uri.tryParse(candidate.uri)?.scheme;
    return scheme == 'file' || scheme == 'asset' || scheme == 'content'
        ? candidate
        : bundledFallback;
  }

  /// Call only during foreground prefetch, never from a ring receiver.
  Future<Sound> prefetchOrFallback(
    OnlineTrack track, {
    Sound? fallback,
    OnlineCancellation? cancellation,
  }) async {
    try {
      final entry = await download(track, cancellation: cancellation);
      return await resolveCachedOrFallback(entry.id, fallback: fallback);
    } on OnlineCancelled {
      rethrow;
    } on Exception {
      return _fallback(fallback);
    }
  }

  Future<void> markPlayed(String cacheId) => _serial(() async {
    final entry = (await store.list())
        .where((entry) => entry.id == cacheId)
        .firstOrNull;
    if (entry != null) await store.markPlayed(entry.track.identity);
  });

  Future<void> pin(String id, bool pinned) => _serial(() async {
    final entry = (await store.list())
        .where((entry) => entry.id == id)
        .firstOrNull;
    if (entry == null) throw const OnlineAudioException('not_cached');
    await store.put(entry.update(pinned: pinned));
  });

  /// Persist the complete union of pending + active native-plan sound IDs
  /// BEFORE publishing a new plan. Release old IDs only after native ack.
  Future<void> protectScheduled(Set<String> ids) =>
      _serial(() => store.protect(Set.of(ids)));

  Future<void> remove(String id) => _serial(() async {
    final entry = (await store.list())
        .where((entry) => entry.id == id)
        .firstOrNull;
    if (entry == null) return;
    if (entry.pinned || (await store.protectedIds()).contains(id)) {
      throw const OnlineAudioException('protected_cache');
    }
    await files.remove(entry.fileKey);
    await store.remove(id);
  });

  Future<CacheEviction> evict() =>
      _serial(() async => _evict((await store.settings()).policy));

  Future<CacheEviction> _evict(
    CachePolicy policy, {
    OnlineCacheEntry? incoming,
  }) async {
    final entries = (await store.list())
        .where((entry) => entry.id != incoming?.id)
        .toList();
    final played = await store.played();
    final protected = await store.protectedIds();
    if (incoming != null) {
      entries.add(incoming);
      protected.add(incoming.id);
    }
    final result = policy.evict(
      entries.map(
        (entry) => CachedSound(
          id: entry.id,
          sizeBytes: entry.sizeBytes,
          lastAccess: entry.lastAccess,
          pinned: entry.pinned,
          played: played.contains(entry.track.identity),
        ),
      ),
      protectedIds: protected,
    );
    if (incoming != null && !result.withinBudget) {
      throw const OnlineAudioException('cache_full');
    }
    for (final id in result.soundIds) {
      final entry = entries.firstWhere((entry) => entry.id == id);
      await files.remove(entry.fileKey);
      await store.remove(id);
    }
    return result;
  }
}
