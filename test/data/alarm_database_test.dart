import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/core/data/alarm_database.dart';

void main() {
  test(
    'Drift documents persist across connections and isolate collections',
    () async {
      final directory = await Directory.systemTemp.createTemp('shuffle-db-');
      final file = File('${directory.path}/alarm.sqlite');
      var database = AlarmDatabase(NativeDatabase(file));
      try {
        await database.put('alarms', 'a', {'id': 'a', 'enabled': true});
        await database.put('settings', 'a', {'theme': 'dark'});
        await database.close();
        database = AlarmDatabase(NativeDatabase(file));
        expect(await database.read('alarms', 'a'), {
          'id': 'a',
          'enabled': true,
        });
        await database.remove('alarms', 'a');
        expect(await database.list('alarms'), isEmpty);
        expect(await database.read('settings', 'a'), {'theme': 'dark'});
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'event and outbox writes roll back together on transaction failure',
    () async {
      final database = AlarmDatabase(NativeDatabase.memory());
      try {
        await expectLater(
          database.transaction(() async {
            await database.put('events', 'ring-1', {'type': 'ring'});
            await database.put('outbox', 'plan', {'generation': 1});
            throw StateError('simulated crash before commit');
          }),
          throwsStateError,
        );
        expect(await database.list('events'), isEmpty);
        expect(await database.read('outbox', 'plan'), isNull);
      } finally {
        await database.close();
      }
    },
  );
}
