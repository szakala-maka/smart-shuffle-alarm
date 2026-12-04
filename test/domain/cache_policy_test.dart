import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/features/audio/domain/cache_policy.dart';

void main() {
  CachedSound file(
    String id,
    int age, {
    int size = 10,
    bool pinned = false,
    bool verified = true,
    bool played = false,
  }) => CachedSound(
    id: id,
    sizeBytes: size,
    lastAccess: DateTime.utc(2026, 12, 4).subtract(Duration(days: age)),
    pinned: pinned,
    verified: verified,
    played: played,
  );
  test('LRU eviction has deterministic ties and protects planned and pinned sounds', () {
    final result = CachePolicy(maxBytes: 25).evict(
      [
        file('new', 0),
        file('old', 5),
        file('pin', 8, pinned: true),
        file('planned', 9),
      ],
      protectedIds: {'planned'},
    );
    expect(result.soundIds, ['old', 'new']);
    expect(result.remainingBytes, 20);
    expect(result.withinBudget, isTrue);
  });
  test('invalid and excluded played entries removed before valid LRU, even below budget', () {
    final result = CachePolicy(maxBytes: 100, excludePlayed: true).evict([
      file('valid', 20),
      file('played', 0, played: true),
      file('bad', 0, verified: false),
    ]);
    expect(result.soundIds, ['bad', 'played']);
    expect(result.remainingBytes, 10);
  });
  test('protected oversize is reported without deleting scheduled audio', () {
    final result = CachePolicy(maxBytes: 1)
        .evict([file('pinned', 0, pinned: true)]);
    expect(result.soundIds, isEmpty);
    expect(result.withinBudget, isFalse);
  });
  test('input errors and configuration JSON', () {
    expect(() => CachePolicy(maxBytes: -1), throwsArgumentError);
    expect(
      () =>
          CachePolicy(maxBytes: 0)
              .evict([file('duplicate', 0), file('duplicate', 1)]),
      throwsArgumentError,
    );
    final policy = CachePolicy(maxBytes: 100, excludePlayed: true);
    expect(CachePolicy.fromJson(policy.toJson()).toJson(), policy.toJson());
    expect(
      CachedSound.fromJson(file('id', 1).toJson()).toJson(),
      file('id', 1).toJson(),
    );
  });
}
