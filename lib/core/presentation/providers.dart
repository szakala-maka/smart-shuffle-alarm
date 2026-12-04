import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/alarm_database.dart';
import '../platform/alarm_platform.dart';
import '../../features/alarms/application/application.dart';
import '../../features/audio/data/sound_importer.dart';
import '../../features/audio/data/sound_preview_service.dart';
import '../../features/online/application/cache_aware_alarm_platform.dart';

/// Override this provider for host tests or a different persistence backend.
/// The default service and database live for the lifetime of the app scope.
final alarmServiceProvider = Provider<AlarmService>((ref) {
  final database = AlarmDatabase.open();
  final service = AlarmService(
    repository: AlarmRepository(database),
    platform: CacheAwareAlarmPlatform(
      inner: const MethodChannelAlarmPlatform(),
      database: database,
    ),
  );
  ref.onDispose(() {
    unawaited(service.dispose().then((_) => database.close()));
  });
  return service;
});

/// Subscribe before initialization so no committed update can be missed.
/// Invalidating this provider retries startup using the same service.
final alarmSnapshotProvider = StreamProvider<AlarmSnapshot>((ref) {
  final service = ref.watch(alarmServiceProvider);
  final controller = StreamController<AlarmSnapshot>();
  final subscription = service.snapshots.listen(
    controller.add,
    onError: controller.addError,
  );
  unawaited(
    service.initialize().then(
      (snapshot) {
        if (!controller.isClosed) controller.add(snapshot);
      },
      onError: (Object error, StackTrace stack) {
        if (!controller.isClosed) controller.addError(error, stack);
      },
    ),
  );
  ref.onDispose(() {
    unawaited(subscription.cancel());
    unawaited(controller.close());
  });
  return controller.stream;
}, dependencies: [alarmServiceProvider]);

final soundImporterProvider = Provider<SoundImporter>((ref) => SoundImporter());

final soundPreviewProvider = Provider<SoundPreviewService>((ref) {
  final preview = SoundPreviewService();
  ref.onDispose(() => unawaited(preview.dispose()));
  return preview;
});
