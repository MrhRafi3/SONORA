import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const localA = UiTrack(
    id: '123',
    title: 'Local Track A',
    artist: 'Local Artist',
    album: 'Local Album',
    duration: Duration(minutes: 3, seconds: 45),
    audioFormat: 'FLAC',
    filePath: '/storage/emulated/0/Music/local_a.flac',
  );

  const remoteB = RemoteTrack(
    providerId: 'audius',
    externalId: '123',
    title: 'Remote Track B',
    artist: 'Audius Artist',
    album: 'Online Single',
    duration: Duration(minutes: 4, seconds: 10),
    artworkUrl: 'https://cdn.example.com/art_b.jpg',
    audioFormat: 'MP3',
  );

  const localC = UiTrack(
    id: 'local_c',
    title: 'Local Track C',
    artist: 'Local Artist 2',
    album: 'Local Album 2',
    duration: Duration(minutes: 2, seconds: 55),
    audioFormat: 'MP3',
    sourceUri: 'content://media/external/audio/media/789',
  );

  group('Stage D — Unified Local + Remote Queue', () {
    late FakeAudioPlayerFacade fakePlayer;
    late ProviderContainer container;

    setUp(() {
      AppPreferencesService.setTestPreferences({});
      fakePlayer = FakeAudioPlayerFacade();
      container = ProviderContainer(
        overrides: [audioPlayerFacadeProvider.overrideWithValue(fakePlayer)],
      );
    });

    tearDown(() {
      container.dispose();
      fakePlayer.dispose();
      AppPreferencesService.resetForTesting();
    });

    test(
      'navigates [Local, Remote, Local] queue without canonical ID collision',
      () async {
        final remoteTrack = remoteB.toUiTrack();
        expect(localA.canonicalId, equals('123'));
        expect(remoteTrack.canonicalId, equals('remote:audius:123'));
        expect(localA, isNot(equals(remoteTrack)));

        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(localA, queue: [localA, remoteTrack, localC]);

        var state = container.read(playerProvider);
        expect(state.track?.canonicalId, equals('123'));
        expect(state.queueIndex, equals(0));
        expect(fakePlayer.lastLoadedSource, equals(localA.filePath));
        expect(fakePlayer.lastLoadedIsUri, isFalse);

        // Next -> Remote
        await notifier.nextTrack();
        state = container.read(playerProvider);
        expect(state.track?.canonicalId, equals('remote:audius:123'));
        expect(state.track?.isRemote, isTrue);
        expect(state.queueIndex, equals(1));
        expect(fakePlayer.lastLoadedIsUri, isTrue);

        // Next -> Local C
        await notifier.nextTrack();
        state = container.read(playerProvider);
        expect(state.track?.canonicalId, equals('local_c'));
        expect(state.queueIndex, equals(2));
        expect(fakePlayer.lastLoadedSource, equals(localC.sourceUri));

        // Previous -> Remote
        await notifier.previousTrack();
        state = container.read(playerProvider);
        expect(state.track?.canonicalId, equals('remote:audius:123'));
        expect(state.queueIndex, equals(1));
      },
    );

    test(
      'toggleShuffle preserves active track and restores mixed queue order',
      () async {
        final remoteTrack = remoteB.toUiTrack();
        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(
          remoteTrack,
          queue: [localA, remoteTrack, localC],
        );

        notifier.toggleShuffle();
        var state = container.read(playerProvider);
        expect(state.isShuffle, isTrue);
        expect(state.queueIndex, equals(0));
        expect(state.queue.first.canonicalId, equals('remote:audius:123'));
        expect(state.queue.length, equals(3));

        notifier.toggleShuffle();
        state = container.read(playerProvider);
        expect(state.isShuffle, isFalse);
        expect(state.queueIndex, equals(1));
        expect(
          state.queue.map((t) => t.canonicalId).toList(),
          equals(['123', 'remote:audius:123', 'local_c']),
        );
      },
    );

    test(
      'playNext inserts remote track immediately after active local track',
      () async {
        final remoteTrack = remoteB.toUiTrack();
        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(localA, queue: [localA, localC]);

        await notifier.playNext(remoteTrack);
        final state = container.read(playerProvider);
        expect(
          state.queue.map((t) => t.canonicalId).toList(),
          equals(['123', 'remote:audius:123', 'local_c']),
        );
        expect(state.queueIndex, equals(0));
      },
    );

    test(
      'removeFromQueue removes remote track and advances cleanly to local track',
      () async {
        final remoteTrack = remoteB.toUiTrack();
        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(
          remoteTrack,
          queue: [localA, remoteTrack, localC],
        );

        await notifier.removeFromQueue(1);
        final state = container.read(playerProvider);
        expect(
          state.queue.map((t) => t.canonicalId).toList(),
          equals(['123', 'local_c']),
        );
        expect(state.queueIndex, equals(1));
        expect(state.track?.canonicalId, equals('local_c'));
      },
    );

    test(
      'toggleFavorite persists remote track likes in onlineCollectionProvider',
      () async {
        final remoteTrack = remoteB.toUiTrack();
        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(
          remoteTrack,
          queue: [localA, remoteTrack, localC],
        );

        await notifier.toggleFavorite();
        expect(container.read(playerProvider).track?.isFavorite, isTrue);

        await notifier.toggleFavorite();
        expect(container.read(playerProvider).track?.isFavorite, isFalse);

        await notifier.playQueueIndex(0);
        await notifier.toggleFavorite();
        expect(container.read(playerProvider).track?.isFavorite, isTrue);
      },
    );

    test(
      'session persistence excludes remote tracks and syncRealLibrary ignores remote IDs',
      () async {
        final remoteTrack = remoteB.toUiTrack();
        final notifier = container.read(playerProvider.notifier);

        // Playing local track inside a mixed queue persists only local IDs
        await notifier.playTrack(localA, queue: [localA, remoteTrack, localC]);
        var saved = const AppPreferencesService().getCachedPlaybackSession();
        expect(saved.trackId, equals('123'));
        expect(saved.queueIds, equals(['123', 'local_c']));
        expect(saved.queueIndex, equals(0));

        // Playing a remote track does not overwrite saved local session with remote ID
        await notifier.nextTrack();
        saved = const AppPreferencesService().getCachedPlaybackSession();
        expect(saved.trackId, equals('123'));
        expect(saved.queueIds, equals(['123', 'local_c']));

        // Even if remote IDs were present in prefs, syncRealLibrary ignores them
        AppPreferencesService.setTestPreferences({
          AppPreferencesService.keyLastPlaybackTrackId: 'remote:audius:123',
          AppPreferencesService.keyLastPlaybackPositionMs: 45000,
          AppPreferencesService.keyLastPlaybackQueueIds: [
            'remote:audius:123',
            'local_c',
          ],
          AppPreferencesService.keyLastPlaybackQueueIndex: 0,
        });

        final freshContainer = ProviderContainer(
          overrides: [audioPlayerFacadeProvider.overrideWithValue(fakePlayer)],
        );
        addTearDown(freshContainer.dispose);
        freshContainer.read(playerProvider.notifier).syncRealLibrary([
          localA,
          localC,
        ]);
        final restored = freshContainer.read(playerProvider);
        expect(restored.track?.canonicalId, equals('123'));
        expect(restored.isPlaying, isFalse);
      },
    );

    test(
      'nextTrack and previousTrack on empty queue return safely without kShowcaseTracks',
      () async {
        final notifier = container.read(playerProvider.notifier);

        await notifier.nextTrack();
        expect(container.read(playerProvider).track, isNull);
        expect(container.read(playerProvider).queue, isEmpty);
        expect(fakePlayer.loadCount, equals(0));

        await notifier.previousTrack();
        expect(container.read(playerProvider).track, isNull);
        expect(container.read(playerProvider).queue, isEmpty);
        expect(fakePlayer.loadCount, equals(0));
      },
    );
  });
}
