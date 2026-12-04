import 'dart:async';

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
    return RefreshIndicator(
      onRefresh: () async {
        await performAction(context, service.refresh);
      },
      child: PageBody(
        children: [
          const SectionHeading(
            'Make room for a good morning.',
            subtitle: 'Your rhythm. A different sound.',
          ),
          NextAlarmCard(snapshot: snapshot),
          if (snapshot.schedulingPending)
            NoticeCard(
              icon: Icons.warning_amber_rounded,
              message: 'Your changes are saved, but the device hasn’t confirmed the schedule. These alarms may not ring until this is resolved.',
              action: TextButton(
                onPressed: () => performAction(context, service.refresh),
                child: const Text('Retry scheduling'),
              ),
            ),
          if (needsPermission)
            NoticeCard(
              message: 'Allow alarm and notification permissions so your wake-up can reach you.',
              action: TextButton(
                onPressed: openSettings,
                child: const Text('Review permissions'),
              ),
            ),
          if (snapshot.lastError != null && !snapshot.schedulingPending)
            NoticeCard(
              message: snapshot.lastError!.toLowerCase().contains('timezone')
                  ? 'We couldn’t read the device time zone. Using ${snapshot.timeZone}; check your wake-up times.'
                  : 'We couldn’t finish checking the device schedule. Refresh to try again.',
              action: TextButton(
                onPressed: () => performAction(context, service.refresh),
                child: const Text('Refresh'),
              ),
            ),
          SectionHeading(
            'Your alarms',
            subtitle: alarms.isEmpty
                ? null
                : '${alarms.where((a) => a.enabled).length} enabled · ${snapshot.timeZone}',
          ),
          if (alarms.isEmpty)
            EmptyState(
              icon: Icons.alarm_add_rounded,
              title: 'Your next morning starts here',
              message: 'Set a time, choose your sounds, and let us handle the wake-up.',
              action: FilledButton.icon(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.alarmEditor),
                icon: const Icon(Icons.add),
                label: const Text('Create your first alarm'),
              ),
            ),
          for (final alarm in alarms)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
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
                                        fontWeight: FontWeight.w600,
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
                                Text(
                                  alarm.label.isEmpty ? 'Alarm' : alarm.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  recurrenceText(alarm.recurrence),
                                  style: Theme.of(context).textTheme.bodySmall,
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
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _AlarmSwitch(key: ValueKey(alarm.id), alarm: alarm),
                          PopupMenuButton<String>(
                            tooltip:
                                'Options for ${alarm.label.isEmpty ? 'alarm' : alarm.label}',
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'reselect',
                                child: Text('Shuffle next sound'),
                              ),
                            ],
                            onSelected: (_) => performAction(
                              context,
                              () => service.reselectSound(alarm.id),
                              success: 'Next sound updated for future rings.',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
            ),
        ],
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

class NextAlarmCard extends StatefulWidget {
  const NextAlarmCard({super.key, required this.snapshot});
  final AlarmSnapshot snapshot;
  @override
  State<NextAlarmCard> createState() => _NextAlarmCardState();
}

class _NextAlarmCardState extends State<NextAlarmCard> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    // Display only. Scheduling always belongs to AlarmService and native code.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final next = widget.snapshot.nextAlarmAt;
    final pending = widget.snapshot.schedulingPending;
    final difference = next?.difference(DateTime.now());
    final minutes = difference == null ? 0 : (difference.inSeconds / 60).ceil();
    final remaining = minutes <= 0
        ? 'Due now · waiting for device status'
        : '${minutes ~/ 60 > 0 ? '${minutes ~/ 60}h ' : ''}${minutes % 60}m from now';
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primary, colors.primary.withValues(alpha: .82)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: DefaultTextStyle(
        style: TextStyle(color: colors.onPrimary),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wb_twilight_rounded, color: colors.onPrimary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    pending ? 'SCHEDULE NEEDS ATTENTION' : 'NEXT WAKE-UP',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              next == null
                  ? 'Rest easy'
                  : clockText(next.toLocal().hour, next.toLocal().minute),
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                color: colors.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              next == null
                  ? 'No upcoming alarms'
                  : '${dateText(next.toLocal())} · device time',
              style: const TextStyle(fontSize: 14),
            ),
            if (next != null) ...[
              const SizedBox(height: 16),
              Text(
                pending
                    ? 'Saved time · device confirmation pending'
                    : remaining,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
