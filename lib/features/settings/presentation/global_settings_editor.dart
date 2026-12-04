import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/alarm_options_fields.dart';
import '../../../core/presentation/providers.dart';
import '../../../core/presentation/widgets.dart';
import '../../alarms/application/application.dart';

class GlobalSettingsEditor extends ConsumerStatefulWidget {
  const GlobalSettingsEditor({super.key, required this.snapshot});
  final AlarmSnapshot snapshot;
  @override
  ConsumerState<GlobalSettingsEditor> createState() =>
      _GlobalSettingsEditorState();
}

class _GlobalSettingsEditorState extends ConsumerState<GlobalSettingsEditor> {
  final _form = GlobalKey<FormState>();
  late final AlarmOptionsDraft _draft;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _draft = AlarmOptionsDraft.fromSettings(widget.snapshot.settings);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final saved = await performAction(
      context,
      () => ref
          .read(alarmServiceProvider)
          .updateGlobalSettings(_draft.toSettings()),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Default alarm settings')),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.check),
          label: const Text('Save defaults'),
        ),
      ),
    ),
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          const NoticeCard(
            message: 'These defaults apply to every alarm that uses global settings. Each alarm can override them individually.',
          ),
          AlarmOptionsFields(draft: _draft, snapshot: widget.snapshot),
        ],
      ),
    ),
  );
}
