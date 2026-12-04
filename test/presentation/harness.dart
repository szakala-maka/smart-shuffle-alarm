import 'dart:async';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';
import 'package:smart_shuffle_alarm/core/platform/alarm_platform.dart';
import 'package:smart_shuffle_alarm/core/presentation/providers.dart';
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
    int? expectedRevision,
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

void presentationTest(
  String description,
  Future<void> Function(WidgetTester tester, PresentationHarness harness) body,
) {
  // These flows include real SQLite work and rendered frames. Hosted Intel
  // macOS hit the former 45-second limit near the final CRUD assertion.
  // Keep the frame bounds in each helper and a finite whole-flow deadline.
  testWidgets(description, (tester) async {
    final harness = (await tester.runAsync(PresentationHarness.create))!;
    try {
      await body(tester, harness);
    } finally {
      // Unsubscribe providers before real-IO teardown, even when an assertion
      // fails. Otherwise close() can await a listener stuck in the fake zone.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(harness.dispose);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}

/// Interleave real SQLite work with fake frames. pumpAndSettle alone can spin a
/// progress animation while starving real IO; direct service setup uses runAsync.
Future<void> settleApp(WidgetTester tester) async {
  Future<void>? pending;
  var finished = false;
  for (var frame = 0; frame < 500; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
    final applications = find.byType(MaterialApp);
    if (applications.evaluate().isNotEmpty) {
      final service = ProviderScope.containerOf(
        tester.element(applications.first),
      ).read(alarmServiceProvider);
      final next = service.waitForIdle();
      if (!identical(next, pending)) {
        pending = next;
        finished = false;
        await tester.runAsync(() async {
          unawaited(
            next.then((_) {
              if (identical(pending, next)) finished = true;
            }),
          );
        });
      }
    } else {
      finished = true;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    if (frame >= 6 && finished && !tester.binding.hasScheduledFrame) return;
  }
  throw StateError('The UI did not settle while allowing real database work');
}

Future<void> reveal(WidgetTester tester, Finder target, double delta) async {
  await tester.scrollUntilVisible(
    target,
    delta,
    scrollable: find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first,
  );
  await settleApp(tester);
}

Future<void> waitForApp(WidgetTester tester, bool Function() ready) async {
  for (var turn = 0; turn < 300; turn++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    if (ready()) {
      await settleApp(tester);
      return;
    }
  }
  throw StateError('The expected application update did not arrive');
}
