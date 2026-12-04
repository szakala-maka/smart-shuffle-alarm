enum SoundSource { bundled, imported, deviceLibrary, onlineCache }

/// File availability is supplied by the data layer; the domain never touches IO.
class Sound {
  Sound({
    required this.id,
    required this.name,
    required this.uri,
    this.source = SoundSource.imported,
    this.available = true,
    this.weight = 1,
    this.attribution,
  }) {
    if (id.isEmpty || uri.isEmpty || !weight.isFinite || weight < 0) {
      throw ArgumentError(
        'Sound needs an id, URI, and finite nonnegative weight',
      );
    }
  }
  final String id;
  final String name;
  final String uri;
  final SoundSource source;
  final bool available;
  final double weight;
  final String? attribution;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'uri': uri,
    'source': source.name,
    'available': available,
    'weight': weight,
    'attribution': attribution,
  };
  factory Sound.fromJson(Map<String, dynamic> json) => Sound(
    id: json['id'] as String,
    name: json['name'] as String,
    uri: json['uri'] as String,
    source: SoundSource.values.byName(json['source'] as String),
    available: json['available'] as bool? ?? true,
    weight: (json['weight'] as num?)?.toDouble() ?? 1,
    attribution: json['attribution'] as String?,
  );
}

class SoundCollection {
  SoundCollection({
    required this.id,
    required this.name,
    Iterable<String> soundIds = const [],
  }) : soundIds = List.unmodifiable(soundIds);
  final String id;
  final String name;
  final List<String> soundIds;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'soundIds': soundIds,
  };
  factory SoundCollection.fromJson(Map<String, dynamic> json) =>
      SoundCollection(
        id: json['id'] as String,
        name: json['name'] as String,
        soundIds: (json['soundIds'] as List).cast<String>(),
      );
}

/// Must be bundled by both platforms; always the final native fallback.
final bundledFallback = Sound(
  id: 'bundled-fallback',
  name: 'Gentle alarm',
  uri: 'asset:///sounds/fallback.wav',
  source: SoundSource.bundled,
);
