import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/providers.dart';
import '../../../core/presentation/widgets.dart';
import '../application/application.dart';

/// Native playback continues independently of this foreground control surface.
class ActiveAlarmScreen extends ConsumerStatefulWidget {
  const ActiveAlarmScreen({super.key, required this.snapshot});
  final AlarmSnapshot snapshot;
  @override
  ConsumerState<ActiveAlarmScreen> createState() => _ActiveAlarmScreenState();
}

class _ActiveAlarmScreenState extends ConsumerState<ActiveAlarmScreen> {
  bool _busy = false;
  Future<void> _act(bool snooze) async {
    final id = widget.snapshot.activeEntry?['alarmId'];
    if (id is! String || _busy) return;
    setState(() => _busy = true);
    final service = ref.read(alarmServiceProvider);
    await performAction(
      context,
      () => snooze ? service.snooze(id) : service.dismiss(id),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.snapshot.activeEntry!;
    final snooze = entry['snoozeMinutes'];
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.wb_sunny_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 72,
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Good morning',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    clockText(now.hour, now.minute),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.displayLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    (entry['label'] as String?)?.isNotEmpty == true
                        ? entry['label'] as String
                        : 'Time for a fresh start.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 48),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _act(false),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Dismiss alarm'),
                  ),
                  if (snooze is int && snooze > 0) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _act(true),
                      icon: const Icon(Icons.snooze_rounded),
                      label: Text('Snooze $snooze minutes'),
                    ),
                  ],
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
