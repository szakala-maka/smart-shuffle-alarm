import 'package:flutter/services.dart';

typedef Json = Map<String, dynamic>;

abstract interface class AlarmPlatform {
  Future<Json> status();
  Future<Json> schedule({
    required List<Json> entries,
    required List<Json> alarms,
    int? expectedRevision,
  });
  Future<List<Json>> events();
  Future<void> acknowledge(List<String> ids);
  Future<Json> requestPermissions();
  Future<void> snooze(String alarmId);
  Future<void> dismiss(String alarmId);
  Future<void> openSettings(String method);
}

class MethodChannelAlarmPlatform implements AlarmPlatform {
  const MethodChannelAlarmPlatform({
    this.channel = const MethodChannel('org.smartshuffle/alarm'),
  });
  final MethodChannel channel;

  Future<Json> _map(String method, [Json? arguments]) async {
    final value = await channel.invokeMapMethod<String, dynamic>(
      method,
      arguments,
    );
    return value ?? <String, dynamic>{};
  }

  @override
  Future<Json> status() => _map('status');

  @override
  Future<Json> schedule({
    required List<Json> entries,
    required List<Json> alarms,
    int? expectedRevision,
  }) => _map('schedule', {
    'entries': entries,
    'alarms': alarms,
    'expectedRevision': ?expectedRevision,
  });

  @override
  Future<List<Json>> events() async {
    final result = await channel.invokeListMethod<Object?>('events');
    return (result ?? const <Object?>[])
        .map((e) => Map<String, dynamic>.from(e! as Map))
        .toList();
  }

  @override
  Future<void> acknowledge(List<String> ids) =>
      channel.invokeMethod<void>('ackEvents', {'ids': ids});

  @override
  Future<Json> requestPermissions() => _map('requestPermissions');

  @override
  Future<void> snooze(String alarmId) =>
      channel.invokeMethod<void>('snooze', {'alarmId': alarmId});

  @override
  Future<void> dismiss(String alarmId) =>
      channel.invokeMethod<void>('dismiss', {'alarmId': alarmId});

  @override
  Future<void> openSettings(String method) {
    if (!const {
      'openBatterySettings',
      'openExactAlarmSettings',
      'openNotificationSettings',
      'openFullScreenSettings',
    }.contains(method)) {
      throw ArgumentError.value(method, 'method');
    }
    return channel.invokeMethod<void>(method);
  }
}
