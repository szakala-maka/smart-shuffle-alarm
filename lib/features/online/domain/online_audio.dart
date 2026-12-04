import 'dart:async';

import '../../audio/domain/cache_policy.dart';
import '../../audio/domain/sound.dart';

class OnlineAudioException implements Exception {
  const OnlineAudioException(this.code, {this.transient = false});
  final String code;
  final bool transient;
  @override
  String toString() => 'OnlineAudioException($code)';
}

class OnlineCancelled extends OnlineAudioException {
  const OnlineCancelled() : super('cancelled');
}

/// Cancellation subscriptions are removed when an operation finishes.
class OnlineCancellation {
  bool _cancelled = false;
  final _listeners = <void Function()>{};
  bool get isCancelled => _cancelled;
  void check() {
    if (_cancelled) throw const OnlineCancelled();
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void Function() listen(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
    return () => _listeners.remove(listener);
  }

  Future<T> bind<T>(Future<T> operation) async {
    check();
    final stopped = Completer<T>();
    final unsubscribe = listen(
      () => stopped.completeError(const OnlineCancelled()),
    );
    try {
      return await Future.any([operation, stopped.future]);
    } finally {
      unsubscribe();
    }
  }
}

bool trustedHttps(Uri uri, Set<String> hosts) =>
    uri.scheme == 'https' &&
    hosts.contains(uri.host) &&
    uri.userInfo.isEmpty &&
    (!uri.hasPort || uri.port == 443) &&
    !uri.hasFragment;

/// Exact metadata plus a matching canonical URL; never guess from a filename,
/// uploader, category, generic Commons policy, or an HTML hyperlink.
class OnlineLicense {
  OnlineLicense({
    required this.name,
    required this.url,
    required this.artist,
    this.credit = '',
  });
  final String name;
  final Uri url;
  final String artist;
  final String credit;

  bool get permitted {
    if (artist.trim().isEmpty || !trustedHttps(url, {'creativecommons.org'})) {
      return false;
    }
    if (url.hasQuery) return false;
    final normalized = name.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final path = url.path.endsWith('/') ? url.path : '${url.path}/';
    if (normalized == 'cc0' || normalized == 'cc0 1.0') {
      return path == '/publicdomain/zero/1.0/';
    }
    if (normalized == 'public domain') return path == '/publicdomain/mark/1.0/';
    final by = RegExp(r'^cc by (1\.0|2\.0|2\.5|3\.0|4\.0)$')
        .firstMatch(normalized);
    return by != null && path == '/licenses/by/${by[1]}/';
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'url': url.toString(),
    'artist': artist,
    'credit': credit,
  };
  factory OnlineLicense.fromJson(Map<String, dynamic> json) => OnlineLicense(
    name: json['name'] as String,
    url: Uri.parse(json['url'] as String),
    artist: json['artist'] as String,
    credit: json['credit'] as String? ?? '',
  );
}

const onlineAudioExtensions = <String, String>{
  'audio/mpeg': 'mp3',
  'audio/mp3': 'mp3',
  'audio/wav': 'wav',
  'audio/x-wav': 'wav',
  'audio/wave': 'wav',
  'audio/mp4': 'm4a',
  'audio/aac': 'aac',
  'audio/ogg': 'ogg',
  'application/ogg': 'ogg',
  'audio/flac': 'flac',
  'audio/x-flac': 'flac',
};

class OnlineTrack {
  OnlineTrack({
    required this.providerId,
    required this.id,
    required this.title,
    required this.downloadUrl,
    required this.sourceUrl,
    required this.license,
    required this.mimeType,
    this.sizeBytes,
    this.expectedSha256,
  });
  final String providerId;
  final String id;
  final String title;
  final Uri downloadUrl;
  final Uri sourceUrl;
  final OnlineLicense license;
  final String mimeType;
  final int? sizeBytes;
  final String? expectedSha256;
  String get identity => '$providerId:$id';
  String get attribution =>
      '$title — ${license.artist}. ${license.credit} '
      '${license.name}: ${license.url}. Source: $sourceUrl';
  Map<String, dynamic> toJson() => {
    'providerId': providerId,
    'id': id,
    'title': title,
    'downloadUrl': downloadUrl.toString(),
    'sourceUrl': sourceUrl.toString(),
    'license': license.toJson(),
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'expectedSha256': expectedSha256,
  };
  factory OnlineTrack.fromJson(Map<String, dynamic> json) => OnlineTrack(
    providerId: json['providerId'] as String,
    id: json['id'] as String,
    title: json['title'] as String,
    downloadUrl: Uri.parse(json['downloadUrl'] as String),
    sourceUrl: Uri.parse(json['sourceUrl'] as String),
    license: OnlineLicense.fromJson(json['license'] as Map<String, dynamic>),
    mimeType: json['mimeType'] as String,
    sizeBytes: json['sizeBytes'] as int?,
    expectedSha256: json['expectedSha256'] as String?,
  );
}

abstract interface class OnlineAudioProvider {
  String get id;
  Set<String> get mediaHosts;
  Set<String> get sourceHosts;
  Future<List<OnlineTrack>> search(
    String query, {
    int limit = 10,
    OnlineCancellation? cancellation,
  });
}

class OnlineSettings {
  OnlineSettings({
    this.enabled = false,
    this.providerId = 'wikimedia-commons',
    int cacheBytes = 128 * 1024 * 1024,
    this.maxDownloadBytes = 20 * 1024 * 1024,
    bool excludePlayed = true,
  }) : policy = CachePolicy(
         maxBytes: cacheBytes,
         excludePlayed: excludePlayed,
       ) {
    if (providerId.isEmpty ||
        cacheBytes < 0 ||
        cacheBytes > 1024 * 1024 * 1024 ||
        maxDownloadBytes < 1 ||
        maxDownloadBytes > 64 * 1024 * 1024) {
      throw ArgumentError('Invalid online audio settings');
    }
  }
  final bool enabled;
  final String providerId;
  final CachePolicy policy;
  final int maxDownloadBytes;
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'providerId': providerId,
    'cacheBytes': policy.maxBytes,
    'excludePlayed': policy.excludePlayed,
    'maxDownloadBytes': maxDownloadBytes,
  };
  factory OnlineSettings.fromJson(Map<String, dynamic> json) => OnlineSettings(
    enabled: json['enabled'] as bool,
    providerId: json['providerId'] as String,
    cacheBytes: json['cacheBytes'] as int,
    excludePlayed: json['excludePlayed'] as bool,
    maxDownloadBytes: json['maxDownloadBytes'] as int,
  );
}

