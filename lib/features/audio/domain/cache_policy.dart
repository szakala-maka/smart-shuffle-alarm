class CachedSound {
  CachedSound({
    required this.id,
    required this.sizeBytes,
    required this.lastAccess,
    this.pinned = false,
    this.verified = true,
    this.played = false,
  }) {
    if (sizeBytes < 0) throw ArgumentError.value(sizeBytes, 'sizeBytes');
  }
  final String id;
  final int sizeBytes;
  final DateTime lastAccess;
  final bool pinned;
  final bool verified;
  final bool played;
  Map<String, dynamic> toJson() => {
    'id': id,
    'sizeBytes': sizeBytes,
    'lastAccessMs': lastAccess.millisecondsSinceEpoch,
    'pinned': pinned,
    'verified': verified,
    'played': played,
  };
  factory CachedSound.fromJson(Map<String, dynamic> json) => CachedSound(
    id: json['id'] as String,
    sizeBytes: json['sizeBytes'] as int,
    lastAccess: DateTime.fromMillisecondsSinceEpoch(
      json['lastAccessMs'] as int,
      isUtc: true,
    ),
    pinned: json['pinned'] as bool? ?? false,
    verified: json['verified'] as bool? ?? true,
    played: json['played'] as bool? ?? false,
  );
}

class CacheEviction {
  CacheEviction(Iterable<String> ids, this.remainingBytes, this.withinBudget)
    : soundIds = List.unmodifiable(ids);
  final List<String> soundIds;
  final int remainingBytes;

  /// False if protected files alone exceed the budget; never delete scheduled audio.
  final bool withinBudget;
}

class CachePolicy {
  CachePolicy({required this.maxBytes, this.excludePlayed = false}) {
    if (maxBytes < 0) throw ArgumentError.value(maxBytes, 'maxBytes');
  }
  final int maxBytes;
  final bool excludePlayed;
  Map<String, dynamic> toJson() => {
    'maxBytes': maxBytes,
    'excludePlayed': excludePlayed,
  };
  factory CachePolicy.fromJson(Map<String, dynamic> json) => CachePolicy(
    maxBytes: json['maxBytes'] as int,
    excludePlayed: json['excludePlayed'] as bool? ?? false,
  );
  CacheEviction evict(
    Iterable<CachedSound> files, {
    Set<String> protectedIds = const {},
  }) {
    final unique = <String, CachedSound>{};
    for (final file in files) {
      if (unique.containsKey(file.id)) {
        throw ArgumentError('Duplicate cache id: ${file.id}');
      }
      unique[file.id] = file;
    }
    var bytes = unique.values.fold(0, (total, file) => total + file.sizeBytes);
    final candidates =
        unique.values
            .where((f) => !f.pinned && !protectedIds.contains(f.id))
            .toList()
          ..sort((a, b) {
            int priority(CachedSound file) => !file.verified
                ? 0
                : excludePlayed && file.played
                ? 1
                : 2;
            final rank = priority(a).compareTo(priority(b));
            if (rank != 0) return rank;
            final access = a.lastAccess.compareTo(b.lastAccess);
            return access != 0 ? access : a.id.compareTo(b.id);
          });
    final deleted = <String>[];
    for (final file in candidates) {
      if (!file.verified || excludePlayed && file.played || bytes > maxBytes) {
        deleted.add(file.id);
        bytes -= file.sizeBytes;
      }
    }
    return CacheEviction(deleted, bytes, bytes <= maxBytes);
  }
}
