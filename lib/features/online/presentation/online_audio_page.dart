import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app.dart';
import '../../alarms/application/application.dart';
import '../../audio/domain/sound.dart';
import '../online.dart';

final onlineAudioServiceProvider = FutureProvider<OnlineAudioService>((
  ref,
) async {
  final alarms = ref.watch(alarmServiceProvider);
  final client = http.Client();
  ref.onDispose(client.close);
  final transport = OnlineHttp(
    client: client,
    userAgent: 'SmartShuffleAlarm/0.1.0 (https://github.com/szakala-maka/smart-shuffle-alarm)',
  );
  final files = await LocalOnlineAudioFiles.open();
  final store = DriftOnlineAudioStore(alarms.repository.database);
  final gate = OnlineAudioGate.forScope(alarms.repository.database);
  final snapshot = await alarms.refresh();
  if (snapshot.lastError == null) {
    await gate.run(() async {
      final keep = (await store.list()).map((entry) => entry.fileKey).toSet();
      void visit(Object? value) {
        if (value is String) {
          final uri = Uri.tryParse(value);
          if (uri?.scheme == 'file') {
            final file = File.fromUri(uri!);
            if (p.isWithin(files.directory.absolute.path, file.absolute.path)) {
              keep.add(p.basename(file.path));
            }
          }
        } else if (value is Map) {
          for (final item in value.values) {
            visit(item);
          }
        } else if (value is Iterable) {
          for (final item in value) {
            visit(item);
          }
        }
      }

      visit([snapshot.nativeStatus, ...snapshot.sounds.map((s) => s.uri)]);
      await files.reconcileOrphans(keep);
    });
  }
  return OnlineAudioService(
    providers: [WikimediaCommonsProvider(transport)],
    http: transport,
    files: files,
    validator: JustAudioOnlineValidator(),
    store: store,
    operationGate: gate,
  );
}, dependencies: [alarmServiceProvider]);

