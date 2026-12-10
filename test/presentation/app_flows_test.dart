import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_shuffle_alarm/app.dart';
import 'package:smart_shuffle_alarm/features/alarms/application/application.dart';
import 'package:smart_shuffle_alarm/features/alarms/domain/alarm.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/shuffle_engine.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/sound.dart';
import 'package:smart_shuffle_alarm/features/audio/data/sound_importer.dart';

import 'harness.dart';

Alarm morningAlarm({AlarmOverrides? overrides}) => Alarm(
  id: 'morning',
  label: 'Morning walk',
  recurrence: AlarmRecurrence(
    hour: 7,
    minute: 30,
    timeZone: 'local',
    weekdays: [1, 2, 3, 4, 5],
  ),
  overrides: overrides,
);

void main() {
  Future<void> launch(WidgetTester tester, PresentationHarness harness) async {
    await tester.pumpWidget(SmartShuffleApp(service: harness.service));
    await settleApp(tester);
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  presentationTest(
    'edit, disable, manually reshuffle and delete use persisted service',
    (tester, harness) async {
      await tester.runAsync(
        () => harness.service.saveAlarm(
          morningAlarm(
            overrides: AlarmOverrides(
              shuffle: ShuffleConfig(frequency: ShuffleFrequency.manual),
            ),
          ),
        ),
      );
      await launch(tester, harness);
      await reveal(tester, find.byType(Switch), 250);
      await tester.runAsync(() => tester.tap(find.byType(Switch)));
      await settleApp(tester);
      expect(harness.service.snapshot!.alarms.single.enabled, isFalse);
      expect(harness.platform.entries, isEmpty);
      await reveal(tester, find.text('Morning walk'), 250);
      await tester.runAsync(() => tester.tap(find.text('Morning walk')));
      await settleApp(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alarm label'),
        'Weekend walk',
      );
      await tester.runAsync(() => tester.tap(find.text('Save alarm')));
      await settleApp(tester);
      expect(harness.service.snapshot!.alarms.single.label, 'Weekend walk');
      await reveal(tester, find.text('Weekend walk'), 250);
      await tester.runAsync(() => tester.tap(find.text('Weekend walk')));
      await settleApp(tester);
      await reveal(tester, find.byTooltip('Options for Weekend walk'), 250);
      await tester.runAsync(
        () => tester.tap(find.byTooltip('Options for Weekend walk')),
      );
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Shuffle next sound')));
      await settleApp(tester);
      expect(
        harness.service.snapshot!.history.values.every(
          (h) => h.records.isEmpty,
        ),
        isTrue,
      );
      await reveal(tester, find.text('Delete alarm'), 400);
      await tester.runAsync(() => tester.tap(find.text('Delete alarm')));
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Delete')));
      await settleApp(tester);
      expect(harness.service.snapshot!.alarms, isEmpty);
      expect(find.text('No alarms'), findsOneWidget);
      await close(tester);
    },
  );

  presentationTest(
    'saving reveals an invalid advanced field after options are collapsed',
    (tester, harness) async {
      await launch(tester, harness);
      await tester.tap(find.byTooltip('Add alarm'));
      await settleApp(tester);
      await reveal(tester, find.text('Sound & options'), 250);
      await tester.tap(find.text('Sound & options'));
      await settleApp(tester);
      await reveal(
        tester,
        find.widgetWithText(TextFormField, 'Time zone'),
        300,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Time zone'),
        'Unknown/Zone',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await settleApp(tester);
      await tester.ensureVisible(find.text('Sound & options'));
      await settleApp(tester);
      expect(find.text('Sound & options').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Sound & options'));
      await settleApp(tester);
      expect(
        tester
            .widget<ExpansionTile>(find.byType(ExpansionTile))
            .controller!
            .isExpanded,
        isFalse,
      );
      await tester.tap(find.text('Save alarm'));
      await settleApp(tester);
      expect(
        tester
            .widget<ExpansionTile>(find.byType(ExpansionTile))
            .controller!
            .isExpanded,
        isTrue,
      );
      await reveal(
        tester,
        find.widgetWithText(TextFormField, 'Time zone'),
        300,
      );
      expect(
        find.text('Use “local” or a valid IANA time zone'),
        findsOneWidget,
      );
      expect(harness.service.snapshot!.alarms, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  presentationTest(
    'per-alarm inheritance can be cleared back to global values',
    (tester, harness) async {
      await tester.runAsync(
        () => harness.service.saveAlarm(
          morningAlarm(
            overrides: AlarmOverrides(
              snoozeEnabled: false,
              snoozeMinutes: 12,
              vibration: false,
              soundIds: [],
              shuffle: ShuffleConfig(mode: ShuffleMode.weighted),
            ),
          ),
        ),
      );
      await launch(tester, harness);
      await reveal(tester, find.text('Morning walk'), 250);
      await tester.runAsync(() => tester.tap(find.text('Morning walk')));
      await settleApp(tester);
      await reveal(tester, find.text('Sound & options'), 250);
      await tester.runAsync(() => tester.tap(find.text('Sound & options')));
      await settleApp(tester);
      await reveal(
        tester,
        find.widgetWithText(DropdownButtonFormField<String>, 'Snooze'),
        250,
      );
      await tester.runAsync(
        () => tester.tap(
          find.widgetWithText(DropdownButtonFormField<String>, 'Snooze'),
        ),
      );
      await settleApp(tester);
      await tester.runAsync(
        () => tester.tap(find.text('Use global setting').last),
      );
      await settleApp(tester);
      await tester.runAsync(
        () => tester.tap(find.text('Use global snooze duration')),
      );
      await settleApp(tester);
      await reveal(
        tester,
        find.widgetWithText(DropdownButtonFormField<String>, 'Vibration'),
        200,
      );
      await tester.runAsync(
        () => tester.tap(
          find.widgetWithText(DropdownButtonFormField<String>, 'Vibration'),
        ),
      );
      await settleApp(tester);
      await tester.runAsync(
        () => tester.tap(find.text('Use global setting').last),
      );
      await settleApp(tester);
      await reveal(tester, find.byKey(const ValueKey('sound-selection')), 250);
      await tester.runAsync(
        () => tester.tap(find.byKey(const ValueKey('sound-selection'))),
      );
      await settleApp(tester);
      await tester.runAsync(
        () => tester.tap(find.text('Use global sounds').last),
      );
      await settleApp(tester);
      await reveal(tester, find.text('Use global shuffle rules'), 250);
      await tester.runAsync(
        () => tester.tap(find.text('Use global shuffle rules')),
      );
      await tester.runAsync(() => tester.tap(find.text('Save alarm')));
      await settleApp(tester);
      final overrides = harness.service.snapshot!.alarms.single.overrides;
      expect(overrides.snoozeEnabled, isNull);
      expect(overrides.snoozeMinutes, isNull);
      expect(overrides.vibration, isNull);
      expect(overrides.soundIds, isNull);
      expect(overrides.shuffle, isNull);
      await close(tester);
    },
  );

  presentationTest(
    'theme, default settings and full-screen permission settings are wired',
    (tester, harness) async {
      await launch(tester, harness);
      await tester.runAsync(() => tester.tap(find.text('Settings')));
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Follow system')));
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Dark').last));
      await settleApp(tester);
      expect(harness.service.snapshot!.theme, 'dark');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tester.runAsync(
        () => tester.tap(find.text('Default alarm settings')),
      );
      await settleApp(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Snooze minutes'),
        '15',
      );
      await tester.runAsync(() => tester.tap(find.text('Save defaults')));
      await settleApp(tester);
      expect(harness.service.snapshot!.settings.snoozeMinutes, 15);
      await reveal(tester, find.text('Full-screen alarms'), 300);
      await tester.runAsync(() => tester.tap(find.text('Full-screen alarms')));
      await settleApp(tester);
      expect(harness.platform.settingsOpened, ['openFullScreenSettings']);
      await close(tester);
    },
  );

  presentationTest('collection create, rename, membership and delete persist', (
    tester,
    harness,
  ) async {
    await launch(tester, harness);
    await tester.runAsync(() => tester.tap(find.text('Sounds')));
    await settleApp(tester);
    await tester.runAsync(
      () => tester.tap(find.byTooltip('Create collection')),
    );
    await settleApp(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Collection name'),
      'Slow mornings',
    );
    final soundName = harness.service.snapshot!.sounds.first.name;
    await tester.runAsync(() => tester.tap(find.text(soundName)));
    await tester.runAsync(() => tester.tap(find.text('Save collection')));
    await settleApp(tester);
    expect(harness.service.snapshot!.collections.single.soundIds, [
      harness.service.snapshot!.sounds.first.id,
    ]);
    await tester.runAsync(() => tester.tap(find.text('Slow mornings')));
    await settleApp(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Collection name'),
      'Bright mornings',
    );
    await tester.runAsync(() => tester.tap(find.text(soundName)));
    await tester.runAsync(() => tester.tap(find.text('Save collection')));
    await settleApp(tester);
    expect(
      harness.service.snapshot!.collections.single.name,
      'Bright mornings',
    );
    expect(harness.service.snapshot!.collections.single.soundIds, isEmpty);
    await tester.runAsync(() => tester.tap(find.text('Bright mornings')));
    await settleApp(tester);
    await reveal(tester, find.text('Delete collection'), 300);
    await tester.runAsync(() => tester.tap(find.text('Delete collection')));
    await settleApp(tester);
    await tester.runAsync(() => tester.tap(find.text('Delete')));
    await settleApp(tester);
    expect(harness.service.snapshot!.collections, isEmpty);
    await close(tester);
  });

  presentationTest(
    'schedule failures keep saved alarms visible with a working retry',
    (tester, harness) async {
      harness.platform.failSchedule = true;
      await tester.runAsync(() => harness.service.saveAlarm(morningAlarm()));
      await launch(tester, harness);
      expect(find.text('Alarms may not ring'), findsOneWidget);
      expect(harness.service.snapshot!.schedulingPending, isTrue);
      harness.platform.failSchedule = false;
      await reveal(tester, find.text('Retry'), 250);
      await tester.runAsync(() => tester.tap(find.text('Retry')));
      await waitForApp(
        tester,
        () => !harness.service.snapshot!.schedulingPending,
      );
      expect(harness.service.snapshot!.schedulingPending, isFalse);
      expect(harness.platform.entries, isNotEmpty);
      expect(find.text('Alarms may not ring'), findsNothing);
      await close(tester);
    },
  );

  presentationTest('active alarm dismiss and snooze call native controls', (
    tester,
    harness,
  ) async {
    await tester.runAsync(() => harness.service.saveAlarm(morningAlarm()));
    final entry = harness.platform.entries.first;
    harness.platform.active = entry;
    await tester.runAsync(() => harness.service.refresh());
    await launch(tester, harness);
    expect(find.text('Good morning'), findsOneWidget);
    await tester.runAsync(() => tester.tap(find.text('Snooze 9 minutes')));
    await settleApp(tester);
    expect(harness.platform.snoozed, ['morning']);
    harness.platform.active = entry;
    await tester.runAsync(() => harness.service.refresh());
    await settleApp(tester);
    await tester.runAsync(() => tester.tap(find.text('Dismiss alarm')));
    await settleApp(tester);
    expect(harness.platform.dismissed, ['morning']);
    expect(find.text('Good morning'), findsNothing);
    await close(tester);
  });

  presentationTest('startup failure stays visible and retry recovers', (
    tester,
    harness,
  ) async {
    final service = _FailOnceService(
      repository: AlarmRepository(harness.database),
      platform: harness.platform,
    );
    try {
      await tester.pumpWidget(SmartShuffleApp(service: service));
      await settleApp(tester);
      expect(find.text('Couldn’t open your alarms'), findsOneWidget);
      await tester.runAsync(() => tester.tap(find.text('Try again')));
      await settleApp(tester);
      expect(find.text('No alarms'), findsOneWidget);
    } finally {
      await close(tester);
      await tester.runAsync(service.dispose);
    }
  });

  presentationTest(
    'history starts empty and never invents scheduled playback',
    (tester, harness) async {
      await tester.runAsync(() => harness.service.saveAlarm(morningAlarm()));
      await launch(tester, harness);
      await tester.runAsync(() => tester.tap(find.text('History')));
      await settleApp(tester);
      expect(find.text('No history'), findsOneWidget);
      expect(
        harness.service.snapshot!.history.values.every(
          (h) => h.records.isEmpty,
        ),
        isTrue,
      );
      await close(tester);
    },
  );

  presentationTest(
    'sound import registration and finite weight validation use the library',
    (tester, harness) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [soundImporterProvider.overrideWithValue(_TestImporter())],
          child: SmartShuffleApp(service: harness.service),
        ),
      );
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Sounds')));
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Import sound')));
      await settleApp(tester);
      final imported = harness.service.snapshot!.sounds
          .where((sound) => sound.id == 'imported-test')
          .single;
      expect(imported.name, 'Rainfall');
      await reveal(tester, find.byTooltip('Options for Rainfall'), 300);
      await tester.runAsync(
        () => tester.tap(find.byTooltip('Options for Rainfall')),
      );
      await settleApp(tester);
      await tester.runAsync(() => tester.tap(find.text('Edit weight')));
      await settleApp(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Weight'),
        'NaN',
      );
      await tester.runAsync(() => tester.tap(find.text('Save weight')));
      await settleApp(tester);
      expect(find.text('Enter a finite number of 0 or more'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Weight'),
        '4.5',
      );
      await tester.runAsync(() => tester.tap(find.text('Save weight')));
      await settleApp(tester);
      expect(
        harness.service.snapshot!.sounds
            .where((sound) => sound.id == imported.id)
            .single
            .weight,
        4.5,
      );
      await close(tester);
    },
  );

  presentationTest('only confirmed native playback appears in history', (
    tester,
    harness,
  ) async {
    await tester.runAsync(() => harness.service.saveAlarm(morningAlarm()));
    final entry = harness.platform.entries.first;
    harness.platform.queuedEvents = [
      {
        'id': 'ring-test',
        'alarmId': 'morning',
        'occurrenceId': entry['id'],
        'type': 'ring',
        'atMs': entry['fireAtMs'],
        'soundUri': (entry['soundUris'] as List).first,
      },
    ];
    await tester.runAsync(() => harness.service.refresh());
    await launch(tester, harness);
    await tester.runAsync(() => tester.tap(find.text('History')));
    await settleApp(tester);
    expect(find.text('No history'), findsNothing);
    expect(find.textContaining('Morning walk'), findsOneWidget);
    expect(harness.service.snapshot!.history['morning']!.records, hasLength(1));
    await close(tester);
  });

  presentationTest(
    'resume refreshes once and the alarm list has no background timer',
    (tester, harness) async {
      await launch(tester, harness);
      final initialCalls = harness.platform.statusCalls;
      await tester.pump(const Duration(seconds: 31));
      expect(harness.platform.statusCalls, initialCalls);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleApp(tester);
      expect(harness.platform.statusCalls, greaterThan(initialCalls));
      await close(tester);
    },
  );

  presentationTest(
    'narrow layouts and larger text keep navigation and editor usable',
    (tester, harness) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester, harness);
      expect(tester.takeException(), isNull);
      await tester.runAsync(() => tester.tap(find.byTooltip('Add alarm')));
      await settleApp(tester);
      expect(find.text('Save alarm'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );
}

class _TestImporter extends SoundImporter {
  @override
  Future<Sound?> importSound() async => Sound(
    id: 'imported-test',
    name: 'Rainfall',
    uri: 'file:///test/rain.wav',
  );
}

class _FailOnceService extends AlarmService {
  _FailOnceService({required super.repository, required super.platform})
    : super(detectTimeZone: () async => 'UTC');
  bool _fail = true;
  @override
  Future<AlarmSnapshot> initialize() {
    if (_fail) {
      _fail = false;
      return Future.error(StateError('Startup failed for test'));
    }
    return super.initialize();
  }
}
