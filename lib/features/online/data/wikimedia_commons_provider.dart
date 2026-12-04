import 'dart:convert';

import '../domain/online_audio.dart';
import 'online_http.dart';

/// Keyless official Commons Action API. Results are filtered, never presumed
/// permissive just because they are hosted by Wikimedia.
class WikimediaCommonsProvider implements OnlineAudioProvider {
  WikimediaCommonsProvider(this.http);
  final OnlineHttp http;
  @override
  String get id => 'wikimedia-commons';
  @override
  Set<String> get mediaHosts => const {'upload.wikimedia.org'};
  @override
  Set<String> get sourceHosts => const {'commons.wikimedia.org'};

  @override
  Future<List<OnlineTrack>> search(
    String query, {
    int limit = 10,
    OnlineCancellation? cancellation,
  }) async {
    if (query.trim().isEmpty || query.length > 200 || limit < 1 || limit > 10) {
      throw ArgumentError('Search needs 1–200 characters and a limit of 1–10');
    }
    final response = await http.get(
      Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'formatversion': '2',
        'generator': 'search',
        'gsrsearch': '${query.trim()} filetype:audio',
        'gsrnamespace': '6',
        'gsrlimit': '$limit',
        'prop': 'imageinfo',
        'iilimit': '1',
        'iiprop': 'url|size|mime|mediatype|extmetadata',
        'iiextmetadatalanguage': 'en',
        'iiextmetadatafilter':
            'LicenseShortName|LicenseUrl|Artist|Credit|Attribution',
        'maxlag': '5',
      }),
      hosts: sourceHosts,
      maxBytes: 512 * 1024,
      cancellation: cancellation,
    );
    try {
      final root =
          jsonDecode(utf8.decode(response.bytes)) as Map<String, dynamic>;
      if (root.containsKey('error')) {
        throw const OnlineAudioException('provider_error');
      }
      final queryResult = root['query'] as Map<String, dynamic>?;
      final pages = queryResult?['pages'] as List<dynamic>? ?? const [];
      final tracks = <OnlineTrack>[];
      final seen = <String>{};
      for (final value in pages.take(limit)) {
        final track = _parse(value);
        if (track != null && seen.add(track.id)) tracks.add(track);
      }
      return tracks;
    } on OnlineAudioException {
      rethrow;
    } on FormatException {
      throw const OnlineAudioException('invalid_metadata');
    } on TypeError {
      throw const OnlineAudioException('invalid_metadata');
    }
  }

  OnlineTrack? _parse(Object? value) {
    try {
      final page = value as Map<String, dynamic>;
      if (page['ns'] != 6 || page['missing'] == true) return null;
      final info =
          (page['imageinfo'] as List<dynamic>).first as Map<String, dynamic>;
      if (info['mediatype'] != 'AUDIO') return null;
      final mime = (info['mime'] as String).toLowerCase();
      if (!onlineAudioExtensions.containsKey(mime)) return null;
      final metadata = info['extmetadata'] as Map<String, dynamic>;
      String field(String key) {
        final entry = metadata[key] as Map<String, dynamic>?;
        return entry?['value'] as String? ?? '';
      }

      final license = OnlineLicense(
        name: _plain(field('LicenseShortName')),
        url: Uri.parse(field('LicenseUrl')),
        artist: _plain(field('Artist')),
        credit: _plain('${field('Credit')} ${field('Attribution')}'),
      );
      final download = Uri.parse(info['url'] as String);
      final source = Uri.parse(info['descriptionurl'] as String);
      final size = info['size'] as int;
      final title = _plain(page['title'] as String);
      final pageId = page['pageid'] as int;
      if (!license.permitted ||
          !trustedHttps(download, mediaHosts) ||
          !trustedHttps(source, sourceHosts) ||
          size < 1 ||
          pageId < 1 ||
          title.isEmpty) {
        return null;
      }
      return OnlineTrack(
        providerId: id,
        id: '$pageId',
        title: title,
        downloadUrl: download,
        sourceUrl: source,
        license: license,
        mimeType: mime,
        sizeBytes: size,
      );
    } on Object {
      // One malformed item must not discard other valid search results.
      return null;
    }
  }
}

/// Metadata is display-only plain text; never render remote HTML. Entity
/// decoding happens before stripping tags so encoded tags cannot be reactivated.
String _plain(String value) {
  var text = value.replaceAllMapped(RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);'), (
    match,
  ) {
    final code = match[1]!;
    final number = int.tryParse(
      code.startsWith('x') ? code.substring(1) : code,
      radix: code.startsWith('x') ? 16 : 10,
    );
    return number != null && number > 0 && number <= 0x10ffff
        ? String.fromCharCode(number)
        : '';
  });
  for (final pair in const {
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&#39;': "'",
    '&amp;': '&',
  }.entries) {
    text = text.replaceAll(pair.key, pair.value);
  }
  text = text
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text.length > 2000 ? text.substring(0, 2000) : text;
}
