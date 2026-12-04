import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

OnlineTrack track({
  String id = '1',
  int? size = 4,
  String? digest,
  String licenseName = 'CC BY 4.0',
  String? licenseUrl,
  String? url,
}) => OnlineTrack(
  providerId: 'wikimedia-commons',
  id: id,
  title: 'Bird $id',
  downloadUrl: Uri.parse(
    url ?? 'https://upload.wikimedia.org/wikipedia/commons/b/b1/bird$id.ogg',
  ),
  sourceUrl: Uri.parse('https://commons.wikimedia.org/wiki/File:Bird$id.ogg'),
  license: OnlineLicense(
    name: licenseName,
    url: Uri.parse(
      licenseUrl ?? 'https://creativecommons.org/licenses/by/4.0/',
    ),
    artist: 'Audio author',
    credit: 'Field recording',
  ),
  mimeType: 'audio/ogg',
  sizeBytes: size,
  expectedSha256: digest,
);

class TestProvider implements OnlineAudioProvider {
  List<OnlineTrack> results = [];
  int searches = 0;
  @override
  String get id => 'wikimedia-commons';
  @override
  Set<String> get mediaHosts => const {'upload.wikimedia.org'};
  @override
  Set<String> get sourceHosts => const {'commons.wikimedia.org'};
  @override
  Future<List<OnlineTrack>> search(
    String query, {
    int limit = 10,
    OnlineCancellation? cancellation,
  }) async {
    searches++;
    cancellation?.check();
    return results.take(limit).toList();
  }
}

class MemoryStore implements OnlineAudioStore {
  final entries = <String, OnlineCacheEntry>{};
  final history = <String>{};
  final protected = <String>{};
  var currentSettings = OnlineSettings(enabled: true);
  bool failPut = false;
  @override
  Future<List<OnlineCacheEntry>> list() async => entries.values.toList();
  @override
  Future<void> put(OnlineCacheEntry entry) async {
    if (failPut) throw StateError('database unavailable');
    entries[entry.id] = entry;
  }

  @override
  Future<void> remove(String id) async {
    entries.remove(id);
  }

  @override
  Future<OnlineSettings> settings() async => currentSettings;
  @override
  Future<void> saveSettings(OnlineSettings settings) async {
    currentSettings = settings;
  }

  @override
  Future<Set<String>> played() async => Set.of(history);
  @override
  Future<void> markPlayed(String identity) async {
    history.add(identity);
  }

  @override
  Future<Set<String>> protectedIds() async => Set.of(protected);
  @override
  Future<void> protect(Set<String> ids) async {
    protected
      ..clear()
      ..addAll(ids);
  }
}

class MemoryFiles implements OnlineAudioFiles {
  final staged = <String, List<int>>{};
  final saved = <String, List<int>>{};
  bool failCommit = false;
  int stages = 0;
  @override
  Future<String> stage(List<int> bytes, String extension) async {
    final path = 'staged-${stages++}.$extension';
    staged[path] = List.of(bytes);
    return path;
  }

  @override
  Future<void> commit(String stagedPath, String fileKey) async {
    if (failCommit) throw const OnlineAudioException('commit_failed');
    saved[fileKey] = List.of(staged[stagedPath]!);
    staged.remove(stagedPath);
  }

  @override
  Future<void> discard(String stagedPath) async {
    staged.remove(stagedPath);
  }

  @override
  Future<List<int>?> read(String fileKey, int maxBytes) async {
    final bytes = saved[fileKey];
    if (bytes != null && bytes.length > maxBytes) {
      throw const OnlineAudioException('size_limit');
    }
    return bytes;
  }

  @override
  Uri uri(String fileKey) => Uri.file('/application-support/$fileKey');
  @override
  Future<void> remove(String fileKey) async {
    saved.remove(fileKey);
  }
}

class TestValidator implements OnlineAudioValidator {
  int validations = 0;
  bool reject = false;
  Completer<void>? gate;
  @override
  Future<void> validate(
    String localPath,
    OnlineCancellation cancellation,
  ) async {
    validations++;
    if (gate != null) await cancellation.bind(gate!.future);
    cancellation.check();
    if (reject) throw const OnlineAudioException('decode_failed');
  }
}

class Harness {
  Harness({http.Client? client, MemoryStore? store})
    : store = store ?? MemoryStore() {
    transport = OnlineHttp(
      client:
          client ??
          MockClient((_) async {
            requests++;
            return http.Response.bytes(
              [1, 2, 3, 4],
              200,
              headers: {'content-type': 'audio/ogg'},
            );
          }),
      userAgent: 'OnlineUnitTests/1.0',
      delay: (_) async {},
    );
    service = OnlineAudioService(
      providers: [provider],
      http: transport,
      files: files,
      validator: validator,
      store: this.store,
      clock: () => now,
    );
  }
  final MemoryStore store;
  final files = MemoryFiles();
  final validator = TestValidator();
  final provider = TestProvider();
  late final OnlineHttp transport;
  late final OnlineAudioService service;
  int requests = 0;
  DateTime now = DateTime.utc(2026, 12, 4);
}
