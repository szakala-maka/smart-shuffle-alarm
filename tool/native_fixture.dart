import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:smart_shuffle_alarm/features/alarms/domain/domain.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/domain.dart';
import 'package:timezone/data/latest.dart' as tzdata;

/// A real Dart-produced selection program for native process-death acceptance.
/// The host adjusts the trigger instant after CLI startup so it has a full lead.
void main() {
  tzdata.initializeTimeZones();
  final now = DateTime.now().toUtc();
  final future = now.add(const Duration(minutes: 10));
  final sounds = [
    for (final name in ['gentle', 'bright', 'pulse'])
      Sound(
        id: 'bundled-$name',
        name: name,
        uri: 'asset:///sounds/$name.wav',
        source: SoundSource.bundled,
      ),
  ];
  final alarm = Alarm(
    id: 'qa-alarm',
    label: 'Native acceptance',
    recurrence: AlarmRecurrence(
      hour: future.hour,
      minute: future.minute,
      timeZone: 'UTC',
      weekdays: [],
      oneShotDate: future,
    ),
  );
  final settings = AlarmSettings(
    snoozeMinutes: 1,
    vibration: false,
    soundIds: sounds.map((s) => s.id),
    shuffle: ShuffleConfig(mode: ShuffleMode.sequential),
  );
  final plan =
      AlarmPlanner(
        engine: ShuffleEngine(random: Random(17), clock: () => now),
        clock: () => now,
      ).plan(
        alarm: alarm,
        settings: settings,
        sounds: sounds,
        programChoiceCount: 16,
      );
  stdout.write(
    jsonEncode({
      'entries': plan.entries.map((entry) => entry.toJson()).toList(),
      'alarms': [
        {...alarm.toJson(), 'selectionProgram': plan.selectionProgram},
      ],
    }),
  );
}
