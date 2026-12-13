import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/data/sonora_audio_handler.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage B — MediaSourceRef & RemoteTrack', () {
    test(
      'LocalMediaSource and RemoteMediaSource value equality & canonicalId',
      () {
        const localA = LocalMediaSource(
          filePath: '/music/song.flac',
          contentUri: 'content://media/external/audio/media/10',
        );
        const localB = LocalMediaSource(
          filePath: '/music/song.flac',
          contentUri: 'content://media/external/audio/media/10',
        );
        const localC = LocalMediaSource(filePath: '/music/other.flac');

        expect(localA, equals(localB));
        expect(localA.hashCode, equals(localB.hashCode));
        expect(localA, isNot(equals(localC)));

        const remoteA = RemoteMediaSource(
          providerId: 'audius',
          externalId: 'trk_123',
        );
        const remoteB = RemoteMediaSource(
          providerId: 'audius',
          externalId: 'trk_123',
        );
        const remoteLive = RemoteMediaSource(
          providerId: 'audius',
          externalId: 'trk_123',
          isLiveStream: true,
        );

        expect(remoteA, equals(remoteB));
        expect(remoteA.hashCode, equals(remoteB.hashCode));
        expect(remoteA.canonicalId, equals('remote:audius:trk_123'));
        expect(remoteA, isNot(equals(remoteLive)));
      },
    );

    test('RemoteTrack projects to UiTrack without temporary stream URLs', () {
      const remote = RemoteTrack(
        providerId: 'audius',
        externalId: 'trk_123',
        title: 'Midnight Signal',
        artist: 'Kaito',
        duration: Duration(minutes: 3, seconds: 42),
        artworkUrl: 'https://cdn.example.com/art.jpg',
        audioFormat: 'MP3',
        sampleRate: '44.1 kHz',
        bitDepth: '320 kbps',
        licenseInfo: 'CC BY 4.0',
        attributionUrl: 'https://audius.co/kaito/midnight-signal',
      );

      final uiTrack = remote.toUiTrack();
      expect(uiTrack.id, equals('remote:audius:trk_123'));
      expect(uiTrack.isRemote, isTrue);
      expect(uiTrack.isLiveStream, isFalse);
      expect(uiTrack.filePath, isNull);
      expect(uiTrack.sourceUri, isNull);
      expect(uiTrack.album, equals('Single'));
      expect(uiTrack.artworkUrl, equals('https://cdn.example.com/art.jpg'));
      expect(uiTrack.providerId, equals('audius'));
      expect(uiTrack.externalId, equals('trk_123'));
      expect(uiTrack.licenseInfo, equals('CC BY 4.0'));
      expect(
        uiTrack.attributionUrl,
        equals('https://audius.co/kaito/midnight-signal'),
      );
      expect(
        uiTrack.effectiveSourceRef,
        equals(
          const RemoteMediaSource(providerId: 'audius', externalId: 'trk_123'),
        ),
      );

      final copied = remote.copyWith(album: 'Night Drive', isLiveStream: true);
      expect(copied, equals(remote));
      expect(copied.album, equals('Night Drive'));
      expect(copied.isLiveStream, isTrue);
    });

    test('UiTrack preserves local defaults and copies remote fields', () {
      const local = UiTrack(
        id: 'local-1',
        title: 'Local Track',
        artist: 'Artist',
        album: 'Album',
        duration: Duration(minutes: 4),
        audioFormat: 'FLAC',
        filePath: '/storage/music/local.flac',
        sourceUri: 'content://media/external/audio/media/1',
      );

      expect(local.isRemote, isFalse);
      expect(local.isLiveStream, isFalse);
      expect(
        local.effectiveSourceRef,
        equals(
          const LocalMediaSource(
            filePath: '/storage/music/local.flac',
            contentUri: 'content://media/external/audio/media/1',
          ),
        ),
      );

      final updated = local.copyWith(
        artworkUrl: 'https://example.com/cover.png',
        licenseInfo: 'Local File',
      );
      expect(updated.artworkUrl, equals('https://example.com/cover.png'));
      expect(updated.licenseInfo, equals('Local File'));
      expect(updated.isRemote, isFalse);
    });
  });

  group('Stage B — AudioPlayerFacade & SonoraAudioHandler Remote Support', () {
    test(
      'FakeAudioPlayerFacade records HTTP headers, handles failures, and guards live seek',
      () async {
        final facade = FakeAudioPlayerFacade();

        await facade.load(
          'https://stream.example.com/track.mp3',
          isUri: true,
          headers: {'User-Agent': 'SONORA/1.0', 'Authorization': 'Bearer abc'},
        );
        expect(facade.lastLoadedSource, 'https://stream.example.com/track.mp3');
        expect(facade.lastLoadedIsUri, isTrue);
        expect(facade.lastLoadedIsLiveStream, isFalse);
        expect(facade.lastLoadedHeaders, {
          'User-Agent': 'SONORA/1.0',
          'Authorization': 'Bearer abc',
        });

        await facade.seek(const Duration(seconds: 30));
        expect(facade.seekCount, equals(1));
        expect(facade.position, equals(const Duration(seconds: 30)));

        await facade.load(
          'https://radio.example.com/live',
          isUri: true,
          isLiveStream: true,
        );
        expect(facade.lastLoadedIsLiveStream, isTrue);
        await facade.seek(const Duration(seconds: 45));
        expect(facade.seekCount, equals(1));
        expect(facade.position, equals(Duration.zero));

        await facade.stop();
        expect(facade.lastLoadedIsLiveStream, isFalse);

        facade.shouldFailLoad = true;
        await expectLater(
          facade.load('https://stream.example.com/fail.mp3', isUri: true),
          throwsException,
        );

        await facade.dispose();
      },
    );

    test(
      'SonoraAudioHandler omits seek actions and guards seek() for live streams',
      () async {
        final handler = SonoraAudioHandler();
        handler.setLiveStreamForTesting(false);

        expect(
          handler.playbackState.value.systemActions.contains(MediaAction.seek),
          isTrue,
        );
        expect(
          handler.playbackState.value.systemActions.contains(
            MediaAction.seekForward,
          ),
          isTrue,
        );

        handler.setLiveStreamForTesting(true);
        expect(handler.isLiveStream, isTrue);
        expect(
          handler.playbackState.value.systemActions.contains(MediaAction.seek),
          isFalse,
        );
        expect(
          handler.playbackState.value.systemActions.contains(
            MediaAction.seekForward,
          ),
          isFalse,
        );
        expect(
          handler.playbackState.value.systemActions.contains(
            MediaAction.seekBackward,
          ),
          isFalse,
        );

        // Seeking on a live stream returns safely without throwing or invoking player.seek
        await handler.seek(const Duration(seconds: 20));

        handler.setLiveStreamForTesting(false);
        expect(
          handler.playbackState.value.systemActions.contains(MediaAction.seek),
          isTrue,
        );

        await handler.disposeHandler();
      },
    );
  });
}
