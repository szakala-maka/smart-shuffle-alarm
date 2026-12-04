import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/providers.dart';
import '../../../core/presentation/widgets.dart';
import '../../alarms/application/application.dart';
import '../data/sound_preview_service.dart';
import '../domain/sound.dart';
import 'collection_editor.dart';
import 'sound_weight_dialog.dart';

class SoundsPage extends ConsumerStatefulWidget {
  const SoundsPage({super.key, required this.snapshot, this.openOnlineAudio});
  final AlarmSnapshot snapshot;
  final VoidCallback? openOnlineAudio;
  @override
  ConsumerState<SoundsPage> createState() => _SoundsPageState();
}

class _SoundsPageState extends ConsumerState<SoundsPage> {
  bool _importing = false;
  String? _playing;
  SoundPreviewService? _preview;
  int _previewGeneration = 0;

  @override
  void dispose() {
    _previewGeneration++;
    final preview = _preview;
    if (preview != null) unawaited(preview.stop());
    super.dispose();
  }

  Future<void> _play(Sound sound) async {
    final generation = ++_previewGeneration;
    final preview = ref.read(soundPreviewProvider);
    _preview = preview;
    if (_playing == sound.id) {
      setState(() => _playing = null);
      await performAction(context, preview.stop);
      return;
    }
    setState(() => _playing = sound.id);
    await performAction(context, () => preview.play(sound));
    if (mounted && generation == _previewGeneration) {
      setState(() => _playing = null);
    }
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    final importer = ref.read(soundImporterProvider);
    final service = ref.read(alarmServiceProvider);
    await performAction(context, () async {
      final sound = await importer.importSound();
      if (sound != null) await service.saveSound(sound);
    });
    if (mounted) setState(() => _importing = false);
  }

  Future<void> _weight(Sound sound) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => SoundWeightDialog(sound: sound),
    );
    if (value != null && mounted) {
      await performAction(
        context,
        () => ref.read(alarmServiceProvider).updateSoundWeight(sound.id, value),
      );
    }
  }

  Future<void> _remove(Sound sound) async {
    final confirmed = await confirmRemoval(
      context,
      title: 'Remove sound?',
      message:
          'Remove “${sound.name}” from your library? Alarms that need it will use their fallback. Your original file is untouched.',
    );
    if (!confirmed || !mounted) return;
    await performAction(
      context,
      () => ref.read(alarmServiceProvider).deleteSound(sound.id),
    );
  }

  void _editCollection([SoundCollection? collection]) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          CollectionEditor(snapshot: widget.snapshot, collection: collection),
    ),
  );

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const SectionHeading(
        'Sounds to start your day',
        subtitle: 'Build a library that feels like you.',
      ),
      NoticeCard(
        icon: Icons.offline_bolt_outlined,
        message: 'Your alarms play from local audio. Imported files are copied and checked before they join your library.',
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton.icon(
            onPressed: _importing ? null : _import,
            icon: _importing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.file_upload_outlined),
            label: Text(_importing ? 'Checking audio…' : 'Import sound'),
          ),
          if (widget.openOnlineAudio != null)
            OutlinedButton.icon(
              onPressed: widget.openOnlineAudio,
              icon: const Icon(Icons.public),
              label: const Text('Discover sounds'),
            ),
        ],
      ),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('MP3, WAV, M4A or AAC · up to 50 MB'),
      ),
      SectionHeading(
        'Collections',
        subtitle: 'Group sounds for a particular alarm.',
        trailing: IconButton(
          tooltip: 'Create collection',
          onPressed: () => _editCollection(),
          icon: const Icon(Icons.create_new_folder_outlined),
        ),
      ),
      if (widget.snapshot.collections.isEmpty)
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: const Icon(Icons.queue_music_rounded),
            title: const Text('A collection for every mood'),
            subtitle: const Text(
              'Create your first collection and add your favorite sounds.',
            ),
            onTap: () => _editCollection(),
          ),
        ),
      for (final collection in widget.snapshot.collections)
        Card(
          child: ListTile(
            leading: const Icon(Icons.library_music_outlined),
            title: Text(collection.name),
            subtitle: Text('${collection.soundIds.length} sounds'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editCollection(collection),
          ),
        ),
      const SectionHeading(
        'Your sound library',
        subtitle: 'Tap play to preview. Adjust weights in the menu.',
      ),
      if (widget.snapshot.sounds.isEmpty)
        const EmptyState(
          icon: Icons.music_note_outlined,
          title: 'Add your first sound',
          message: 'Import audio from your device. A bundled fallback remains available for alarms.',
        ),
      for (final sound in widget.snapshot.sounds)
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.only(
              left: 8,
              right: 4,
              top: 8,
              bottom: 8,
            ),
            leading: IconButton.filledTonal(
              tooltip: _playing == sound.id
                  ? 'Stop ${sound.name}'
                  : 'Preview ${sound.name}',
              onPressed: sound.available ? () => _play(sound) : null,
              icon: Icon(
                _playing == sound.id
                    ? Icons.stop_rounded
                    : Icons.play_arrow_rounded,
              ),
            ),
            title: Text(sound.name),
            subtitle: Text(
              '${sound.available ? _sourceLabel(sound.source) : 'Unavailable · fallback will play'} · weight ${sound.weight.toStringAsFixed(1)}${sound.attribution == null ? '' : '\n${sound.attribution}'}',
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Options for ${sound.name}',
              onSelected: (action) =>
                  action == 'weight' ? _weight(sound) : _remove(sound),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'weight',
                  child: Text('Edit weight'),
                ),
                if (sound.source != SoundSource.bundled)
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove sound'),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

String _sourceLabel(SoundSource source) => switch (source) {
  SoundSource.bundled => 'Bundled',
  SoundSource.imported => 'Imported',
  SoundSource.deviceLibrary => 'Device library',
  SoundSource.onlineCache => 'Downloaded',
};
