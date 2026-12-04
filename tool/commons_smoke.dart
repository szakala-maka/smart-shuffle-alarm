import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:smart_shuffle_alarm/features/online/data/online_http.dart';
import 'package:smart_shuffle_alarm/features/online/data/wikimedia_commons_provider.dart';
import 'package:smart_shuffle_alarm/features/online/domain/online_audio.dart';

Future<void> main(List<String> arguments) async {
  final client = http.Client();
  try {
    final query = [...arguments];
    Directory? destination;
    if (query.isNotEmpty && query.first == '--download') {
      if (query.length < 2) throw ArgumentError('Supply a download directory');
      destination = Directory(query[1]);
      query.removeRange(0, 2);
    }
    final transport = OnlineHttp(
      client: client,
      userAgent: 'SmartShuffleAlarm/0.1.0 (https://github.com/szakala-maka/smart-shuffle-alarm)',
    );
    final provider = WikimediaCommonsProvider(transport);
    final tracks = await provider.search(
      query.isEmpty ? 'bird' : query.join(' '),
    );
    // CLI verification evidence, not application logging or telemetry.
    // ignore: avoid_print
    print(
      'Live Commons search succeeded; ${tracks.length} compatible, licensed results.',
    );
    for (final track in tracks) {
      if (!track.license.permitted) throw StateError('Unlicensed result');
    }
    if (destination != null) {
      final candidates =
          tracks
              .where((track) => (track.sizeBytes ?? 0) <= 20 * 1024 * 1024)
              .toList()
            ..sort((a, b) => (a.sizeBytes ?? 0).compareTo(b.sizeBytes ?? 0));
      if (candidates.isEmpty) throw StateError('No bounded audio result');
      final track = candidates.first;
      final response = await transport.get(
        track.downloadUrl,
        hosts: provider.mediaHosts,
        maxBytes: 20 * 1024 * 1024,
      );
      if (!onlineAudioExtensions.containsKey(response.contentType) ||
          track.sizeBytes != null && response.bytes.length != track.sizeBytes) {
        throw StateError('Audio content type or size mismatch');
      }
      final digest = sha256.convert(response.bytes).toString();
      if (track.expectedSha256 != null &&
          track.expectedSha256!.toLowerCase() != digest) {
        throw StateError('Audio checksum mismatch');
      }
      await destination.create(recursive: true);
      final file = File(
        p.join(
          destination.path,
          '$digest.${onlineAudioExtensions[track.mimeType]}',
        ),
      );
      await file.writeAsBytes(response.bytes, flush: true);
      await File('${file.path}.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          'track': track.toJson(),
          'attribution': track.attribution,
          'sha256': digest,
          'sizeBytes': response.bytes.length,
        }),
      );
      // Transport evidence only; use a real decoder to verify this local file.
      // ignore: avoid_print
      print('Downloaded licensed audio to ${file.path}');
    }
  } finally {
    client.close();
  }
}
