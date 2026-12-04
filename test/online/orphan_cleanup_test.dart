import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

void main() {
  test(
    'orphan sweep retains referenced, active-stage and unknown files',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'online-orphan-test-',
      );
      final files = LocalOnlineAudioFiles(directory);
      final keep = 'online-${'a' * 64}-${'b' * 64}.wav';
      final orphan = 'online-${'c' * 64}-${'d' * 64}.wav';
      try {
        await File('${directory.path}/$keep').writeAsBytes([1]);
        await File('${directory.path}/$orphan').writeAsBytes([2]);
        final unknown = File('${directory.path}/user-note.txt');
        await unknown.writeAsString('keep');
        final abandoned = Directory('${directory.path}/.staging-old123');
        await abandoned.create();
        await File('${abandoned.path}/audio.wav').writeAsBytes([3]);
        final active = await files.stage([4], 'wav');
        await files.reconcileOrphans({keep});
        expect(await File('${directory.path}/$keep').exists(), isTrue);
        expect(await File('${directory.path}/$orphan').exists(), isFalse);
        expect(await unknown.exists(), isTrue);
        expect(await abandoned.exists(), isFalse);
        expect(await File(active).exists(), isTrue);
        await files.discard(active);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
