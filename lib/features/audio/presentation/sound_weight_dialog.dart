import 'package:material_ui/material_ui.dart';

import '../domain/sound.dart';

class SoundWeightDialog extends StatefulWidget {
  const SoundWeightDialog({super.key, required this.sound});
  final Sound sound;
  @override
  State<SoundWeightDialog> createState() => _SoundWeightDialogState();
}

class _SoundWeightDialogState extends State<SoundWeightDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _controller;
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.sound.weight}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Weight · ${widget.sound.name}'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Higher weights are picked more often in Weighted and Smart shuffle. Zero excludes this sound from those modes.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Weight'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) {
              final n = double.tryParse(value ?? '');
              return n == null || !n.isFinite || n < 0
                  ? 'Enter a finite number of 0 or more'
                  : null;
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, double.parse(_controller.text));
          }
        },
        child: const Text('Save weight'),
      ),
    ],
  );
}
