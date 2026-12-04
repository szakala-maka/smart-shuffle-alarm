import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/sound.dart';

class SoundImportException implements Exception {
  const SoundImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A system picker grants this read source; only our private copy is retained.
class PickedSound {
  const PickedSound({
    required this.name,
    required this.size,
    this.path,
    this.bytes,
  });
  final String name;
  final int size;
  final String? path;
  final Stream<List<int>>? bytes;
}

typedef SoundPicker = Future<PickedSound?> Function();
typedef SoundDecoder = Future<Duration?> Function(String path);

class SoundImporter {
  SoundImporter({
    SoundPicker? picker,
    SoundDecoder? decoder,
    Future<Directory> Function()? directory,
    this.maximumBytes = 50 * 1024 * 1024,
  }) : picker = picker ?? _pick,
       decoder = decoder ?? _validateAudio,
       directory = directory ?? getApplicationSupportDirectory {
    if (maximumBytes < 1) {
      throw ArgumentError.value(maximumBytes, 'maximumBytes');
    }
  }

  static const extensions = ['mp3', 'wav', 'm4a', 'aac'];
  final SoundPicker picker;
  final SoundDecoder decoder;
  final Future<Directory> Function() directory;
  final int maximumBytes;

  /// Null means user cancellation. Register the returned Sound with AlarmService.
  /// A failed import never leaves a partial file or touches the picked source.
  Future<Sound?> importSound() async {
    final selected = await picker();
    if (selected == null) return null;
    final extension = p
        .extension(selected.name)
        .toLowerCase()
        .replaceFirst('.', '');
    if (!extensions.contains(extension)) {
      throw const SoundImportException('Choose an MP3, WAV, M4A, or AAC file.');
    }
    if (selected.size <= 0 || selected.size > maximumBytes) {
      throw SoundImportException(
        'Audio must contain 1 to $maximumBytes bytes.',
      );
    }
    final source =
        selected.bytes ??
        (selected.path == null ? null : File(selected.path!).openRead());
    if (source == null) {
      throw const SoundImportException('The selected audio cannot be read.');
    }
    final parent = Directory(
      p.join((await directory()).path, 'imported_sounds'),
    );
    await parent.create(recursive: true);
    final random = Random.secure();
    final token = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final id = 'imported-$token';
    final temporary = File(p.join(parent.path, '$id.partial.$extension'));
    final destination = File(p.join(parent.path, '$id.$extension'));
    RandomAccessFile? writer;
    try {
      writer = await temporary.open(mode: FileMode.writeOnly);
      var copied = 0;
      await for (final chunk in source) {
        copied += chunk.length;
        if (copied > maximumBytes || copied > selected.size) {
          throw const SoundImportException(
            'The selected file exceeds its size limit.',
          );
        }
        await writer.writeFrom(chunk);
      }
      await writer.flush();
      await writer.close();
      writer = null;
      if (copied == 0 || copied != selected.size) {
        throw const SoundImportException(
          'The selected file is empty or incomplete.',
        );
      }
      final duration = await decoder(temporary.path);
      if (duration == null || duration <= Duration.zero) {
        throw const SoundImportException('This audio cannot be decoded.');
      }
      await temporary.rename(destination.path);
      return Sound(
        id: id,
        name: p.basenameWithoutExtension(selected.name),
        uri: destination.uri.toString(),
        source: SoundSource.imported,
      );
    } catch (error) {
      if (writer != null) await writer.close();
      if (await temporary.exists()) await temporary.delete();
      if (await destination.exists()) await destination.delete();
      if (error is SoundImportException) rethrow;
      throw SoundImportException('The audio could not be imported: $error');
    }
  }
}

Future<PickedSound?> _pick() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: SoundImporter.extensions,
    allowMultiple: false,
    withData: false,
    withReadStream: true,
  );
  if (result == null || result.files.isEmpty) return null;
  final file = result.files.single;
  return PickedSound(
    name: file.name,
    size: file.size,
    path: file.path,
    bytes: file.readStream,
  );
}

Future<Duration?> _validateAudio(String path) async {
  final player = AudioPlayer();
  try {
    // Platform decoder opens and prepares the private copy; no audible playback.
    return await player.setFilePath(path);
  } finally {
    await player.dispose();
  }
}
