import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/utils/platform_env.dart';
import 'package:sonora/features/player/data/sonora_audio_handler.dart';

void main() {
  group('Windows drive-letter URI/path detection', () {
    test('treats Windows drive-letter paths as local files, not URIs', () {
      expect(
        SonoraAudioHandler.isWindowsDrivePath(r'C:\Users\rafi\Music\song.mp3'),
        isTrue,
      );
      expect(
        SonoraAudioHandler.isWindowsDrivePath(r'D:/Music/track.flac'),
        isTrue,
      );
      expect(
        SonoraAudioHandler.shouldLoadAsUri(r'C:\Users\rafi\Music\song.mp3'),
        isFalse,
      );
      expect(
        SonoraAudioHandler.shouldLoadAsUri(r'D:/Music/track.flac'),
        isFalse,
      );
      expect(
        SonoraAudioHandler.shouldLoadAsUri(r'C:\song.mp3', isUri: true),
        isFalse,
      );
    });

    test('treats UNC and file:// paths as local files', () {
      expect(
        SonoraAudioHandler.shouldLoadAsUri(r'\\server\share\song.wav'),
        isFalse,
      );
      expect(
        SonoraAudioHandler.shouldLoadAsUri('file:///Users/rafi/song.mp3'),
        isFalse,
      );
    });

    test('treats http, https, and content:// as URIs', () {
      expect(
        SonoraAudioHandler.shouldLoadAsUri('https://example.com/stream.mp3'),
        isTrue,
      );
      expect(
        SonoraAudioHandler.shouldLoadAsUri('http://example.com/stream.mp3'),
        isTrue,
      );
      expect(
        SonoraAudioHandler.shouldLoadAsUri(
          'content://media/external/audio/media/42',
        ),
        isTrue,
      );
    });
  });

  group('platform_env IO abstraction', () {
    test('reports test environment and file existence accurately', () async {
      expect(isFlutterTest, isTrue);
      expect(isWeb, isFalse);
      expect(isNetworkException(const SocketException('offline')), isTrue);
      expect(isNetworkException(const FormatException('bad')), isFalse);

      final tempFile = File(
        '${Directory.systemTemp.path}/sonora_phase0_env_test_${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await tempFile.writeAsString('ok');
      addTearDown(() async {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      });

      expect(localFileExistsSync(tempFile.path), isTrue);
      expect(await localFileExists(tempFile.path), isTrue);
      expect(localFileExistsSync('${tempFile.path}.missing'), isFalse);
    });
  });
}
