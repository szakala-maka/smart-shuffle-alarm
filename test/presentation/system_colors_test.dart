import 'dart:typed_data';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_shuffle_alarm/app.dart';

import 'harness.dart';

void main() {
  presentationTest(
    'Android tonal palette keeps OS primary and secondary roles',
    (tester, harness) async {
      final tones = List<int>.generate(
        65,
        (i) => 0xFF000000 | ((i + 1) * 0x030303),
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(DynamicColorPlugin.channel, (
        call,
      ) async {
        expect(call.method, 'getCorePalette');
        // Android's int[] uses the codec's typed Int32List representation.
        return Int32List.fromList(tones);
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          DynamicColorPlugin.channel,
          null,
        ),
      );
      await tester.pumpWidget(SmartShuffleApp(service: harness.service));
      await settleApp(tester);
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme!.colorScheme.primary, Color(tones[4]));
      expect(app.theme!.colorScheme.secondary, Color(tones[17]));
      expect(app.darkTheme!.colorScheme.primary, Color(tones[8]));
      expect(app.darkTheme!.colorScheme.secondary, Color(tones[21]));
    },
  );

  presentationTest(
    'system accent applies to both themes and refreshes on resume',
    (tester, harness) async {
      var accent = const Color(0xFF984A93);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(DynamicColorPlugin.channel, (
        call,
      ) async {
        if (call.method == 'getAccentColor') return accent.toARGB32();
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          DynamicColorPlugin.channel,
          null,
        ),
      );
      await tester.pumpWidget(SmartShuffleApp(service: harness.service));
      await settleApp(tester);
      MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app().theme!.colorScheme, ColorScheme.fromSeed(seedColor: accent));
      expect(
        app().darkTheme!.colorScheme,
        ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark),
      );
      accent = const Color(0xFF426E23);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleApp(tester);
      expect(app().theme!.colorScheme, ColorScheme.fromSeed(seedColor: accent));
      expect(
        app().theme!.scaffoldBackgroundColor,
        app().theme!.colorScheme.surface,
      );
    },
  );

  presentationTest(
    'unavailable palette keeps alarms usable without a schedule panel',
    (tester, harness) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(DynamicColorPlugin.channel, (_) async {
        throw PlatformException(code: 'unavailable');
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          DynamicColorPlugin.channel,
          null,
        ),
      );
      await tester.pumpWidget(SmartShuffleApp(service: harness.service));
      await settleApp(tester);
      expect(find.text('No alarms'), findsOneWidget);
      expect(find.bySemanticsLabel('Alarm list'), findsOneWidget);
      expect(find.text('NEXT WAKE-UP'), findsNothing);
      expect(find.text('Schedule'), findsNothing);
      expect(find.byTooltip('Add alarm'), findsOneWidget);
      await tester.tap(find.byTooltip('Add alarm'));
      await settleApp(tester);
      expect(find.text('Sound & options'), findsOneWidget);
      expect(find.text('Time zone'), findsNothing);
      expect(find.text('Save alarm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