class OnlineCacheEntry {
  OnlineCacheEntry({
    required this.id,
    required this.track,
    required this.fileKey,
    required this.sha256,
    required this.sizeBytes,
    required this.lastAccess,
    this.pinned = false,
  });
  final String id;
  final OnlineTrack track;
  final String fileKey;
  final String sha256;
  final int sizeBytes;
  final DateTime lastAccess;
  final bool pinned;
  OnlineCacheEntry update({DateTime? lastAccess, bool? pinned}) =>
      OnlineCacheEntry(
        id: id,
        track: track,
        fileKey: fileKey,
        sha256: sha256,
        sizeBytes: sizeBytes,
        lastAccess: lastAccess ?? this.lastAccess,
        pinned: pinned ?? this.pinned,
      );
  Sound sound(Uri fileUri) => Sound(
    id: id,
    name: track.title,
    uri: fileUri.toString(),
    source: SoundSource.onlineCache,
    attribution: track.attribution,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'track': track.toJson(),
    'fileKey': fileKey,
    'sha256': sha256,
    'sizeBytes': sizeBytes,
    'lastAccessMs': lastAccess.millisecondsSinceEpoch,
    'pinned': pinned,
  };
  factory OnlineCacheEntry.fromJson(Map<String, dynamic> json) =>
      OnlineCacheEntry(
        id: json['id'] as String,
        track: OnlineTrack.fromJson(json['track'] as Map<String, dynamic>),
        fileKey: json['fileKey'] as String,
        sha256: json['sha256'] as String,
        sizeBytes: json['sizeBytes'] as int,
        lastAccess: DateTime.fromMillisecondsSinceEpoch(
          json['lastAccessMs'] as int,
          isUtc: true,
        ),
        pinned: json['pinned'] as bool,
      );
}

abstract interface class OnlineAudioStore {
  Future<List<OnlineCacheEntry>> list();
  Future<void> put(OnlineCacheEntry entry);
  Future<void> remove(String id);
  Future<OnlineSettings> settings();
  Future<void> saveSettings(OnlineSettings settings);
  Future<Set<String>> played();
  Future<void> markPlayed(String identity);
  Future<Set<String>> protectedIds();
  Future<void> protect(Set<String> ids);
}

abstract interface class OnlineAudioFiles {
  Future<String> stage(List<int> bytes, String extension);
  Future<void> commit(String stagedPath, String fileKey);
  Future<void> discard(String stagedPath);
  Future<List<int>?> read(String fileKey, int maxBytes);
  Uri uri(String fileKey);
  Future<void> remove(String fileKey);
}

abstract interface class OnlineAudioValidator {
  Future<void> validate(String localPath, OnlineCancellation cancellation);
}

abstract interface class ProviderCredentials {
  Future<String?> read(String providerId);
  Future<void> write(String providerId, String? key);
}
