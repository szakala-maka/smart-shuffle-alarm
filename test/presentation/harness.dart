import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/core/platform/alarm_platform.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';

class PresentationPlatform implements AlarmPlatform {
  List<Json> entries = [];
  List<Json> definitions = [];
  List<Json> queuedEvents = [];
  Json? active;
  final List<String> settingsOpened = [];
  final List<String> dismissed = [];
  final List<String> snoozed = [];
  bool failSchedule = false;
  bool exactAlarms = true;
  int statusCalls = 0;
  int permissionsRequested = 0;

  @override
  Future<Json> status() async {
    statusCalls++;
    return {
      'platform': 'android',
      'exactAlarms': exactAlarms,
      'notificationsEnabled': true,
      'fullScreenIntent': true,
      'batteryOptimizationExempt': false,
      'supportsExactShuffleFrequencies': true,
      'pendingEntries': entries,
      'activeEntry': active,
    };
  }

  @override
  Future<Json> schedule({
    required List<Json> entries,
    required List<Json> alarms,
  }) async {
    if (failSchedule) throw StateError('Test schedule failure');
    this.entries = entries;
    definitions = alarms;
    return status();
  }

  @override
  Future<List<Json>> events() async => [...queuedEvents];
  @override
  Future<void> acknowledge(List<String> ids) async {
    queuedEvents.removeWhere((event) => ids.contains(event['id']));
  }

  @override
  Future<void> dismiss(String alarmId) async {
    dismissed.add(alarmId);
    active = null;
  }

  @override
  Future<void> snooze(String alarmId) async {
    snoozed.add(alarmId);
    active = null;
  }

  @override
  Future<Json> requestPermissions() async {
    permissionsRequested++;
    return status();
  }

  @override
  Future<void> openSettings(String method) async {
    settingsOpened.add(method);
  }
}

class PresentationHarness {
  PresentationHarness._(this.database, this.platform, this.service);
  final AlarmDatabase database;
  final PresentationPlatform platform;
  final AlarmService service;
  static Future<PresentationHarness> create() async {
    final database = AlarmDatabase(NativeDatabase.memory());
    final platform = PresentationPlatform();
    final service = AlarmService(
      repository: AlarmRepository(database),
      platform: platform,
      clock: () => DateTime.utc(2030, 1, 1, 6),
      detectTimeZone: () async => 'UTC',
      random: Random(19),
    );
    await service.initialize();
    return PresentationHarness._(database, platform, service);
  }

  Future<void> dispose() async {
    await service.dispose();
    await database.close();
  }
}

/// SQLite futures need real event-loop turns, independently of fake frame time.
Future<void> settleApp(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  await tester.pumpAndSettle();
}
