import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/providers.dart';
import '../../../core/presentation/routes.dart';
import '../../../core/presentation/widgets.dart';
import '../application/application.dart';
import '../domain/alarm.dart';

String recurrenceText(AlarmRecurrence recurrence) {
  if (recurrence.oneShotDate != null) {
    return 'Once · ${dateText(recurrence.oneShotDate!)}';
  }
  if (recurrence.weekdays.length == 7) return 'Every day';
  if (recurrence.weekdays.length == 5 &&
      recurrence.weekdays.containsAll([1, 2, 3, 4, 5])) {
    return 'Weekdays';
  }
  final days = recurrence.weekdays.toList()..sort();
  return days
      .map(
        (d) => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d - 1],
      )
      .join(' · ');
}

class AlarmsPage extends ConsumerWidget {
  const AlarmsPage({
    super.key,
    required this.snapshot,
    required this.openSettings,
  });
  final AlarmSnapshot snapshot;
  final VoidCallback openSettings;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(alarmServiceProvider);
    final native = snapshot.nativeStatus;
    final needsPermission =
        native['exactAlarms'] == false ||
        (native['notificationsEnabled'] ?? native['notifications']) == false ||
        native['authorized'] == false;
    final alarms = [...snapshot.alarms]
      ..sort(
        (a, b) => (a.recurrence.hour * 60 + a.recurrence.minute).compareTo(
          b.recurrence.hour * 60 + b.recurrence.minute,
        ),
      );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Alarm list',
      child: RefreshIndicator(
        onRefresh: () async {
          await performAction(context, service.refresh);
        },
        child: PageBody(
          children: [
            if (needsPermission)
              NoticeCard(
                icon: Icons.warning_amber_rounded,
                message: 'Alarm permissions needed',
                action: TextButton(
                  onPressed: openSettings,
                  child: const Text('Review permissions'),
                ),
              )
            else if (snapshot.schedulingPending)
              NoticeCard(
                icon: Icons.warning_amber_rounded,
                message: 'Alarms may not ring',
                action: TextButton(
                  onPressed: () => performAction(context, service.refresh),
                  child: const Text('Retry'),
                ),
              )
            else if (snapshot.lastError != null)
              NoticeCard(
                message: snapshot.lastError!.toLowerCase().contains('timezone')
                    ? 'Check alarm times · ${snapshot.timeZone}'
                    : 'Couldn’t check alarms',
                action: TextButton(
                  onPressed: () => performAction(context, service.refresh),
                  child: const Text('Retry'),
                ),
              ),
            if (alarms.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: Column(
                  children: [
                    Icon(Icons.alarm_outlined, size: 48),
                    SizedBox(height: 16),
                    Text('No alarms'),
                  ],
                ),
              ),
            for (final alarm in alarms)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.alarmEditor,
                              arguments: alarm,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    clockText(
                                      alarm.recurrence.hour,
                                      alarm.recurrence.minute,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .displaySmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w400,
                                          color: alarm.enabled
                                              ? Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                              : Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    children: [
                                      Text(recurrenceText(alarm.recurrence)),
                                      if (alarm.label.isNotEmpty)
                                        Text(alarm.label),
                                    ],
                                  ),
                                  if (alarm.recurrence.timeZone != 'local' &&
                                      alarm.recurrence.timeZone != 'system')
                                    Text(
                                      alarm.recurrence.timeZone,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _AlarmSwitch(key: ValueKey(alarm.id), alarm: alarm),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AlarmSwitch extends ConsumerStatefulWidget {
  const _AlarmSwitch({super.key, required this.alarm});
  final Alarm alarm;
  @override
  ConsumerState<_AlarmSwitch> createState() => _AlarmSwitchState();
}

class _AlarmSwitchState extends ConsumerState<_AlarmSwitch> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Enable ${widget.alarm.label.isEmpty ? 'alarm' : widget.alarm.label} at ${clockText(widget.alarm.recurrence.hour, widget.alarm.recurrence.minute)}',
    child: Switch.adaptive(
      value: widget.alarm.enabled,
      onChanged: _busy
          ? null
          : (enabled) async {
              setState(() => _busy = true);
              await performAction(
                context,
                () => ref
                    .read(alarmServiceProvider)
                    .setAlarmEnabled(widget.alarm.id, enabled),
              );
              if (mounted) setState(() => _busy = false);
            },
    ),
  );
}
