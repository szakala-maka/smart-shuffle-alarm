import 'package:just_audio/just_audio.dart';

import '../domain/sound.dart';

/// Preview uses media playback; native alarm playback remains independent.
class SoundPreviewService {
  SoundPreviewService({AudioPlayer? player})
    : _player = player ?? AudioPlayer();
  final AudioPlayer _player;
  int _generation = 0;

  Stream<PlayerState> get playerState => _player.playerStateStream;

  /// Resolves when playback ends/stops. Caller can display decoder errors.
  Future<void> play(Sound sound) async {
    if (!sound.available) throw StateError('Sound is unavailable');
    final generation = ++_generation;
    await _player.stop();
    if (generation != _generation) return;
    final uri = Uri.parse(sound.uri);
    if (uri.scheme == 'asset') {
      await _player.setAsset('assets${uri.path}');
    } else if (uri.scheme == 'file') {
      await _player.setFilePath(uri.toFilePath());
    } else {
      throw ArgumentError('Only bundled and local audio can be previewed');
    }
    if (generation == _generation) await _player.play();
  }

  Future<void> stop() async {
    _generation++;
    await _player.stop();
  }

  Future<void> dispose() async {
    _generation++;
    await _player.dispose();
  }
}
