import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/providers.dart';
import '../../../core/presentation/routes.dart';
import '../../../core/presentation/widgets.dart';
import '../../alarms/application/application.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key, required this.snapshot});
  final AlarmSnapshot snapshot;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(alarmServiceProvider);
    final native = snapshot.nativeStatus;
    final android = native['platform'] == 'android';
    final ios = native['platform'] == 'ios';
    Future<void> open(String method) async {
      await performAction(context, () => service.platform.openSettings(method));
    }

    return PageBody(
      children: [
        const SectionHeading('Make it yours'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String>(
              key: ValueKey('theme-${snapshot.theme}'),
              initialValue: snapshot.theme,
              decoration: const InputDecoration(
                labelText: 'Appearance',
                prefixIcon: Icon(Icons.palette_outlined),
              ),
              items: const [
                DropdownMenuItem(value: 'system', child: Text('Follow system')),
                DropdownMenuItem(value: 'light', child: Text('Light')),
                DropdownMenuItem(value: 'dark', child: Text('Dark')),
              ],
              onChanged: (value) {
                if (value != null) {
                  performAction(context, () => service.setTheme(value));
                }
              },
            ),
          ),
        ),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 12,
            ),
            leading: const Icon(Icons.tune_rounded),
            title: const Text('Default alarm settings'),
            subtitle: Text(
              'Snooze ${snapshot.settings.snoozeEnabled ? '${snapshot.settings.snoozeMinutes} min' : 'off'} · vibration ${snapshot.settings.vibration ? 'on' : 'off'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, AppRoutes.globalSettings),
          ),
        ),
        const SectionHeading(
          'Ready when you need it',
          subtitle: 'Check the device settings that help alarms reach you.',
        ),
        if (android) ...[
          _PermissionTile(
            title: 'Exact alarms',
            enabled: native['exactAlarms'] as bool?,
            description: 'Allows the device to wake at the time you choose.',
            onTap: () => open('openExactAlarmSettings'),
          ),
          _PermissionTile(
            title: 'Notifications',
            enabled:
                (native['notificationsEnabled'] ?? native['notifications'])
                    as bool?,
            description: 'Shows your alarm and snooze / dismiss controls.',
            onTap: () => open('openNotificationSettings'),
          ),
          _PermissionTile(
            title: 'Full-screen alarms',
            enabled: native['fullScreenIntent'] as bool?,
            description: 'Allows the alarm to appear over the lock screen.',
            onTap: () => open('openFullScreenSettings'),
          ),
          _PermissionTile(
            title: 'Battery optimization',
            enabled: native['batteryOptimizationExempt'] as bool?,
            description: 'For fewer interruptions, allow unrestricted battery use for this app.',
            onTap: () => open('openBatterySettings'),
          ),
          NoticeCard(
            message: native['directBootSupported'] == true
                ? 'After a restart, alarms can use a fallback sound before your first unlock. Unlock once to restore imported sounds. Force-stopping the app in Android settings prevents alarms until you open it again.'
                : 'After restarting your phone, unlock it once. Force-stopping the app in Android settings prevents alarms until you open it again.',
          ),
          if (native['supportsExactShuffleFrequencies'] == false)
            const NoticeCard(
              message: 'Sounds are prepared ahead of time. Open the app regularly to renew your sound choices; the device may repeat the last prepared sound beyond that schedule.',
            ),
        ],
        if (ios) ...[
          _PermissionTile(
            title: native['backend'] == 'alarmKit'
                ? 'Alarm authorization'
                : 'Notification authorization',
            enabled: native['authorized'] as bool?,
            description: native['backend'] == 'alarmKit'
                ? 'Uses the iPhone system alarm experience.'
                : 'Allows scheduled wake-up notifications.',
            onTap: () => open('openNotificationSettings'),
          ),
          _PermissionTile(
            title: 'Notification sounds',
            enabled: native['soundEnabled'] as bool?,
            description: 'Manage audible notifications in iPhone settings.',
            onTap: () => open('openNotificationSettings'),
          ),
          NoticeCard(
            message: native['bypassesSilent'] == true
                ? 'System alarms can sound through Silent mode and Focus. Custom snooze actions may need the first unlock after a restart.'
                : 'This iPhone uses notification alarms. Silent mode and Focus can silence them. Notification audio is limited to about 30 seconds; Clock-app behavior is not available.',
          ),
          const NoticeCard(
            message: 'iOS schedules a limited number of alarms ahead of time. Open the app regularly to renew them. Vibration follows system settings, and some shuffle changes require reopening the app.',
          ),
          if (native['horizonExhausted'] == true &&
              snapshot.alarms.any((alarm) => alarm.enabled))
            NoticeCard(
              icon: Icons.warning_amber_rounded,
              message: 'No future alarms are confirmed by iOS. Refresh your schedule and check authorization.',
              action: TextButton(
                onPressed: () => performAction(context, service.refresh),
                child: const Text('Refresh schedule'),
              ),
            ),
        ],
        if (!android && !ios)
          const NoticeCard(
            message: 'Alarm scheduling is available on Android and iOS. This device has not reported its alarm capabilities.',
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: () =>
                  performAction(context, service.requestPermissions),
              icon: const Icon(Icons.shield_outlined),
              label: const Text('Request permissions'),
            ),
            OutlinedButton.icon(
              onPressed: () => performAction(context, service.refresh),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh status'),
            ),
          ],
        ),
        const SectionHeading('Time & privacy'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.public),
          title: const Text('Device time zone'),
          subtitle: Text(snapshot.timeZone),
        ),
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.privacy_tip_outlined),
          title: Text('A quieter kind of app'),
          subtitle: Text(
            'No analytics or telemetry. Alarms, imported sounds, and playback history stay on this device.',
          ),
        ),
      ],
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.enabled,
    required this.description,
    required this.onTap,
  });
  final String title;
  final bool? enabled;
  final String description;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: Icon(
        enabled == true
            ? Icons.check_circle_outline
            : enabled == false
            ? Icons.warning_amber_rounded
            : Icons.help_outline,
        color: enabled == true ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(title),
      subtitle: Text(
        '${enabled == true
            ? 'Allowed'
            : enabled == false
            ? 'Needs attention'
            : 'Status unavailable'} · $description',
      ),
      trailing: const Icon(Icons.open_in_new, size: 20),
      onTap: onTap,
    ),
  );
}
