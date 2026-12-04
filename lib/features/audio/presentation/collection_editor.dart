import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/providers.dart';
import '../../../core/presentation/widgets.dart';
import '../../alarms/application/application.dart';
import '../domain/sound.dart';

class CollectionEditor extends ConsumerStatefulWidget {
  const CollectionEditor({super.key, required this.snapshot, this.collection});
  final AlarmSnapshot snapshot;
  final SoundCollection? collection;
  @override
  ConsumerState<CollectionEditor> createState() => _CollectionEditorState();
}

class _CollectionEditorState extends ConsumerState<CollectionEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final Set<String> _sounds;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.collection?.name ?? '');
    _sounds = {...?widget.collection?.soundIds};
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final saved = await performAction(
      context,
      () => ref
          .read(alarmServiceProvider)
          .saveCollection(
            SoundCollection(
              id: widget.collection?.id ?? newEntityId('collection'),
              name: _name.text.trim(),
              soundIds: _sounds,
            ),
          ),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmRemoval(
      context,
      title: 'Delete collection?',
      message: 'Your audio files will stay in the library. Alarms assigned to this collection will use the fallback sound until you choose another source.',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final deleted = await performAction(
      context,
      () => ref
          .read(alarmServiceProvider)
          .deleteCollection(widget.collection!.id),
    );
    if (!mounted) return;
    if (deleted) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.collection == null ? 'New collection' : 'Edit collection',
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.check),
          label: const Text('Save collection'),
        ),
      ),
    ),
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          const SizedBox(height: 12),
          TextFormField(
            controller: _name,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Collection name',
              hintText: 'Slow mornings',
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Give your collection a name'
                : null,
          ),
          const SectionHeading(
            'Choose sounds',
            subtitle: 'An empty collection uses the bundled fallback.',
          ),
          for (final sound in widget.snapshot.sounds)
            CheckboxListTile(
              title: Text(sound.name),
              subtitle: sound.available ? null : const Text('Unavailable'),
              value: _sounds.contains(sound.id),
              onChanged: _busy
                  ? null
                  : (selected) => setState(() {
                      selected!
                          ? _sounds.add(sound.id)
                          : _sounds.remove(sound.id);
                    }),
            ),
          if (_sounds.any(
            (id) => !widget.snapshot.sounds.any((s) => s.id == id),
          ))
            const NoticeCard(
              message: 'This collection includes removed sounds. They will be skipped when an alarm is planned.',
            ),
          if (widget.collection != null) ...[
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete collection'),
            ),
          ],
        ],
      ),
    ),
  );
}
