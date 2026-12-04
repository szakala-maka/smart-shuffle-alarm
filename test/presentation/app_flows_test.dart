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
  late PresentationHarness harness;
  setUp(() async {
    harness = await PresentationHarness.create();
  });
  tearDown(() async {
    await harness.dispose();
  });
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(SmartShuffleApp(service: harness.service));
    await settleApp(tester);
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  testWidgets(
    'edit, disable, manually reshuffle and delete use persisted service',
    (tester) async {
      await harness.service.saveAlarm(
        morningAlarm(
          overrides: AlarmOverrides(
            shuffle: ShuffleConfig(frequency: ShuffleFrequency.manual),
          ),
        ),
      );
      await launch(tester);
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await settleApp(tester);
      expect(harness.service.snapshot!.alarms.single.enabled, isFalse);
      expect(harness.platform.entries, isEmpty);
      await tester.ensureVisible(find.text('Morning walk'));
      await tester.tap(find.text('Morning walk'));
      await settleApp(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alarm label'),
        'Weekend walk',
      );
      await tester.tap(find.text('Save alarm'));
      await settleApp(tester);
      expect(harness.service.snapshot!.alarms.single.label, 'Weekend walk');
      await tester.ensureVisible(find.byTooltip('Options for Weekend walk'));
      await tester.tap(find.byTooltip('Options for Weekend walk'));
      await settleApp(tester);
      await tester.tap(find.text('Shuffle next sound'));
      await settleApp(tester);
      expect(
        harness.service.snapshot!.history.values.every(
          (h) => h.records.isEmpty,
        ),
        isTrue,
      );
      await tester.ensureVisible(find.text('Weekend walk'));
      await tester.tap(find.text('Weekend walk'));
      await settleApp(tester);
      await tester.scrollUntilVisible(find.text('Delete alarm'), 400);
      await tester.tap(find.text('Delete alarm'));
      await settleApp(tester);
      await tester.tap(find.text('Delete'));
      await settleApp(tester);
      expect(harness.service.snapshot!.alarms, isEmpty);
      expect(find.text('Your next morning starts here'), findsOneWidget);
      await close(tester);
    },
  );

  testWidgets('per-alarm inheritance can be cleared back to global values', (
    tester,
  ) async {
    await harness.service.saveAlarm(
      morningAlarm(
        overrides: AlarmOverrides(
          snoozeEnabled: false,
          snoozeMinutes: 12,
          vibration: false,
          soundIds: [],
          shuffle: ShuffleConfig(mode: ShuffleMode.weighted),
        ),
      ),
    );
    await launch(tester);
    await tester.ensureVisible(find.text('Morning walk'));
    await tester.tap(find.text('Morning walk'));
    await settleApp(tester);
    await tester.scrollUntilVisible(
      find.widgetWithText(DropdownButtonFormField<String>, 'Snooze'),
      250,
    );
    await tester.tap(
      find.widgetWithText(DropdownButtonFormField<String>, 'Snooze'),
    );
    await settleApp(tester);
    await tester.tap(find.text('Use global setting').last);
    await settleApp(tester);
    await tester.tap(find.text('Use global snooze duration'));
    await settleApp(tester);
    await tester.scrollUntilVisible(
      find.widgetWithText(DropdownButtonFormField<String>, 'Vibration'),
      200,
    );
    await tester.tap(
      find.widgetWithText(DropdownButtonFormField<String>, 'Vibration'),
    );
    await settleApp(tester);
    await tester.tap(find.text('Use global setting').last);
    await settleApp(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('sound-selection')),
      250,
    );
    await tester.tap(find.byKey(const ValueKey('sound-selection')));
    await settleApp(tester);
    await tester.tap(find.text('Use global sounds').last);
    await settleApp(tester);
    await tester.scrollUntilVisible(find.text('Use global shuffle rules'), 250);
    await tester.tap(find.text('Use global shuffle rules'));
    await tester.tap(find.text('Save alarm'));
    await settleApp(tester);
    final overrides = harness.service.snapshot!.alarms.single.overrides;
    expect(overrides.snoozeEnabled, isNull);
    expect(overrides.snoozeMinutes, isNull);
    expect(overrides.vibration, isNull);
    expect(overrides.soundIds, isNull);
    expect(overrides.shuffle, isNull);
    await close(tester);
  });

  testWidgets(
    'theme, default settings and full-screen permission settings are wired',
    (tester) async {
      await launch(tester);
      await tester.tap(find.text('Settings'));
      await settleApp(tester);
      await tester.tap(find.text('Follow system'));
      await settleApp(tester);
      await tester.tap(find.text('Dark').last);
      await settleApp(tester);
      expect(harness.service.snapshot!.theme, 'dark');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tester.tap(find.text('Default alarm settings'));
      await settleApp(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Snooze minutes'),
        '15',
      );
      await tester.tap(find.text('Save defaults'));
      await settleApp(tester);
      expect(harness.service.snapshot!.settings.snoozeMinutes, 15);
      await tester.scrollUntilVisible(find.text('Full-screen alarms'), 300);
      await tester.tap(find.text('Full-screen alarms'));
      await settleApp(tester);
      expect(harness.platform.settingsOpened, ['openFullScreenSettings']);
      await close(tester);
    },
  );

  testWidgets('collection create, rename, membership and delete persist', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.text('Sounds'));
    await settleApp(tester);
    await tester.tap(find.byTooltip('Create collection'));
    await settleApp(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Collection name'),
      'Slow mornings',
    );
    final soundName = harness.service.snapshot!.sounds.first.name;
    await tester.tap(find.text(soundName));
    await tester.tap(find.text('Save collection'));
    await settleApp(tester);
    expect(harness.service.snapshot!.collections.single.soundIds, [
      harness.service.snapshot!.sounds.first.id,
    ]);
    await tester.tap(find.text('Slow mornings'));
    await settleApp(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Collection name'),
      'Bright mornings',
    );
    await tester.tap(find.text(soundName));
    await tester.tap(find.text('Save collection'));
    await settleApp(tester);
    expect(
      harness.service.snapshot!.collections.single.name,
      'Bright mornings',
    );
    expect(harness.service.snapshot!.collections.single.soundIds, isEmpty);
    await tester.tap(find.text('Bright mornings'));
    await settleApp(tester);
    await tester.scrollUntilVisible(find.text('Delete collection'), 300);
    await tester.tap(find.text('Delete collection'));
    await settleApp(tester);
    await tester.tap(find.text('Delete'));
    await settleApp(tester);
    expect(harness.service.snapshot!.collections, isEmpty);
    await close(tester);
  });

  testWidgets(
    'schedule failures keep saved alarms visible with a working retry',
    (tester) async {
      harness.platform.failSchedule = true;
      await harness.service.saveAlarm(morningAlarm());
      await launch(tester);
      expect(find.text('SCHEDULE NEEDS ATTENTION'), findsOneWidget);
      expect(harness.service.snapshot!.schedulingPending, isTrue);
      harness.platform.failSchedule = false;
      await tester.ensureVisible(find.text('Retry scheduling'));
      await tester.tap(find.text('Retry scheduling'));
      await settleApp(tester);
      expect(harness.service.snapshot!.schedulingPending, isFalse);
      expect(harness.platform.entries, isNotEmpty);
      expect(find.text('NEXT WAKE-UP'), findsOneWidget);
      await close(tester);
    },
  );

  testWidgets('active alarm dismiss and snooze call native controls', (
    tester,
  ) async {
    await harness.service.saveAlarm(morningAlarm());
    final entry = harness.platform.entries.first;
    harness.platform.active = entry;
    await harness.service.refresh();
    await launch(tester);
    expect(find.text('Good morning'), findsOneWidget);
    await tester.tap(find.text('Snooze 9 minutes'));
    await settleApp(tester);
    expect(harness.platform.snoozed, ['morning']);
    harness.platform.active = entry;
    await harness.service.refresh();
    await settleApp(tester);
    await tester.tap(find.text('Dismiss alarm'));
    await settleApp(tester);
    expect(harness.platform.dismissed, ['morning']);
    expect(find.text('Good morning'), findsNothing);
    await close(tester);
  });

  testWidgets('startup failure stays visible and retry recovers', (
    tester,
  ) async {
    final service = _FailOnceService(
      repository: AlarmRepository(harness.database),
      platform: harness.platform,
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(SmartShuffleApp(service: service));
    await settleApp(tester);
    expect(find.text('Couldn’t open your alarms'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await settleApp(tester);
    expect(find.text('Your next morning starts here'), findsOneWidget);
    await close(tester);
  });

  testWidgets('history starts empty and never invents scheduled playback', (
    tester,
  ) async {
    await harness.service.saveAlarm(morningAlarm());
    await launch(tester);
    await tester.tap(find.text('History'));
    await settleApp(tester);
    expect(find.text('A fresh start'), findsOneWidget);
    expect(
      harness.service.snapshot!.history.values.every((h) => h.records.isEmpty),
      isTrue,
    );
    await close(tester);
  });

  testWidgets(
    'sound import registration and finite weight validation use the library',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [soundImporterProvider.overrideWithValue(_TestImporter())],
          child: SmartShuffleApp(service: harness.service),
        ),
      );
      await settleApp(tester);
      await tester.tap(find.text('Sounds'));
      await settleApp(tester);
      await tester.tap(find.text('Import sound'));
      await settleApp(tester);
      final imported = harness.service.snapshot!.sounds
          .where((sound) => sound.id == 'imported-test')
          .single;
      expect(imported.name, 'Rainfall');
      await tester.scrollUntilVisible(
        find.byTooltip('Options for Rainfall'),
        300,
      );
      await tester.tap(find.byTooltip('Options for Rainfall'));
      await settleApp(tester);
      await tester.tap(find.text('Edit weight'));
      await settleApp(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Weight'),
        'NaN',
      );
      await tester.tap(find.text('Save weight'));
      await settleApp(tester);
      expect(find.text('Enter a finite number of 0 or more'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Weight'),
        '4.5',
      );
      await tester.tap(find.text('Save weight'));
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

  testWidgets('only confirmed native playback appears in history', (
    tester,
  ) async {
    await harness.service.saveAlarm(morningAlarm());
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
    await harness.service.refresh();
    await launch(tester);
    await tester.tap(find.text('History'));
    await settleApp(tester);
    expect(find.text('A fresh start'), findsNothing);
    expect(find.textContaining('Morning walk'), findsOneWidget);
    expect(harness.service.snapshot!.history['morning']!.records, hasLength(1));
    await close(tester);
  });

  testWidgets(
    'resume refreshes once and the countdown never reconciles on ticks',
    (tester) async {
      await launch(tester);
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

  testWidgets(
    'narrow layouts and larger text keep navigation and editor usable',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Add alarm'));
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
