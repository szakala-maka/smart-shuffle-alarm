import '../../../core/data/alarm_database.dart';
import '../../audio/domain/shuffle_engine.dart';
import '../../audio/domain/sound.dart';
import '../domain/alarm.dart';

/// SQLite documents are authoritative; native storage owns in-flight playback.
class AlarmRepository {
  AlarmRepository(this.database);
  final AlarmDatabase database;

  Future<T> transaction<T>(Future<T> Function() action) =>
      database.transaction(action);

  Future<List<Alarm>> alarms() async =>
      (await database.list('alarms')).map(Alarm.fromJson).toList();
  Future<List<Sound>> sounds() async =>
      (await database.list('sounds')).map(Sound.fromJson).toList();
  Future<List<SoundCollection>> collections() async =>
      (await database.list('collections'))
          .map(SoundCollection.fromJson)
          .toList();
  Future<AlarmSettings> settings() async => AlarmSettings.fromJson(
    await database.read('settings', 'global') ?? <String, dynamic>{},
  );
  Future<String> theme() async =>
      (await database.read('settings', 'theme'))?['value'] as String? ??
      'system';
  Future<PlaybackHistory> history(String alarmId) async =>
      PlaybackHistory.fromJson(
        await database.read('history', alarmId) ?? {'records': <Object>[]},
      );
  Future<ShuffleState> shuffleState(String alarmId) async =>
      ShuffleState.fromJson(
        await database.read('shuffle', alarmId) ?? <String, dynamic>{},
      );

  Future<void> initialize() => transaction(() async {
    for (final name in const ['gentle', 'bright', 'pulse']) {
      final id = 'bundled-$name';
      if (await database.read('sounds', id) == null) {
        await database.put(
          'sounds',
          id,
          Sound(
            id: id,
            name: '${name[0].toUpperCase()}${name.substring(1)}',
            uri: 'asset:///sounds/$name.wav',
            source: SoundSource.bundled,
            attribution: 'Self-made; CC0. See assets/sounds/LICENSES.md.',
          ).toJson(),
        );
      }
    }
    if (await database.read('settings', 'global') == null) {
      await database.put(
        'settings',
        'global',
        AlarmSettings(
          soundIds: const ['bundled-gentle', 'bundled-bright', 'bundled-pulse'],
        ).toJson(),
      );
    }
    if (await database.read('settings', 'theme') == null) {
      await database.put('settings', 'theme', {'value': 'system'});
    }
  });
}
