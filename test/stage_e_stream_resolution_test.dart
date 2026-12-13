import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/stream_url_resolver.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';

class _FakeStreamResolver implements StreamUrlResolver {
  _FakeStreamResolver({required this.providerId, required this.onResolve});

  @override
  final String providerId;

  final Future<ResolvedStream> Function(
    RemoteMediaSource source,
    bool forceRefresh,
  )
  onResolve;

  int callCount = 0;
  int refreshCount = 0;

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) {
    callCount++;
    if (forceRefresh) refreshCount++;
    return onResolve(source, forceRefresh);
  }
}

class _UrlSpecificFakeFacade extends FakeAudioPlayerFacade {
  final Set<String> failingUrls = {};
  final List<String> loadedUrls = [];

  @override
  Future<void> load(
    String source, {
    bool isUri = false,
    Map<String, String>? headers,
    bool isLiveStream = false,
  }) async {
    loadedUrls.add(source);
    if (failingUrls.contains(source)) {
      await super.load(
        source,
        isUri: isUri,
        headers: headers,
        isLiveStream: isLiveStream,
      );
      throw Exception('HTTP 403 Forbidden: expired stream URL');
    }
    await super.load(
      source,
      isUri: isUri,
      headers: headers,
      isLiveStream: isLiveStream,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const localTrack = UiTrack(
    id: 'local-1',
    title: 'Local FLAC',
    artist: 'Local Artist',
    album: 'Local Album',
    duration: Duration(minutes: 4),
    audioFormat: 'FLAC',
    filePath: '/storage/emulated/0/Music/local.flac',
  );

  const remoteTrack = RemoteTrack(
    providerId: 'audius',
    externalId: 'trk_500',
    title: 'Horizon Stream',
    artist: 'Kaito',
    album: 'Singles',
    duration: Duration(minutes: 3, seconds: 25),
    artworkUrl: 'https://cdn.example.com/horizon.jpg',
    audioFormat: 'MP3',
  );

  const localTrack2 = UiTrack(
    id: 'local-2',
    title: 'Local MP3',
    artist: 'Local Artist 2',
    album: 'Local Album 2',
    duration: Duration(minutes: 3),
    audioFormat: 'MP3',
    sourceUri: 'content://media/external/audio/media/22',
  );

  group(
    'Stage E — StreamResolverRegistry Caching, Expiration & Deduplication',
    () {
      test('caches valid stream until safety margin before expiresAt', () async {
        var now = DateTime(2026, 12, 14, 1, 0, 0);
        var version = 0;

        final resolver = _FakeStreamResolver(
          providerId: 'audius',
          onResolve: (source, forceRefresh) async {
            version++;
            return ResolvedStream(
              uri: Uri.parse(
                'https://node.audius.co/stream/${source.externalId}?v=$version',
              ),
              expiresAt: now.add(const Duration(minutes: 5)),
            );
          },
        );

        final registry = StreamResolverRegistry(
          resolvers: [resolver],
          clock: () => now,
        );

        const source = RemoteMediaSource(
          providerId: 'audius',
          externalId: 'trk_500',
        );

        final first = await registry.resolve(source);
        expect(first.uri.toString(), endsWith('?v=1'));
        expect(resolver.callCount, equals(1));

        // Within TTL (2 minutes later): returns cached entry
        now = now.add(const Duration(minutes: 2));
        final second = await registry.resolve(source);
        expect(second.uri.toString(), endsWith('?v=1'));
        expect(resolver.callCount, equals(1));

        // Within 30s safety margin of expiresAt (4m40s): treated as expired & re-resolved
        now = now.add(const Duration(minutes: 2, seconds: 40));
        final third = await registry.resolve(source);
        expect(third.uri.toString(), endsWith('?v=2'));
        expect(resolver.callCount, equals(2));
      });

      test(
        'deduplicates concurrent resolution requests for the same track',
        () async {
          final completer = Completer<ResolvedStream>();
          final resolver = _FakeStreamResolver(
            providerId: 'audius',
            onResolve: (_, _) => completer.future,
          );

          final registry = StreamResolverRegistry(resolvers: [resolver]);
          const source = RemoteMediaSource(
            providerId: 'audius',
            externalId: 'trk_500',
          );

          final f1 = registry.resolve(source);
          final f2 = registry.resolve(source);
          final f3 = registry.resolve(source);

          expect(resolver.callCount, equals(1));

          final expected = ResolvedStream(
            uri: Uri.parse('https://node.audius.co/stream/trk_500'),
          );
          completer.complete(expected);

          final results = await Future.wait([f1, f2, f3]);
          expect(results[0].uri, equals(expected.uri));
          expect(results[1].uri, equals(expected.uri));
          expect(results[2].uri, equals(expected.uri));
          expect(resolver.callCount, equals(1));
        },
      );
    },
  );

  group('Stage E — PlayerNotifier Just-in-Time Resolution & Refresh', () {
    late _UrlSpecificFakeFacade fakeFacade;

    setUp(() {
      AppPreferencesService.setTestPreferences({});
      fakeFacade = _UrlSpecificFakeFacade();
    });

    tearDown(() {
      fakeFacade.dispose();
      AppPreferencesService.resetForTesting();
    });

    test(
      'refreshes expired stream URL once and preserves queue, shuffle, and identity',
      () async {
        const expiredUrl = 'https://cdn.audius.co/stream/trk_500?sig=expired';
        const freshUrl = 'https://cdn.audius.co/stream/trk_500?sig=fresh';
        fakeFacade.failingUrls.add(expiredUrl);

        final resolver = _FakeStreamResolver(
          providerId: 'audius',
          onResolve: (source, forceRefresh) async {
            return ResolvedStream(
              uri: Uri.parse(forceRefresh ? freshUrl : expiredUrl),
              headers: {
                'Authorization': forceRefresh ? 'Bearer fresh' : 'Bearer old',
              },
            );
          },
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

        // Start on local track, enable shuffle, then jump to remote track
        await notifier.playTrack(
          localTrack,
          queue: [localTrack, uiRemote, localTrack2],
        );
        notifier.toggleShuffle();
        final shuffledBefore = container.read(playerProvider).queue;
        final remoteIdx = shuffledBefore.indexWhere(
          (t) => t.canonicalId == uiRemote.canonicalId,
        );
        expect(remoteIdx, greaterThan(0));

        await notifier.playQueueIndex(remoteIdx);

        final state = container.read(playerProvider);
        expect(resolver.callCount, equals(2));
        expect(resolver.refreshCount, equals(1));
        expect(
          fakeFacade.loadedUrls,
          containsAllInOrder([expiredUrl, freshUrl]),
        );
        expect(fakeFacade.lastLoadedSource, equals(freshUrl));
        expect(
          fakeFacade.lastLoadedHeaders,
          equals({'Authorization': 'Bearer fresh'}),
        );
        expect(state.isPlaying, isTrue);
        expect(state.isLoading, isFalse);
        expect(state.playbackError, isNull);
        expect(state.isShuffle, isTrue);
        expect(state.queueIndex, equals(remoteIdx));
        expect(state.track?.canonicalId, equals('remote:audius:trk_500'));
        expect(state.queue.length, equals(3));
        expect(state.originalQueue.length, equals(3));

        // Verify temporary stream URL was NOT persisted
        final prefs = await const AppPreferencesService().loadAll();
        expect(prefs.values.any((v) => v.toString().contains('sig=')), isFalse);
      },
    );

    test(
      'handles network and provider failures cleanly without crashing or blocking local playback',
      () async {
        final resolver = _FakeStreamResolver(
          providerId: 'audius',
          onResolve: (source, forceRefresh) async {
            throw const SocketException('Network unreachable');
          },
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
        await notifier.playTrack(
          uiRemote,
          queue: [localTrack, uiRemote, localTrack2],
        );

        var state = container.read(playerProvider);
        expect(state.isPlaying, isFalse);
        expect(state.isLoading, isFalse);
        expect(state.playbackError, contains('No internet connection'));
        expect(state.queue.length, equals(3));
        expect(state.queueIndex, equals(1));

        // Switching to local track in the same queue succeeds immediately without resolver
        await notifier.previousTrack();
        state = container.read(playerProvider);
        expect(state.isPlaying, isTrue);
        expect(state.playbackError, isNull);
        expect(state.track?.canonicalId, equals('local-1'));
        expect(resolver.callCount, equals(1));
      },
    );

    test('local playback never invokes StreamUrlResolver', () async {
      final resolver = _FakeStreamResolver(
        providerId: 'audius',
        onResolve: (_, _) async {
          fail('StreamUrlResolver must not be called for local tracks');
        },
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

      final notifier = container.read(playerProvider.notifier);
      await notifier.playTrack(localTrack, queue: [localTrack, localTrack2]);

      final state = container.read(playerProvider);
      expect(state.isPlaying, isTrue);
      expect(resolver.callCount, equals(0));
      expect(fakeFacade.lastLoadedSource, equals(localTrack.filePath));
      expect(fakeFacade.lastLoadedIsUri, isFalse);
    });
  });
}
