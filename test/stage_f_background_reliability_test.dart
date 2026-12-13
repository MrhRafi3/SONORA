import 'dart:io';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/data/sonora_audio_handler.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/stream_url_resolver.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';

class _StageFResolver implements StreamUrlResolver {
  _StageFResolver({required this.onResolve});

  final Future<ResolvedStream> Function(
    RemoteMediaSource source,
    bool forceRefresh,
  )
  onResolve;

  int resolveCount = 0;
  int refreshCount = 0;

  @override
  String get providerId => 'audius';

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) {
    resolveCount++;
    if (forceRefresh) refreshCount++;
    return onResolve(source, forceRefresh);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const localTrack = UiTrack(
    id: 'local-1',
    title: 'Local FLAC',
    artist: 'Artist A',
    album: 'Album A',
    duration: Duration(minutes: 4),
    audioFormat: 'FLAC',
    filePath: '/storage/emulated/0/Music/local.flac',
  );

  const remoteTrack = RemoteTrack(
    providerId: 'audius',
    externalId: 'trk_bg_1',
    title: 'Background Stream',
    artist: 'Artist B',
    album: 'Singles',
    duration: Duration(minutes: 3, seconds: 30),
    artworkUrl: 'https://cdn.example.com/bg_art.jpg',
    audioFormat: 'MP3',
  );

  group('Stage F — Background Streaming & Async Error Recovery', () {
    late FakeAudioPlayerFacade fakeFacade;

    setUp(() {
      AppPreferencesService.setTestPreferences({});
      fakeFacade = FakeAudioPlayerFacade();
    });

    tearDown(() {
      fakeFacade.dispose();
      AppPreferencesService.resetForTesting();
    });

    test(
      'mid-playback expired stream error refreshes URL once at saved position without infinite loop',
      () async {
        final resolver = _StageFResolver(
          onResolve: (source, forceRefresh) async => ResolvedStream(
            uri: Uri.parse(
              forceRefresh
                  ? 'https://cdn.audius.co/stream/trk_bg_1?v=2'
                  : 'https://cdn.audius.co/stream/trk_bg_1?v=1',
            ),
          ),
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            streamResolverRegistryProvider.overrideWithValue(
              StreamResolverRegistry(resolvers: [resolver]),
            ),
          ],
        );
        addTearDown(container.dispose);

        final uiRemote = remoteTrack.toUiTrack();
        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(uiRemote, queue: [localTrack, uiRemote]);

        // Simulate playback advancing to 1m15s
        fakeFacade.simulatePosition(const Duration(minutes: 1, seconds: 15));
        await Future<void>.delayed(Duration.zero);

        // Emit async mid-playback 403/expired error from audio engine
        fakeFacade.simulatePlaybackError(Exception('HTTP 403 expired'));
        await Future<void>.delayed(Duration.zero);

        var state = container.read(playerProvider);
        expect(resolver.resolveCount, equals(2));
        expect(resolver.refreshCount, equals(1));
        expect(
          fakeFacade.lastLoadedSource,
          equals('https://cdn.audius.co/stream/trk_bg_1?v=2'),
        );
        expect(state.isPlaying, isTrue);
        expect(state.playbackError, isNull);
        expect(state.queueIndex, equals(1));
        expect(state.track?.canonicalId, equals('remote:audius:trk_bg_1'));

        // A second consecutive mid-playback error must NOT trigger an infinite refresh loop
        fakeFacade.simulatePlaybackError(Exception('HTTP 403 expired'));
        await Future<void>.delayed(Duration.zero);

        state = container.read(playerProvider);
        expect(resolver.resolveCount, equals(2));
        expect(resolver.refreshCount, equals(1));
        expect(state.isPlaying, isFalse);
        expect(state.playbackError, isNotNull);
      },
    );

    test(
      'mid-playback SocketException stops cleanly, preserves queue, and allows local fallback',
      () async {
        final resolver = _StageFResolver(
          onResolve: (source, forceRefresh) async => ResolvedStream(
            uri: Uri.parse('https://cdn.audius.co/stream/trk_bg_1?v=1'),
          ),
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            streamResolverRegistryProvider.overrideWithValue(
              StreamResolverRegistry(resolvers: [resolver]),
            ),
          ],
        );
        addTearDown(container.dispose);

        final uiRemote = remoteTrack.toUiTrack();
        final notifier = container.read(playerProvider.notifier);
        await notifier.playTrack(uiRemote, queue: [localTrack, uiRemote]);

        fakeFacade.simulatePlaybackError(
          const SocketException('Connection lost'),
        );
        await Future<void>.delayed(Duration.zero);

        var state = container.read(playerProvider);
        expect(resolver.refreshCount, equals(0));
        expect(state.isPlaying, isFalse);
        expect(state.playbackError, contains('No internet connection'));
        expect(state.queue.length, equals(2));

        await notifier.previousTrack();
        state = container.read(playerProvider);
        expect(state.isPlaying, isTrue);
        expect(state.track?.canonicalId, equals('local-1'));
      },
    );

    test(
      'SonoraAudioHandler broadcasts async errors and handles interruptions safely with remote MediaItem',
      () async {
        final handler = SonoraAudioHandler();
        final errors = <Object>[];
        final sub = handler.playbackErrorStream.listen(errors.add);

        handler.updateActiveTrack(remoteTrack.toUiTrack());
        expect(
          handler.mediaItem.value?.artUri,
          equals(Uri.parse('https://cdn.example.com/bg_art.jpg')),
        );

        handler.emitPlaybackErrorForTesting(Exception('Stream stalled'));
        await Future<void>.delayed(Duration.zero);
        expect(errors, hasLength(1));

        // Audio interruption duck & end should complete cleanly without throwing
        await handler.handleAudioInterruption(
          AudioInterruptionEvent(true, AudioInterruptionType.duck),
        );
        await handler.handleAudioInterruption(
          AudioInterruptionEvent(false, AudioInterruptionType.duck),
        );

        await sub.cancel();
        await handler.disposeHandler();
      },
    );
  });
}
