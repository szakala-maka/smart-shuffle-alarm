import 'package:http/http.dart' as http;
import 'package:smart_shuffle_alarm/features/online/data/online_http.dart';
import 'package:smart_shuffle_alarm/features/online/data/wikimedia_commons_provider.dart';

Future<void> main(List<String> arguments) async {
  final client = http.Client();
  try {
    final provider = WikimediaCommonsProvider(
      OnlineHttp(
        client: client,
        userAgent: 'SmartShuffleAlarm/0.1.0 (https://github.com/szakala-maka/smart-shuffle-alarm)',
      ),
    );
    final tracks = await provider.search(
      arguments.isEmpty ? 'bird' : arguments.join(' '),
    );
    // CLI verification evidence, not application logging or telemetry.
    // ignore: avoid_print
    print(
      'Live Commons search succeeded; ${tracks.length} compatible, licensed results.',
    );
    for (final track in tracks) {
      if (!track.license.permitted) throw StateError('Unlicensed result');
    }
  } finally {
    client.close();
  }
}
