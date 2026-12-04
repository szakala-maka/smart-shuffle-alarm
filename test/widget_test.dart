import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_shuffle_alarm/app.dart';

import 'presentation/harness.dart';

void main() {
  presentationTest('empty alarm library offers a real first alarm flow', (
    tester,
    harness,
  ) async {
    await tester.pumpWidget(SmartShuffleApp(service: harness.service));
    await settleApp(tester);
    expect(find.text('No upcoming alarms'), findsOneWidget);
    expect(find.text('Your next morning starts here'), findsOneWidget);
    expect(find.text('Create your first alarm'), findsOneWidget);
    expect(find.text('Alarms'), findsOneWidget);
    expect(find.text('Sounds'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    await tester.runAsync(() => tester.tap(find.text('Add alarm')));
    await settleApp(tester);
    expect(find.text('New alarm'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alarm label'),
      'Early start',
    );
    await tester.runAsync(() => tester.tap(find.text('Save alarm')));
    await settleApp(tester);
    expect(harness.service.snapshot!.alarms.single.label, 'Early start');
    expect(
      harness.service.snapshot!.alarms.single.recurrence.oneShotDate,
      isNotNull,
    );
    expect(harness.platform.entries, hasLength(1));
    await reveal(tester, find.text('Early start'), 250);
    expect(find.text('Early start'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
