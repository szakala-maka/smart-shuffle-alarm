import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/data/alarm_database.dart';
import '../domain/online_audio.dart';

class DriftOnlineAudioStore implements OnlineAudioStore {
  DriftOnlineAudioStore(this.database);
  final AlarmDatabase database;
  @override
  Future<List<OnlineCacheEntry>> list() async =>
      (await database.list('online_cache'))
          .map(OnlineCacheEntry.fromJson)
          .toList();
  @override
  Future<void> put(OnlineCacheEntry entry) => database.transaction(() async {
    await database.put('online_cache', entry.id, entry.toJson());
  });
  @override
  Future<void> remove(String id) => database.remove('online_cache', id);
  @override
  Future<OnlineSettings> settings() async {
    final json = await database.read('online_settings', 'global');
    return json == null ? OnlineSettings() : OnlineSettings.fromJson(json);
  }

  @override
  Future<void> saveSettings(OnlineSettings settings) =>
      database.put('online_settings', 'global', settings.toJson());
  @override
  Future<Set<String>> played() async =>
      (await database.list('online_played'))
          .map((json) => json['identity'] as String)
          .toSet();
  @override
  Future<void> markPlayed(String identity) =>
      database.put('online_played', identity, {'identity': identity});
  @override
  Future<Set<String>> protectedIds() async =>
      ((await database.read('online_settings', 'protected'))?['ids']
                  as List<dynamic>? ??
              const [])
          .cast<String>()
          .toSet();
  @override
  Future<void> protect(Set<String> ids) => database.put(
    'online_settings',
    'protected',
    {'ids': ids.toList()..sort()},
  );
}

/// Same-directory staging and rename keep partial downloads out of the cache.
/// The application support directory is durable, unlike OS temporary storage.
class LocalOnlineAudioFiles implements OnlineAudioFiles {
  LocalOnlineAudioFiles(this.directory);
  final Directory directory;
  final _staged = <String>{};
  static final _keyPattern = RegExp(
    r'^online-[a-f0-9]{64}-[a-f0-9]{64}\.(mp3|wav|m4a|aac|ogg|flac)$',
  );
  static Future<LocalOnlineAudioFiles> open() async => LocalOnlineAudioFiles(
    Directory(
      p.join((await getApplicationSupportDirectory()).path, 'online-audio'),
    ),
  );

  File _file(String key) {
    if (!_keyPattern.hasMatch(key)) {
      throw const OnlineAudioException('invalid_file_key');
    }
    return File(p.join(directory.path, key));
  }

  /// Sweep only our generated names, without following links or deleting
  /// unknown files. Call under the shared cache gate with metadata, library and
  /// native pending/active references reconciled first.
  Future<void> reconcileOrphans(Set<String> referencedKeys) async {
    if (!await directory.exists()) return;
    final root = directory.absolute.path;
    await for (final entity in directory.list(followLinks: false)) {
      if (!p.isWithin(root, entity.absolute.path)) continue;
      final name = p.basename(entity.path);
      final type = await FileSystemEntity.type(entity.path, followLinks: false);
      if (type == FileSystemEntityType.file &&
          _keyPattern.hasMatch(name) &&
          !referencedKeys.contains(name)) {
        await File(entity.path).delete();
      } else if (type == FileSystemEntityType.directory &&
          RegExp(r'^\.staging-[A-Za-z0-9]+$').hasMatch(name)) {
        final staging = Directory(entity.path);
        final children = await staging.list(followLinks: false).toList();
        if (children.any((child) => _staged.contains(child.path))) continue;
        for (final child in children) {
          if (p.isWithin(staging.absolute.path, child.absolute.path) &&
              RegExp(r'^audio\.(mp3|wav|m4a|aac|ogg|flac)$')
                  .hasMatch(p.basename(child.path)) &&
              await FileSystemEntity.type(child.path, followLinks: false) ==
                  FileSystemEntityType.file) {
            await File(child.path).delete();
          }
        }
        if (await staging.list(followLinks: false).isEmpty) {
          await staging.delete();
        }
      }
    }
  }

  @override
  Future<String> stage(List<int> bytes, String extension) async {
    if (!onlineAudioExtensions.values.contains(extension)) {
      throw ArgumentError.value(extension);
    }
    await directory.create(recursive: true);
    final staging = await directory.createTemp('.staging-');
    final file = File(p.join(staging.path, 'audio.$extension'));
    try {
      await file.writeAsBytes(bytes, flush: true);
      _staged.add(file.path);
      return file.path;
    } on Object {
      await staging.delete(recursive: true);
      rethrow;
    }
  }

  @override
  Future<void> commit(String stagedPath, String fileKey) async {
    if (!_staged.contains(stagedPath)) {
      throw const OnlineAudioException('invalid_staged_file');
    }
    await File(stagedPath).rename(_file(fileKey).path);
  }

  @override
  Future<void> discard(String stagedPath) async {
    if (!_staged.remove(stagedPath)) return;
    // Only directories created and tracked by this instance can be removed.
    final staging = File(stagedPath).parent;
    if (await staging.exists()) await staging.delete(recursive: true);
  }

  @override
  Future<List<int>?> read(String fileKey, int maxBytes) async {
    final file = _file(fileKey);
    if (!await file.exists()) return null;
    final length = await file.length();
    if (length < 1 || length > maxBytes) {
      throw const OnlineAudioException('size_limit');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (builder.length + chunk.length > maxBytes) {
        throw const OnlineAudioException('size_limit');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  @override
  Uri uri(String fileKey) => _file(fileKey).absolute.uri;
  @override
  Future<void> remove(String fileKey) async {
    final file = _file(fileKey);
    if (await file.exists()) await file.delete();
  }
}

/// A separate local-only player is disposed even on timeout or cancellation.
class JustAudioOnlineValidator implements OnlineAudioValidator {
  JustAudioOnlineValidator({this.timeout = const Duration(seconds: 15)});
  final Duration timeout;
  @override
  Future<void> validate(
    String localPath,
    OnlineCancellation cancellation,
  ) async {
    cancellation.check();
    final player = AudioPlayer();
    try {
      final duration = await cancellation.bind(
        player.setFilePath(localPath).timeout(timeout),
      );
      if (duration == null || duration <= Duration.zero) {
        throw const OnlineAudioException('decode_failed');
      }
    } on OnlineCancelled {
      rethrow;
    } on Exception {
      throw const OnlineAudioException('decode_failed');
    } finally {
      await player.dispose();
    }
  }
}

/// Optional for future providers; Commons never asks for a credential.
class SecureProviderCredentials implements ProviderCredentials {
  SecureProviderCredentials(this.storage);
  final FlutterSecureStorage storage;
  String _key(String providerId) {
    if (!RegExp(r'^[a-z0-9-]{1,80}$').hasMatch(providerId)) {
      throw ArgumentError.value(providerId);
    }
    return 'online-provider-$providerId';
  }

  @override
  Future<String?> read(String providerId) =>
      storage.read(key: _key(providerId));
  @override
  Future<void> write(String providerId, String? key) => key == null
      ? storage.delete(key: _key(providerId))
      : storage.write(key: _key(providerId), value: key);
}
