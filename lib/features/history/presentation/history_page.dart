import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/widgets.dart';
import '../../alarms/application/application.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.snapshot});
  final AlarmSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final records = [
      for (final entry in snapshot.history.entries)
        for (final record in entry.value.records)
          (alarmId: entry.key, record: record),
    ]..sort((a, b) => b.record.at.compareTo(a.record.at));
    final alarms = {for (final alarm in snapshot.alarms) alarm.id: alarm.label};
    final sounds = {for (final sound in snapshot.sounds) sound.id: sound.name};
    return PageBody(
      children: [
        const SectionHeading(
          'Your morning soundtrack',
          subtitle: 'A record of sounds that actually played.',
        ),
        if (snapshot.nativeStatus['platform'] == 'ios')
          const NoticeCard(
            message: 'iOS may not report every delivered alarm. This history only includes playback confirmed by the device.',
          ),
        if (records.isEmpty)
          const EmptyState(
            icon: Icons.history_rounded,
            title: 'A fresh start',
            message: 'When an alarm plays, its sound will appear here. Scheduled sounds don’t count as plays.',
          ),
        for (final entry in records)
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.music_note_rounded),
              ),
              title: Text(
                sounds[entry.record.soundId] ??
                    (entry.record.soundId == 'bundled-fallback'
                        ? 'Fallback alarm'
                        : 'Removed sound'),
              ),
              subtitle: Text(
                '${alarms.containsKey(entry.alarmId)
                    ? alarms[entry.alarmId]!.isEmpty
                          ? 'Alarm'
                          : alarms[entry.alarmId]
                    : 'Deleted alarm'}\n${dateText(entry.record.at.toLocal())} · ${clockText(entry.record.at.toLocal().hour, entry.record.at.toLocal().minute)}',
              ),
              isThreeLine: true,
            ),
          ),
      ],
    );
  }
}
