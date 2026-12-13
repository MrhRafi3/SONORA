import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/features/player/data/sonora_audio_handler.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/shared/widgets/sonora_artwork.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage C — SonoraArtwork Remote HTTPS & Priority', () {
    testWidgets(
      'prioritizes local artworkPath over artworkUrl when both are provided',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SonoraArtwork(
                size: 120,
                artworkPath: '/tmp/local_cover.jpg',
                artworkUrl: 'https://cdn.example.com/remote_cover.jpg',
              ),
            ),
          ),
        );

        final imageFinder = find.byType(Image);
        expect(imageFinder, findsOneWidget);
        final imageWidget = tester.widget<Image>(imageFinder);
        expect(imageWidget.image, isA<ResizeImage>());
        final resized = imageWidget.image as ResizeImage;
        expect(resized.imageProvider, isA<FileImage>());
        expect(
          (resized.imageProvider as FileImage).file.path,
          equals('/tmp/local_cover.jpg'),
        );
      },
    );

    testWidgets(
      'uses Image.network for valid HTTPS artworkUrl and falls back to vinyl on error',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SonoraArtwork(
                size: 120,
                artworkUrl: 'https://cdn.example.com/remote_cover.jpg',
              ),
            ),
          ),
        );

        final imageFinder = find.byType(Image);
        expect(imageFinder, findsOneWidget);
        final imageWidget = tester.widget<Image>(imageFinder);
        expect(imageWidget.image, isA<ResizeImage>());
        final resized = imageWidget.image as ResizeImage;
        expect(resized.imageProvider, isA<NetworkImage>());
        expect(
          (resized.imageProvider as NetworkImage).url,
          equals('https://cdn.example.com/remote_cover.jpg'),
        );

        // Flutter test HttpClient returns HTTP 400 -> triggers errorBuilder -> procedural vinyl
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'rejects non-HTTPS or malformed artworkUrl and renders procedural vinyl directly',
      (tester) async {
        for (final badUrl in [
          'http://insecure.example.com/cover.jpg',
          'file:///tmp/cover.jpg',
          'not a valid url',
          '   ',
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(body: SonoraArtwork(size: 96, artworkUrl: badUrl)),
            ),
          );

          expect(find.byType(Image), findsNothing);
          expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
        }
      },
    );
  });

  group('Stage C — SonoraAudioHandler.trackToMediaItem Notification Art', () {
    late SonoraAudioHandler handler;

    setUp(() {
      handler = SonoraAudioHandler();
    });

    tearDown(() async {
      await handler.disposeHandler();
    });

    test('prioritizes local artworkPath over HTTPS artworkUrl', () {
      const track = UiTrack(
        id: 'local-with-both',
        title: 'Local Master',
        artist: 'Artist',
        album: 'Album',
        duration: Duration(minutes: 4),
        audioFormat: 'FLAC',
        artworkPath: '/storage/emulated/0/Music/cover.jpg',
        artworkUrl: 'https://cdn.example.com/cover.jpg',
      );

      final item = handler.trackToMediaItem(track);
      expect(
        item.artUri,
        equals(Uri.file('/storage/emulated/0/Music/cover.jpg')),
      );
    });

    test('uses HTTPS artworkUrl when no local artworkPath exists', () {
      const track = UiTrack(
        id: 'remote:audius:trk_99',
        title: 'Online Track',
        artist: 'Remote Artist',
        album: 'Single',
        duration: Duration(minutes: 3, seconds: 30),
        audioFormat: 'MP3',
        providerId: 'audius',
        externalId: 'trk_99',
        artworkUrl: 'https://cdn.example.com/art_99.jpg',
      );

      final item = handler.trackToMediaItem(track);
      expect(
        item.artUri,
        equals(Uri.parse('https://cdn.example.com/art_99.jpg')),
      );
    });

    test(
      'leaves artUri null for insecure http://, empty, or malformed artworkUrl',
      () {
        for (final badUrl in [
          'http://cdn.example.com/art.jpg',
          '',
          '   ',
          '://bad-uri',
        ]) {
          final track = UiTrack(
            id: 'remote:audius:bad',
            title: 'Track',
            artist: 'Artist',
            album: 'Album',
            duration: const Duration(minutes: 3),
            audioFormat: 'MP3',
            artworkUrl: badUrl,
          );
          final item = handler.trackToMediaItem(track);
          expect(item.artUri, isNull, reason: 'Expected null for "$badUrl"');
        }
      },
    );
  });
}
