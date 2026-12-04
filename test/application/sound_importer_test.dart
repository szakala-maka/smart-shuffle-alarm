import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/features/audio/data/sound_importer.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sound-import-test-');
  });
  tearDown(() => directory.delete(recursive: true));

  test('cancel does not create files', () async {
    final importer = SoundImporter(
      picker: () async => null,
      directory: () async => directory,
    );
    expect(await importer.importSound(), isNull);
    expect(await directory.list().toList(), isEmpty);
  });

  test(
    'copies bounded stream, validates owned copy then returns private URI',
    () async {
      String? decoded;
      final importer = SoundImporter(
        picker: () async => PickedSound(
          name: '../Alarm.WAV',
          size: 4,
          bytes: Stream.value([1, 2, 3, 4]),
        ),
        directory: () async => directory,
        decoder: (path) async {
          decoded = path;
          expect(await File(path).readAsBytes(), [1, 2, 3, 4]);
          return const Duration(seconds: 1);
        },
      );
      final result = (await importer.importSound())!;
      expect(result.name, 'Alarm');
      expect(await File.fromUri(Uri.parse(result.uri)).readAsBytes(), [
        1,
        2,
        3,
        4,
      ]);
      expect(await File(decoded!).exists(), false);
      expect(
        await directory.list(recursive: true).where((e) => e is File).length,
        1,
      );
    },
  );

  test(
    'rejects unsupported, empty and oversized metadata before decode',
    () async {
      for (final selected in const [
        PickedSound(name: 'audio.exe', size: 4),
        PickedSound(name: 'empty.wav', size: 0),
        PickedSound(name: 'large.mp3', size: 11),
      ]) {
        final importer = SoundImporter(
          picker: () async => selected,
          maximumBytes: 10,
          directory: () async => directory,
          decoder: (_) async => fail('Decoder should not run'),
        );
        await expectLater(
          importer.importSound(),
          throwsA(isA<SoundImportException>()),
        );
      }
      expect(await directory.list().toList(), isEmpty);
    },
  );

  test(
    'decoder failure, partial read and oversized stream clean partial files',
    () async {
      final cases = [
        PickedSound(
          name: 'bad.wav',
          size: 4,
          bytes: Stream.value([1, 2, 3, 4]),
        ),
        PickedSound(name: 'partial.wav', size: 4, bytes: Stream.value([1, 2])),
        PickedSound(
          name: 'large.wav',
          size: 4,
          bytes: Stream.value([1, 2, 3, 4, 5]),
        ),
        PickedSound(
          name: 'unreadable.wav',
          size: 4,
          bytes: Stream<List<int>>.error(
            const FileSystemException('Access denied'),
          ),
        ),
      ];
      for (final selected in cases) {
        final importer = SoundImporter(
          picker: () async => selected,
          directory: () async => directory,
          decoder: (_) async =>
              throw const FormatException('Unsupported codec'),
        );
        await expectLater(
          importer.importSound(),
          throwsA(isA<SoundImportException>()),
        );
        expect(
          await directory
              .list(recursive: true)
              .where((e) => e is File)
              .toList(),
          isEmpty,
        );
      }
    },
  );
}
