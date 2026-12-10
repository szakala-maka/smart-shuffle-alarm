import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_shuffle_alarm/app.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/alarm.dart';

import 'harness.dart';

const _channel = 'org.smartshuffle/alarm';
const _codec = StandardMethodCodec();

Future<ByteData?> _nativeSignal(
  WidgetTester tester, [
  String method = 'alarmStateChanged',
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  _channel,
  _codec.encodeMethodCall(MethodCall(method)),
  (_) {},
);

Alarm _alarm() => Alarm(
  id: 'foreground',
  label: 'Foreground delivery',
  recurrence: AlarmRecurrence(
    hour: 7,
    minute: 30,
    timeZone: 'UTC',
    weekdays: [1, 2, 3, 4, 5, 6, 7],
  ),
);

void main() {
  presentationTest(
    'native delivery updates resumed UI, replays once and opens active controls',
    (tester, harness) async {
      await tester.runAsync(() => harness.service.saveAlarm(_alarm()));
      await tester.pumpWidget(SmartShuffleApp(service: harness.service));
      await settleApp(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleApp(tester);
      await tester.tap(find.byTooltip('Add alarm'));
      await settleApp(tester);
      expect(find.text('Save alarm'), findsOneWidget);

      final entry = harness.platform.entries.first;
      harness.platform.active = {...entry, 'snoozeMinutes': 9};
      harness.platform.queuedEvents = [
        {
          'id': 'foreground-ring',
          'alarmId': entry['alarmId'],
          'occurrenceId': entry['id'],
          'type': 'ring',
          'atMs': entry['fireAtMs'],
          'soundUri': (entry['soundUris'] as List).first,
        },
      ];
      expect(harness.service.snapshot!.activeEntry, isNull);
      await tester.runAsync(() async {
        final response = await _nativeSignal(tester);
        expect(_codec.decodeEnvelope(response!), isNull);
        await _nativeSignal(tester);
      });
      await settleApp(tester);

      expect(tester.binding.lifecycleState, AppLifecycleState.resumed);
      expect(find.text('Save alarm'), findsNothing);
      expect(find.text('Dismiss alarm'), findsOneWidget);
      expect(find.text('Snooze 9 minutes'), findsOneWidget);
      expect(harness.service.snapshot!.activeEntry!['id'], entry['id']);
      expect(
        harness.service.snapshot!.history['foreground']!.records,
        hasLength(1),
      );
      expect(harness.platform.queuedEvents, isEmpty);

      // A native action can clear the controls without a lifecycle transition.
      harness.platform.active = null;
      await tester.runAsync(() => _nativeSignal(tester));
      await settleApp(tester);
      expect(find.text('Dismiss alarm'), findsNothing);
      final calls = harness.platform.statusCalls;
      await tester.pump(const Duration(minutes: 2));
      expect(harness.platform.statusCalls, calls);
      expect(await _nativeSignal(tester, 'unknownNativeMethod'), isNull);
    },
  );

  presentationTest(
    'signals during an old refresh coalesce into one fresh read',
    (tester, harness) async {
      final service = (await tester.runAsync(
        () async => _GatedRefreshService(harness),
      ))!;
      final release = Completer<void>();
      final read = Completer<void>();
      try {
        await tester.runAsync(() async {
          await service.initialize();
          await service.saveAlarm(_alarm());
        });
        await tester.pumpWidget(SmartShuffleApp(service: service));
        await settleApp(tester);
        service.releaseNextRefresh = release;
        service.nextRefreshRead = read;

        await tester.runAsync(() => _nativeSignal(tester));
        await waitForApp(tester, () => read.isCompleted);
        expect(service.snapshot!.activeEntry, isNull);
        harness.platform.active = {
          ...harness.platform.entries.first,
          'snoozeMinutes': 9,
        };
        await tester.runAsync(() async {
          for (var index = 0; index < 20; index++) {
            await _nativeSignal(tester);
          }
        });
        expect(service.refreshCalls, 1);
        release.complete();
        await waitForApp(tester, () => service.refreshCalls == 2);
        expect(find.text('Dismiss alarm'), findsOneWidget);
        expect(find.text('Snooze 9 minutes'), findsOneWidget);
        expect(service.refreshCalls, 2);
      } finally {
        if (!release.isCompleted) release.complete();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(service.dispose);
      }
    },
  );

  presentationTest(
    'disposal unregisters the handler and drops an in-flight follow-up',
    (tester, harness) async {
      final service = (await tester.runAsync(
        () async => _GatedRefreshService(harness),
      ))!;
      final release = Completer<void>();
      final read = Completer<void>();
      try {
        await tester.runAsync(service.initialize);
        await tester.pumpWidget(SmartShuffleApp(service: service));
        await settleApp(tester);
        service.releaseNextRefresh = release;
        service.nextRefreshRead = read;
        await tester.runAsync(() => _nativeSignal(tester));
        await waitForApp(tester, () => read.isCompleted);
        await tester.runAsync(() => _nativeSignal(tester));
        await tester.pumpWidget(const SizedBox.shrink());
        expect(await _nativeSignal(tester), isNull);
        release.complete();
        await tester.runAsync(service.waitForIdle);
        await tester.pump();
        expect(service.refreshCalls, 1);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(service.refreshCalls, 1);
        expect(tester.takeException(), isNull);

        // A later mounted app receives messages through its own subscription.
        await tester.pumpWidget(SmartShuffleApp(service: service));
        await settleApp(tester);
        await tester.runAsync(() => _nativeSignal(tester));
        await settleApp(tester);
        expect(service.refreshCalls, 2);
      } finally {
        if (!release.isCompleted) release.complete();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(service.dispose);
      }
    },
  );
}

// Keep real database replay/publication while holding completion after an old
// native status read. This makes the lost-signal race deterministic.
class _GatedRefreshService extends AlarmService {
  _GatedRefreshService(PresentationHarness harness)
    : super(
        repository: harness.service.repository,
        platform: harness.platform,
        clock: harness.service.clock,
        detectTimeZone: () async => 'UTC',
      );

  int refreshCalls = 0;
  Completer<void>? releaseNextRefresh;
  Completer<void>? nextRefreshRead;

  @override
  Future<AlarmSnapshot> refresh() async {
    refreshCalls++;
    final release = releaseNextRefresh;
    final read = nextRefreshRead;
    releaseNextRefresh = null;
    nextRefreshRead = null;
    final snapshot = await super.refresh();
    read?.complete();
    await release?.future;
    return snapshot;
  }
}
