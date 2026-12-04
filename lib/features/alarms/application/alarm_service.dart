import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/platform/alarm_platform.dart';
import '../../audio/domain/shuffle_engine.dart';
import '../../audio/domain/sound.dart';
import '../../online/domain/online_audio.dart';
import '../domain/alarm.dart';
import '../domain/alarm_planner.dart';
import 'alarm_repository.dart';
import 'alarm_snapshot.dart';

typedef TimeZoneDetector = Future<String> Function();
typedef SoundAvailability = Future<bool> Function(Sound sound);

/// Application boundary. All operations, replay and native side effects run on
/// one queue. Create one service per database, and dispose it before replacing it.
class AlarmService {
  AlarmService({
    required this.repository,
    required this.platform,
    DomainClock? clock,
    Random? random,
    TimeZoneDetector? detectTimeZone,
    SoundAvailability? soundAvailability,
  }) : clock = clock ?? DateTime.now,
       detectTimeZone = detectTimeZone ?? _deviceTimeZone,
       soundAvailability = soundAvailability ?? _fileAvailable {
    engine = ShuffleEngine(random: random ?? Random(), clock: this.clock);
    planner = AlarmPlanner(engine: engine, clock: this.clock);
  }

  final AlarmRepository repository;
  final AlarmPlatform platform;
  final DomainClock clock;
  final TimeZoneDetector detectTimeZone;
  final SoundAvailability soundAvailability;
  late final ShuffleEngine engine;
  late final AlarmPlanner planner;
  final _changes = StreamController<AlarmSnapshot>.broadcast();
  Future<void> _tail = Future<void>.value();
  AlarmSnapshot? _snapshot;
  Map<String, dynamic> _nativeStatus = {};
  String _timeZone = 'UTC';
  String? _lastError;
  bool _initialized = false;
  bool _disposed = false;
  int? _replayRevision;

  AlarmSnapshot? get snapshot => _snapshot;
  Stream<AlarmSnapshot> get snapshots => _changes.stream;

  /// Wait for operations already queued by UI/lifecycle callbacks, without
  /// starting another reconciliation or changing alarm state.
  Future<void> waitForIdle() => _tail;

