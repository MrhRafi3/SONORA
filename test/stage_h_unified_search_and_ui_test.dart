import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/features/library/domain/entities.dart';
import 'package:sonora/features/library/domain/library_repository.dart';
import 'package:sonora/features/library/presentation/library_providers.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/player/presentation/widgets/audio_inspector_sheet.dart';
import 'package:sonora/features/search/presentation/search_screen.dart';
import 'package:sonora/features/streaming/data/repositories/unified_catalog_repository.dart';
import 'package:sonora/features/streaming/domain/music_catalog_provider.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';
import 'package:sonora/features/streaming/presentation/streaming_providers.dart';
import 'package:sonora/shared/widgets/mini_player.dart';
import 'package:sonora/shared/widgets/track_options_sheet.dart';

class _FakeLocalRepo implements MusicLibraryRepository {
  _FakeLocalRepo(this.localTracks);

  final List<AudioTrack> localTracks;

  @override
  Future<List<AudioTrack>> searchTracks(String query) async {
    final q = query.toLowerCase();
    return localTracks.where((t) => t.title.toLowerCase().contains(q)).toList();
  }

  @override
  Stream<List<AudioTrack>> watchTracks({
    String sortBy = 'title',
    bool ascending = true,
  }) => Stream.value(localTracks);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOnlineProvider implements MusicCatalogProvider {
  _FakeOnlineProvider({this.shouldThrow = false});

  final bool shouldThrow;
  int searchCalls = 0;

  @override
  String get providerId => 'audius';

  @override
  String get displayName => 'Audius';

  @override
  Future<CatalogSearchPage> searchTracks(
    String query, {
    int limit = 20,
    int page = 1,
  }) async {
    searchCalls++;
    if (shouldThrow) {
      throw const CatalogProviderException(
        'audius',
        'No internet connection.',
        isNetworkError: true,
      );
    }
    return CatalogSearchPage(
      tracks: [
        RemoteTrack(
          providerId: 'audius',
          externalId: 'p${page}_1',
          title: 'Ambient Stream Page $page',
          artist: 'Audius Artist',
          album: 'Online',
          duration: const Duration(minutes: 3),
          licenseInfo: 'CC BY 4.0',
        ),
      ],
      page: page,
      hasMore: page == 1,
    );
  }

  @override
  Future<List<RemoteTrack>> getTrendingTracks({int limit = 20}) async =>
      const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final localTrack = AudioTrack(
    id: 'local-1',
    sourceUri: '/music/ambient_local.flac',
    filePath: '/music/ambient_local.flac',
    title: 'Ambient Local Master',
    artist: 'Local Artist',
    album: 'Local Album',
    duration: const Duration(minutes: 4),
    fileExtension: 'flac',
    fileSizeBytes: 24000000,
    dateAdded: DateTime(2026, 1, 1),
  );

  const remoteTrack = RemoteTrack(
    providerId: 'audius',
    externalId: 'trk_ui_1',
    title: 'Solaris Stream',
    artist: 'Kaito',
    album: 'Singles',
    duration: Duration(minutes: 3, seconds: 20),
    licenseInfo: 'CC BY 4.0',
  );

  group('Stage H/I/J — Unified Search & Remote-Safe UI', () {
    testWidgets(
      'SearchScreen debounces online search, shows mixed results, supports filters and Load More',
      (tester) async {
        final onlineProvider = _FakeOnlineProvider();
        final catalogRepo = UnifiedCatalogRepository(
          providers: [onlineProvider],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicLibraryRepositoryProvider.overrideWithValue(
                _FakeLocalRepo([localTrack]),
              ),
              unifiedCatalogRepositoryProvider.overrideWithValue(catalogRepo),
            ],
            child: const MaterialApp(home: SearchScreen()),
          ),
        );

        expect(find.text('All'), findsOneWidget);
        expect(find.text('Local'), findsOneWidget);
        expect(find.text('Online'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'ambient');
        await tester.pump(const Duration(milliseconds: 100));
        // Debounce has not fired yet
        expect(onlineProvider.searchCalls, equals(0));

        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(onlineProvider.searchCalls, equals(1));
        expect(find.text('Local Library'), findsOneWidget);
        expect(find.text('Online Streaming'), findsOneWidget);
        expect(find.text('Ambient Local Master'), findsOneWidget);
        expect(find.text('Ambient Stream Page 1'), findsOneWidget);
        expect(find.text('AUDIUS'), findsOneWidget);

        // Load More online results
        await tester.tap(find.text('Load More Online Results'));
        await tester.pumpAndSettle();
        expect(onlineProvider.searchCalls, equals(2));
        expect(find.text('Ambient Stream Page 2'), findsOneWidget);

        // Switch to Local filter -> hides online results
        await tester.tap(find.text('Local'));
        await tester.pumpAndSettle();
        expect(find.text('Ambient Local Master'), findsOneWidget);
        expect(find.text('Ambient Stream Page 1'), findsNothing);
      },
    );

    testWidgets(
      'SearchScreen preserves local results when online provider fails',
      (tester) async {
        final failingProvider = _FakeOnlineProvider(shouldThrow: true);
        final catalogRepo = UnifiedCatalogRepository(
          providers: [failingProvider],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicLibraryRepositoryProvider.overrideWithValue(
                _FakeLocalRepo([localTrack]),
              ),
              unifiedCatalogRepositoryProvider.overrideWithValue(catalogRepo),
            ],
            child: const MaterialApp(home: SearchScreen()),
          ),
        );

        await tester.enterText(find.byType(TextField), 'ambient');
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(find.text('Ambient Local Master'), findsOneWidget);
        expect(find.text('Online search unavailable'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      },
    );

    testWidgets(
      'TrackOptionsSheet hides local-only SQLite actions for remote tracks',
      (tester) async {
        final fakeFacade = FakeAudioPlayerFacade();
        addTearDown(fakeFacade.dispose);
        final uiRemote = remoteTrack.toUiTrack();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => ElevatedButton(
                    onPressed: () =>
                        showTrackOptionsSheet(context, ref, uiRemote),
                    child: const Text('Open Sheet'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(find.text('Play Next'), findsOneWidget);
        expect(find.text('Add to Queue'), findsOneWidget);
        expect(find.text('Add to Favorites'), findsNothing);
        expect(find.text('Add to Playlist'), findsNothing);
        expect(find.text('Find Album Artwork'), findsNothing);
      },
    );

    testWidgets(
      'AudioInspectorSheet displays honest provider and license for remote tracks',
      (tester) async {
        final uiRemote = remoteTrack.toUiTrack();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: AudioInspectorSheet(track: uiRemote)),
          ),
        );

        expect(find.text('Stream Provider'), findsOneWidget);
        expect(find.text('Audius Open Music'), findsOneWidget);
        expect(find.text('Content License'), findsOneWidget);
        expect(find.text('CC BY 4.0'), findsOneWidget);
        expect(find.text('Stream Identity'), findsOneWidget);
        expect(find.text('remote:audius:trk_ui_1'), findsOneWidget);
      },
    );

    testWidgets(
      'MiniPlayer and PlayerScreen show buffering indicator and disable favorite on remote track',
      (tester) async {
        final fakeFacade = FakeAudioPlayerFacade();
        final uiRemote = remoteTrack.toUiTrack();
        late WidgetRef capturedRef;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    capturedRef = ref;
                    return const Column(
                      children: [
                        MiniPlayer(),
                        Expanded(child: PlayerScreen()),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );

        await capturedRef
            .read(playerProvider.notifier)
            .playTrack(uiRemote, queue: [uiRemote]);
        fakeFacade.simulateBuffering(true);
        await tester.pump();
        await tester.pump();

        expect(find.byType(LinearProgressIndicator), findsAtLeastNWidgets(2));
        final favButton = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.favorite_border_rounded),
        );
        expect(favButton.onPressed, isNull);
      },
    );
  });
}
