import '../../../core/data/alarm_database.dart';
import '../../../core/platform/alarm_platform.dart';
import '../../audio/domain/sound.dart';
import '../domain/online_audio.dart';
import 'online_audio_gate.dart';

/// Cache protection crosses the OS boundary before publication. Old files stay
/// protected until native replacement succeeds; actual playback is marked only
/// after the application's durable event ledger commits.
class CacheAwareAlarmPlatform implements AlarmPlatform {
  CacheAwareAlarmPlatform({required this.inner, required this.database});
  final AlarmPlatform inner;
  final AlarmDatabase database;

  Future<Set<String>> _idsReferenced(Object? payload) async {
    final strings = <String>{};
    void visit(Object? value) {
      if (value is String) {
        strings.add(value);
      } else if (value is Map) {
        for (final item in value.values) {
          visit(item);
        }
      } else if (value is Iterable) {
        for (final item in value) {
          visit(item);
        }
      }
    }

    visit(payload);
    return (await database.list('sounds'))
        .map(Sound.fromJson)
        .where(
          (s) => s.source == SoundSource.onlineCache && strings.contains(s.uri),
        )
        .map((s) => s.id)
        .toSet();
  }

  Future<Set<String>> _protected() async =>
      ((await database.read('online_settings', 'protected'))?['ids'] as List? ??
              [])
          .cast<String>()
          .toSet();

  Future<void> _protect(Set<String> ids) => database.put(
    'online_settings',
    'protected',
    {'ids': ids.toList()..sort()},
  );

  @override
  Future<Json> schedule({
    required List<Json> entries,
    required List<Json> alarms,
  }) => OnlineAudioGate.forScope(database).run(() async {
    final desired = await _idsReferenced(entries);
    // Status failures must not erase the last durable protection set.
    final existing = await _protected();
    final before = await inner.status();
    final oldReferences = await _idsReferenced([
      before['pendingEntries'],
      before['activeEntry'],
      before['activeEntries'],
    ]);
    await _protect({...existing, ...desired, ...oldReferences});
    final result = await inner.schedule(entries: entries, alarms: alarms);
    final failed =
        result['scheduled'] == false ||
        result['success'] == false ||
        result['authorized'] == false ||
        result['exactAlarms'] == false ||
        result['exactAlarmPermission'] == false ||
        result['canScheduleExactAlarms'] == false ||
        (result['schedulingErrors'] is List &&
            (result['schedulingErrors'] as List).isNotEmpty);
    if (!failed) {
      final retained = await _idsReferenced([
        result['pendingEntries'],
        result['activeEntry'],
        result['activeEntries'],
      ]);
      await _protect({...desired, ...retained});
    }
    return result;
  });

  @override
  Future<void> acknowledge(List<String> ids) async {
    final sounds = (await database.list('sounds')).map(Sound.fromJson).toList();
    for (final id in ids) {
      final event = await database.read('events', id);
      if (event?['type'] != 'ring') continue;
      final sound = sounds
          .where(
            (s) =>
                s.source == SoundSource.onlineCache &&
                s.uri == event!['soundUri'],
          )
          .firstOrNull;
      if (sound == null) continue;
      final metadata = await database.read('online_cache', sound.id);
      if (metadata == null) continue;
      final identity = OnlineCacheEntry.fromJson(metadata).track.identity;
      await database.put('online_played', identity, {'identity': identity});
    }
    await inner.acknowledge(ids);
  }

  @override
  Future<Json> status() => inner.status();
  @override
  Future<List<Json>> events() => inner.events();
  @override
  Future<Json> requestPermissions() => inner.requestPermissions();
  @override
  Future<void> snooze(String alarmId) => inner.snooze(alarmId);
  @override
  Future<void> dismiss(String alarmId) => inner.dismiss(alarmId);
  @override
  Future<void> openSettings(String method) => inner.openSettings(method);
}