  Future<T> _serialize<T>(Future<T> Function() action) {
    if (_disposed) return Future<T>.error(StateError('AlarmService disposed'));
    final result = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        result.complete(await action());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  Future<AlarmSnapshot> initialize() => _serialize(() async {
    if (!_initialized) {
      tzdata.initializeTimeZones();
      await repository.initialize();
      _timeZone =
          (await repository.database.read('settings', 'timeZone'))?['value']
              as String? ??
          'UTC';
      _initialized = true;
    }
    return _reconcile();
  });

  /// Call on app resume and after permission, clock, or timezone changes.
  Future<AlarmSnapshot> refresh() => _serialize(() async {
    _requireInitialized();
    return _reconcile();
  });

  void _requireInitialized() {
    if (!_initialized) throw StateError('Call initialize first');
  }

  Future<void> _detectZone() async {
    try {
      final zone = await detectTimeZone();
      tz.getLocation(zone); // Reject unknown IDs while retaining device aliases in the full IANA set.
      _timeZone = zone;
      await repository.database.put('settings', 'timeZone', {'value': zone});
    } catch (error) {
      // Retain the last known IANA zone; on first install UTC is explicit in UI.
      _lastError = 'Local timezone unavailable; retaining $_timeZone: $error';
    }
  }

  Future<AlarmSnapshot> _reconcile() async {
    _lastError = null;
    await _detectZone();
    final replayed = await _replayEvents();
    if (replayed) {
      // Rebuild the durable desired plan from committed data and current native
      // state. Publishing an old outbox first could overwrite a newer action.
      await repository.transaction(() async {
        await _refreshAvailability();
        await _buildOutbox();
      });
      await _flushOutbox();
    }
    await _readNativeStatus();
    return _publish();
  }

  Future<AlarmSnapshot> _change(Future<void> Function() mutation) =>
      _serialize(() async {
        _requireInitialized();
        _lastError = null;
        await _detectZone();
        final replayed = await _replayEvents();
        await repository.transaction(() async {
          await mutation();
          await _refreshAvailability();
          await _buildOutbox();
        });
        if (replayed) await _flushOutbox();
        await _readNativeStatus();
        return _publish();
      });

  Future<AlarmSnapshot> saveAlarm(Alarm alarm) => _change(
    () => repository.database.put('alarms', alarm.id, alarm.toJson()),
  );

  Future<AlarmSnapshot> deleteAlarm(String id) => _change(() async {
    await repository.database.remove('alarms', id);
    // Keep confirmed history and event IDs for crash-safe replay of late events.
  });

  Future<AlarmSnapshot> setAlarmEnabled(String id, bool enabled) =>
      _change(() async {
        final value = await repository.database.read('alarms', id);
        if (value == null) throw StateError('Unknown alarm: $id');
        final alarm = Alarm.fromJson(value).copyWith(enabled: enabled);
        await repository.database.put('alarms', id, alarm.toJson());
      });

  Future<AlarmSnapshot> updateGlobalSettings(AlarmSettings settings) => _change(
    () => repository.database.put('settings', 'global', settings.toJson()),
  );

  Future<AlarmSnapshot> setTheme(String theme) {
    if (!const {'light', 'dark', 'system'}.contains(theme)) {
      return Future.error(ArgumentError.value(theme, 'theme'));
    }
    return _change(
      () => repository.database.put('settings', 'theme', {'value': theme}),
    );
  }

  Future<AlarmSnapshot> saveCollection(SoundCollection collection) => _change(
    () => repository.database.put(
      'collections',
      collection.id,
      collection.toJson(),
    ),
  );

  /// Dangling assignment deliberately resolves to fallback, rather than silently
  /// switching an alarm to the global sound pool.
  Future<AlarmSnapshot> deleteCollection(String id) =>
      _change(() => repository.database.remove('collections', id));

  Future<AlarmSnapshot> saveSound(Sound sound) => _change(
    () => repository.database.put('sounds', sound.id, sound.toJson()),
  );

  /// Removes the catalog entry. Retained files may still be used by a native ring
  /// or snooze; physical storage cleanup is a separate lifecycle operation.
  Future<AlarmSnapshot> deleteSound(String id) =>
      _change(() => repository.database.remove('sounds', id));

  Future<AlarmSnapshot> updateSoundWeight(String id, double weight) =>
      _change(() async {
        final value = await repository.database.read('sounds', id);
        if (value == null) throw StateError('Unknown sound: $id');
        final sound = Sound.fromJson({...value, 'weight': weight});
        await repository.database.put('sounds', id, sound.toJson());
      });

  /// Explicitly advances the retained choice, including manual frequency.
  /// This changes future selection without appending fabricated playback.
  Future<AlarmSnapshot> reselectSound(String alarmId) => _change(() async {
    final alarmJson = await repository.database.read('alarms', alarmId);
    if (alarmJson == null) throw StateError('Unknown alarm: $alarmId');
    final alarm = Alarm.fromJson(alarmJson);
    final selection = await _selectForAction(
      alarm,
      SelectionTrigger.manual,
      clock(),
    );
    await repository.database.put('shuffle', alarmId, selection.state.toJson());
  });

  Future<AlarmSnapshot> snooze(String alarmId) => _serialize(() async {
    _requireInitialized();
    await platform.snooze(alarmId);
    return _reconcile();
  });

  Future<AlarmSnapshot> dismiss(String alarmId) => _serialize(() async {
    _requireInitialized();
    await platform.dismiss(alarmId);
    return _reconcile();
  });

  Future<AlarmSnapshot> requestPermissions() => _serialize(() async {
    _requireInitialized();
    await platform.requestPermissions();
    return _reconcile();
  });

  Future<void> _refreshAvailability() async {
    final db = repository.database;
    final sounds = await repository.sounds();
    final metadata = <String, OnlineCacheEntry>{};
    var settings = OnlineSettings();
    final played = <String>{};
    if (sounds.any((sound) => sound.source == SoundSource.onlineCache)) {
      for (final json in await db.list('online_cache')) {
        final entry = OnlineCacheEntry.fromJson(json);
        metadata[entry.id] = entry;
      }
      final settingsJson = await db.read('online_settings', 'global');
      if (settingsJson != null) {
        settings = OnlineSettings.fromJson(settingsJson);
      }
      if (settings.policy.excludePlayed) {
        played.addAll(
          (await db.list('online_played'))
              .map((json) => json['identity'] as String),
        );
      }
    }
    for (final sound in sounds) {
      final available = sound.source == SoundSource.onlineCache
          ? await _onlineAvailable(sound, metadata[sound.id], settings, played)
          : sound.source == SoundSource.bundled ||
                await soundAvailability(sound);
      if (available != sound.available) {
        await repository.database.put('sounds', sound.id, {
          ...sound.toJson(),
          'available': available,
        });
      }
    }
  }

  Future<bool> _onlineAvailable(
    Sound sound,
    OnlineCacheEntry? entry,
    OnlineSettings settings,
    Set<String> played,
  ) async {
    // Online cache files are shared with the foreground resolver, so planning
    // must re-check the durable metadata and played policy before handing a URI
    // to the domain planner. This also catches external same-size mutations.
    try {
      if (entry == null ||
          !entry.track.license.permitted ||
          played.contains(entry.track.identity)) {
        return false;
      }
      if (entry.sizeBytes < 1 || entry.sizeBytes > settings.maxDownloadBytes) {
        return false;
      }
      if (entry.track.expectedSha256 != null &&
          entry.track.expectedSha256!.toLowerCase() != entry.sha256) {
        return false;
      }
      final uri = Uri.tryParse(sound.uri);
      if (uri == null ||
          uri.scheme != 'file' ||
          uri.pathSegments.isEmpty ||
          uri.pathSegments.last != entry.fileKey) {
        return false;
      }
      final file = File.fromUri(uri);
      if (!await file.exists() || await file.length() != entry.sizeBytes) {
        return false;
      }
      var readBytes = 0;
      final digest = await crypto.sha256
          .bind(
            file.openRead().map((chunk) {
              readBytes += chunk.length;
              if (readBytes > entry.sizeBytes) {
                throw const OnlineAudioException('size_mismatch');
              }
              return chunk;
            }),
          )
          .single;
      return readBytes == entry.sizeBytes && digest.toString() == entry.sha256;
    } on Exception {
      return false;
    }
  }

  Alarm _resolvedZone(Alarm alarm) {
    final recurrence = alarm.recurrence;
    if (recurrence.timeZone != 'local' && recurrence.timeZone != 'system') {
      return alarm;
    }
    return alarm.copyWith(
      recurrence: AlarmRecurrence(
        hour: recurrence.hour,
        minute: recurrence.minute,
        timeZone: _timeZone,
        weekdays: recurrence.weekdays,
        oneShotDate: recurrence.oneShotDate,
      ),
    );
  }

  Future<void> _buildOutbox() async {
    final db = repository.database;
    final alarms = await repository.alarms();
    final settings = await repository.settings();
    final sounds = await repository.sounds();
    final collections = await repository.collections();
    final entries = <Map<String, dynamic>>[];
    final definitions = <Map<String, dynamic>>[];
    for (final alarm in alarms) {
      final effective = alarm.overrides.resolve(settings);
      final plan = planner.plan(
        alarm: _resolvedZone(alarm),
        settings: settings,
        sounds: sounds,
        collections: collections,
        history: await repository.history(alarm.id),
        state: await repository.shuffleState(alarm.id),
      );
      await db.put('plans', alarm.id, plan.toJson());
      for (final entry in plan.entries) {
        entries.add(entry.toJson());
        // Replay needs candidate chains and per-consumption snapshots. The
        // shared 256-choice program is already stored once in the current plan;
        // copying it into every historical version would grow the archive fast.
        final archivedEntry = entry.toJson()..remove('selectionProgram');
        final version = <String, dynamic>{
          'entry': archivedEntry,
          'ringState': plan.statesAfterRing[entry.id]!.toJson(),
          'snoozeStates': (plan.statesAfterSnooze[entry.id] ?? [])
              .map((s) => s.toJson())
              .toList(),
        };
        final saved = await db.read('occurrences', entry.id);
        final versions = (saved?['versions'] as List? ?? <Object>[]).toList();
        if (versions.isEmpty ||
            jsonEncode(versions.last) != jsonEncode(version)) {
          versions.add(version);
        }
        await db.put('occurrences', entry.id, {'versions': versions});
      }
      // Include disabled definitions: native must retain their active/snoozed
      // occurrence while suppressing all further regular activations.
      definitions.add({
        ...alarm.toJson(),
        if (plan.entries.isNotEmpty) ...plan.entries.first.toJson(),
        'id': alarm.id,
        'enabled': alarm.enabled,
        'selectionProgram': plan.selectionProgram,
        'recurrence': alarm.recurrence.toJson(),
        'snoozeMinutes': effective.snoozeEnabled
            ? effective.snoozeMinutes
            : null,
        'vibration': effective.vibration,
        if (plan.entries.isEmpty) 'soundUris': [bundledFallback.uri],
        if (plan.entries.isEmpty) 'snoozeSoundUris': <Object>[],
      });
    }
    entries.sort(
      (a, b) => (a['fireAtMs'] as int).compareTo(b['fireAtMs'] as int),
    );
    await db.put('outbox', 'schedule', {
      'entries': entries,
      'alarms': definitions,
      if (_replayRevision != null) 'expectedRevision': _replayRevision,
    });
  }

  Future<void> _flushOutbox() async {
    final db = repository.database;
    for (var attempt = 0; attempt < 3; attempt++) {
      final pending = await db.read('outbox', 'schedule');
      if (pending == null) return;
      try {
        final status = await platform.schedule(
          entries: _maps(pending['entries']),
          alarms: _maps(pending['alarms']),
          expectedRevision: pending['expectedRevision'] as int?,
        );
        _nativeStatus = status;
        if (status['scheduleConflict'] == true) {
          // A native reservation/action overtook replay. Keep the saved edit but
          // rebuild its plan from newly confirmed state before publishing again.
          if (!await _replayEvents()) return;
          await repository.transaction(() async {
            await _refreshAvailability();
            await _buildOutbox();
          });
          continue;
        }
        // A transport success with denied exact permissions remains retryable.
        if (status['scheduled'] == false ||
            status['success'] == false ||
            status['exactAlarmPermission'] == false ||
            status['canScheduleExactAlarms'] == false ||
            status['exactAlarms'] == false ||
            status['authorized'] == false ||
            (status['schedulingErrors'] is List &&
                (status['schedulingErrors'] as List).isNotEmpty)) {
          _lastError = 'Native scheduling needs permission or reported failure';
          return;
        }
        await db.transaction(() async {
          await db.put('deployed', 'schedule', pending);
          await db.remove('outbox', 'schedule');
        });
        return;
      } catch (error) {
        _lastError = 'Scheduling pending retry: $error';
        return;
      }
    }
    _lastError = 'An alarm changed during scheduling; saved changes need retry';
  }

  Future<bool> _replayEvents() async {
    List<Map<String, dynamic>> events;
    try {
      // The revision must precede the event read. A concurrent native change
      // then either appears in this batch or rejects our stale publication.
      final status = await platform.status();
      _replayRevision = status['nativeRevision'] as int?;
      events = await platform.events();
    } catch (error) {
      _lastError = 'Native event replay unavailable: $error';
      return false;
    }
    final ids = <String>[];
    var complete = true;
    for (final event in events) {
      final id = event['id'];
      if (id is! String || id.isEmpty) {
        _lastError = 'Native event without an ID retained for inspection';
        complete = false;
        break;
      }
      try {
        await repository.transaction(() async {
          if (await repository.database.read('events', id) == null) {
            await _applyEvent(event);
            await repository.database.put('events', id, event);
          }
        });
        ids.add(id);
      } catch (error) {
        _lastError = 'Event $id retained for retry: $error';
        complete = false;
        // Later events must not overtake an uncommitted earlier event.
        break;
      }
    }
    if (ids.isNotEmpty) {
      try {
        // Commit confirmed history/state AND event ID before native deletion.
        await platform.acknowledge(ids);
      } catch (error) {
        _lastError = 'Event acknowledgement pending retry: $error';
      }
    }
    return complete;
  }

  Future<void> _applyEvent(Map<String, dynamic> event) async {
    final db = repository.database;
    final alarmId = event['alarmId'] as String;
    final occurrenceId = event['occurrenceId'] as String;
    final type = event['type'] as String;
    if (alarmId.isEmpty ||
        occurrenceId.isEmpty ||
        !const {
          'ring',
          'snooze',
          'dismiss',
          'fallback',
          'missed',
          'manual',
        }.contains(type)) {
      throw const FormatException('Unknown or malformed native event');
    }
    final at = DateTime.fromMillisecondsSinceEpoch(
      event['atMs'] as int,
      isUtc: true,
    );
    final alarmJson = await db.read('alarms', alarmId);
    final alarm = alarmJson == null ? null : Alarm.fromJson(alarmJson);
    final nativeState = event['shuffleState'] == null
        ? null
        : ShuffleState.fromJson(
            Map<String, dynamic>.from(event['shuffleState'] as Map),
          );
    final retainedState = event['retainedShuffleState'] == null
        ? null
        : ShuffleState.fromJson(
            Map<String, dynamic>.from(event['retainedShuffleState'] as Map),
          );
    if ((type == 'ring' || type == 'missed') &&
        alarm?.recurrence.oneShotDate != null &&
        alarm!.enabled) {
      await db.put('alarms', alarmId, alarm.copyWith(enabled: false).toJson());
    }
    if (type == 'ring') {
      final progress = await db.read('occurrence_progress', occurrenceId);
      final previousRings = progress?['rings'] as int? ?? 0;
      final cursor = event['snoozeCursor'] as int? ?? previousRings;
      final archive = await db.read('occurrences', occurrenceId);
      final versions = _maps(archive?['versions']);
      final uri = event['soundUri'] as String?;
      Map<String, dynamic>? version;
      // Old and new outbox versions coexist across a native schedule crash.
      for (final candidate in versions.reversed) {
        final entry = candidate['entry'] as Map;
        final chains = entry['snoozeSoundUris'] as List;
        final chain = cursor > 0 && chains.isNotEmpty
            ? chains[(cursor - 1) % chains.length] as List
            : entry['soundUris'] as List;
        if (uri == null || chain.firstOrNull == uri) {
          version = candidate;
          break;
        }
      }
      version ??= versions.lastOrNull;
      ShuffleState? state = retainedState ?? nativeState;
      if (state == null && version != null) {
        final snoozes = _maps(version['snoozeStates']);
        state = ShuffleState.fromJson(
          cursor > 0 && snoozes.isNotEmpty
              ? snoozes[(cursor - 1) % snoozes.length]
              : Map<String, dynamic>.from(version['ringState'] as Map),
        );
      }
      final sounds = [...await repository.sounds(), bundledFallback];
      final played = sounds.where((s) => s.uri == uri).firstOrNull;
      final soundId =
          played?.id ??
          (event['actualSoundId'] as String?) ??
          (event['selectedSoundId'] as String?) ??
          (uri == null ? state?.currentSoundId : null) ??
          'native-unresolved';
      final old = await repository.shuffleState(alarmId);
      // Native extension beyond the Dart horizon has no speculative snapshot.
      // Preserve actual playback identity without inventing unseen history.
      state ??= ShuffleState(
        currentSoundId: soundId,
        bag: old.bag.where((id) => id != soundId),
        knownPool: old.knownPool,
        lastDayKey: old.lastDayKey,
        activations: old.activations + 1,
      );
      // Native cycles a finite snooze bank; counters must never move backward.
      // Actual fallback identity also replaces the planned retained choice.
      state = ShuffleState.fromJson({
        ...state.toJson(),
        if (retainedState == null) 'currentSoundId': soundId,
        if (retainedState == null)
          'bag': state.bag.where((id) => id != soundId).toList(),
        'activations': max(
          state.activations,
          old.activations + (nativeState == null ? 1 : 0),
        ),
      });
      await db.put('shuffle', alarmId, state.toJson());
      final history = (await repository.history(alarmId)).record(
        PlaybackRecord(
          eventId: event['id'] as String,
          soundId: soundId,
          at: at,
        ),
      );
      await db.put('history', alarmId, history.toJson());
      await db.put('occurrence_progress', occurrenceId, {
        'rings': previousRings + 1,
        'lastRingEventId': event['id'],
        'lastSnoozeCursor': cursor,
        'lastSoundId': soundId,
        'lastPlaybackAtMs': at.millisecondsSinceEpoch,
      });
    } else if (type == 'fallback') {
      final progress = await db.read('occurrence_progress', occurrenceId);
      // iOS also reports fallback at preparation time. Only an observed ring
      // for this activation establishes that a subsequent fallback was heard.
      if (progress?['lastRingEventId'] == null ||
          progress?['lastSnoozeCursor'] != (event['snoozeCursor'] ?? 0) ||
          at.millisecondsSinceEpoch <
              (progress?['lastPlaybackAtMs'] as int? ?? 0)) {
        return;
      }
      final uri = event['soundUri'] as String?;
      final played = [
        ...await repository.sounds(),
        bundledFallback,
      ].where((sound) => sound.uri == uri).firstOrNull;
      final soundId =
          played?.id ??
          event['actualSoundId'] as String? ??
          nativeState?.currentSoundId ??
          'native-unresolved';
      final old = await repository.shuffleState(alarmId);
      if (retainedState != null) {
        await db.put(
          'shuffle',
          alarmId,
          ShuffleState.fromJson({
            ...retainedState.toJson(),
            'activations': max(old.activations, retainedState.activations),
          }).toJson(),
        );
      } else if (old.currentSoundId == progress!['lastSoundId']) {
        await db.put(
          'shuffle',
          alarmId,
          ShuffleState.fromJson({
            ...old.toJson(),
            'currentSoundId': soundId,
            'bag': old.bag.where((id) => id != soundId).toList(),
          }).toJson(),
        );
      }
      if (soundId != progress!['lastSoundId']) {
        final history = (await repository.history(alarmId)).record(
          PlaybackRecord(
            eventId: event['id'] as String,
            soundId: soundId,
            at: at,
          ),
        );
        await db.put('history', alarmId, history.toJson());
        await db.put('occurrence_progress', occurrenceId, {
          ...progress,
          'lastSoundId': soundId,
          'lastPlaybackAtMs': at.millisecondsSinceEpoch,
        });
      }
    } else if (type == 'dismiss' || type == 'manual') {
      if (nativeState != null) {
        await db.put('shuffle', alarmId, nativeState.toJson());
      } else if (alarm != null) {
        final selection = await _selectForAction(
          alarm,
          type == 'manual' ? SelectionTrigger.manual : SelectionTrigger.dismiss,
          at,
        );
        await db.put('shuffle', alarmId, selection.state.toJson());
      }
    }
    // Snooze is an action, not playback. A repeated same-sound fallback does
    // not duplicate history; a decoder switch after starting is actual audio.
  }

  Future<ShuffleSelection> _selectForAction(
    Alarm alarm,
    SelectionTrigger trigger,
    DateTime at,
  ) async {
    final settings = alarm.overrides.resolve(await repository.settings());
    final collections = await repository.collections();
    final collection = collections
        .where((c) => c.id == settings.collectionId)
        .firstOrNull;
    final ids = settings.collectionId == null
        ? settings.soundIds
        : collection?.soundIds ?? <String>[];
    final location = tz.getLocation(_resolvedZone(alarm).recurrence.timeZone);
    final local = tz.TZDateTime.from(at, location);
    return engine.select(
      config: settings.shuffle,
      pool: (await repository.sounds()).where((s) => ids.contains(s.id)),
      state: await repository.shuffleState(alarm.id),
      history: await repository.history(alarm.id),
      trigger: trigger,
      at: at,
      dayKey: '${local.year}-${local.month}-${local.day}',
      dailySeed: alarm.id,
    );
  }

  Future<void> _readNativeStatus() async {
    try {
      _nativeStatus = await platform.status();
    } catch (error) {
      _lastError = 'Native status unavailable: $error';
    }
  }

  Future<AlarmSnapshot> _publish() async {
    final db = repository.database;
    final alarms = await repository.alarms();
    final pending = await db.read('outbox', 'schedule');
    final deployed = pending ?? await db.read('deployed', 'schedule');
    final history = <String, PlaybackHistory>{};
    final states = <String, ShuffleState>{};
    for (final alarm in alarms) {
      history[alarm.id] = await repository.history(alarm.id);
      states[alarm.id] = await repository.shuffleState(alarm.id);
    }
    final value = AlarmSnapshot(
      alarms: alarms,
      sounds: await repository.sounds(),
      collections: await repository.collections(),
      settings: await repository.settings(),
      theme: await repository.theme(),
      timeZone: _timeZone,
      planned: _maps(deployed?['entries']).map(PlannedOccurrence.fromJson),
      history: history,
      shuffleStates: states,
      nativeStatus: _nativeStatus,
      schedulingPending: pending != null,
      lastError: _lastError,
    );
    _snapshot = value;
    _changes.add(value);
    return value;
  }

  Future<void> dispose() async {
    _disposed = true;
    await _tail;
    await _changes.close();
  }
}

List<Map<String, dynamic>> _maps(Object? value) =>
    (value as List? ?? <Object>[])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

Future<String> _deviceTimeZone() async =>
    (await FlutterTimezone.getLocalTimezone()).identifier;

Future<bool> _fileAvailable(Sound sound) async {
  if (sound.source == SoundSource.bundled) return true;
  try {
    final uri = Uri.parse(sound.uri);
    if (uri.scheme != 'file') return false;
    final file = File.fromUri(uri);
    if (!await file.exists() || await file.length() == 0) return false;
    final reader = await file.open();
    await reader.close();
    return true;
  } on FileSystemException {
    return false;
  } on FormatException {
    return false;
  }
}