class OnlineAudioPage extends ConsumerWidget {
  const OnlineAudioPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Discover sounds')),
    body: ref
        .watch(onlineAudioServiceProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Sound discovery could not open.'),
                TextButton(
                  onPressed: () => ref.invalidate(onlineAudioServiceProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (service) => _OnlineLibrary(
            service: service,
            alarms: ref.read(alarmServiceProvider),
          ),
        ),
  );
}

class _OnlineLibrary extends StatefulWidget {
  const _OnlineLibrary({required this.service, required this.alarms});
  final OnlineAudioService service;
  final AlarmService alarms;
  @override
  State<_OnlineLibrary> createState() => _OnlineLibraryState();
}

class _OnlineLibraryState extends State<_OnlineLibrary> {
  final _query = TextEditingController();
  final _cancellation = OnlineCancellation();
  OnlineSettings? _settings;
  List<OnlineCacheEntry> _cached = [];
  List<OnlineTrack> _results = [];
  bool _busy = false;
  bool _searched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_run(_reload));
  }

  @override
  void dispose() {
    _cancellation.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final settings = await widget.service.settings();
    final cached = await widget.service.list();
    if (mounted) {
      setState(() {
        _settings = settings;
        _cached = cached;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on OnlineCancelled {
      // Leaving this screen cancels its requests.
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(Object error) {
    if (error is OnlineAudioException) {
      return switch (error.code) {
        'disabled' => 'Enable online discovery to search.',
        'cache_full' || 'protected_cache_unavailable' => 'Scheduled sounds are protected. Increase the cache limit or remove unused downloads.',
        'decode_failed' =>
          'This sound cannot be played on this device. Choose another.',
        'already_played' => 'This sound has already played and is excluded.',
        'protected' || 'protected_cache' =>
          'This sound is pinned or needed by a scheduled alarm.',
        _ => 'The sound could not be downloaded. Your local alarms remain available. Try again.',
      };
    }
    return 'Sound discovery is unavailable right now. Try again.';
  }

  Future<void> _configure({
    bool? enabled,
    bool? excludePlayed,
    int? cacheBytes,
  }) async {
    final old = _settings!;
    await widget.service.saveSettings(
      OnlineSettings(
        enabled: enabled ?? old.enabled,
        providerId: old.providerId,
        cacheBytes: cacheBytes ?? old.policy.maxBytes,
        maxDownloadBytes: old.maxDownloadBytes,
        excludePlayed: excludePlayed ?? old.policy.excludePlayed,
      ),
    );
    await widget.alarms.refresh();
    await _reload();
  }

  Future<void> _search() async {
    if (_query.text.trim().isEmpty) return;
    final results = await widget.service.search(
      _query.text.trim(),
      cancellation: _cancellation,
    );
    if (mounted) {
      setState(() {
        _results = results;
        _searched = true;
      });
    }
  }

  Future<void> _download(OnlineTrack track) async {
    final entry = await widget.service.download(
      track,
      cancellation: _cancellation,
    );
    final sound = await widget.service.resolveCachedOrFallback(
      entry.id,
      fallback: bundledFallback,
    );
    if (sound.id != entry.id) throw const OnlineAudioException('decode_failed');
    final snapshot = await widget.alarms.saveSound(sound);
    final collection = snapshot.collections
        .where((c) => c.id == 'online-finds')
        .firstOrNull;
    await widget.alarms.saveCollection(
      SoundCollection(
        id: 'online-finds',
        name: collection?.name ?? 'Online finds',
        soundIds: {...?collection?.soundIds, sound.id},
      ),
    );
    await _reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Saved to Online finds. Choose this collection in an alarm.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    if (settings == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(
                    onPressed: () => unawaited(_run(_reload)),
                    child: const Text('Retry'),
                  ),
                ],
              ),
      );
    }
    final totalBytes = _cached.fold(
      0,
      (total, entry) => total + entry.sizeBytes,
    );
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'A new sound for a new morning',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Find openly licensed audio from Wikimedia Commons. Searches connect to Commons only when enabled. Sounds download before use; your alarms ring offline.',
        ),
        SwitchListTile(
          title: const Text('Enable online discovery'),
          value: settings.enabled,
          onChanged: _busy
              ? null
              : (value) => unawaited(_run(() => _configure(enabled: value))),
        ),
        SwitchListTile(
          title: const Text('Exclude sounds already played'),
          value: settings.policy.excludePlayed,
          onChanged: _busy
              ? null
              : (value) =>
                    unawaited(_run(() => _configure(excludePlayed: value))),
        ),
        DropdownButtonFormField<int>(
          initialValue: settings.policy.maxBytes,
          decoration: const InputDecoration(labelText: 'Cache limit'),
          items:
              {
                    settings.policy.maxBytes,
                    ...[16, 32, 64, 128, 256].map((n) => n * 1024 * 1024),
                  }
                  .map(
                    (bytes) => DropdownMenuItem(
                      value: bytes,
                      child: Text('${bytes ~/ (1024 * 1024)} MB'),
                    ),
                  )
                  .toList(),
          onChanged: _busy
              ? null
              : (value) {
                  if (value != null) {
                    unawaited(_run(() => _configure(cacheBytes: value)));
                  }
                },
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _query,
          maxLength: 200,
          enabled: settings.enabled && !_busy,
          decoration: const InputDecoration(
            labelText: 'Search sounds',
            hintText: 'Birdsong, bells, piano…',
            prefixIcon: Icon(Icons.search),
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => unawaited(_run(_search)),
        ),
        FilledButton.icon(
          onPressed: !settings.enabled || _busy
              ? null
              : () => unawaited(_run(_search)),
          icon: const Icon(Icons.travel_explore),
          label: const Text('Search Commons'),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_searched && _results.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'No compatible, permissively licensed sounds found. Try a different search.',
            ),
          ),
        for (final track in _results)
          Card(
            child: ExpansionTile(
              title: Text(track.title),
              subtitle: Text('${track.license.artist} · ${track.license.name}'),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                SelectableText(track.attribution),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: _busy
                      ? null
                      : () => unawaited(_run(() => _download(track))),
                  icon: const Icon(Icons.download),
                  label: const Text('Download for alarms'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        Text(
          'Saved offline · ${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const Text(
          'Scheduled and pinned files are protected from removal. Downloads also appear in your sound library.',
        ),
        for (final entry in _cached)
          Card(
            child: ExpansionTile(
              title: Text(entry.track.title),
              subtitle: Text(entry.track.license.name),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                SelectableText(entry.track.attribution),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => unawaited(
                              _run(() async {
                                await widget.service.pin(
                                  entry.id,
                                  !entry.pinned,
                                );
                                await _reload();
                              }),
                            ),
                      icon: Icon(
                        entry.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                      ),
                      label: Text(entry.pinned ? 'Unpin' : 'Keep downloaded'),
                    ),
                    TextButton.icon(
                      onPressed: _busy || entry.pinned
                          ? null
                          : () => unawaited(
                              _run(() async {
                                await widget.service.remove(entry.id);
                                await widget.alarms.deleteSound(entry.id);
                                await _reload();
                              }),
                            ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove download'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_cached.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('No downloaded sounds yet.'),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
