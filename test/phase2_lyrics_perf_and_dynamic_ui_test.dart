import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/app_shell.dart';
import 'package:sonora/app/router.dart';
import 'package:sonora/app/theme/app_colors.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/app/theme/dynamic_theme_provider.dart';
import 'package:sonora/app/theme/theme_accent.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/collection/presentation/liked_songs_screen.dart';
import 'package:sonora/features/collection/presentation/recently_played_screen.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/library/presentation/library_section_screens.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/metadata/presentation/metadata_providers.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/search/presentation/search_screen.dart';
import 'package:sonora/features/settings/presentation/settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/appearance_settings_screen.dart';
import 'package:sonora/features/streaming/data/repositories/unified_catalog_repository.dart';
import 'package:sonora/features/streaming/domain/music_catalog_provider.dart';
import 'package:sonora/features/streaming/domain/remote_track.dart';
import 'package:sonora/features/streaming/presentation/streaming_providers.dart';

UiTrack _localTrack(
  String id,
  String title,
  String artist, {
  Color artworkColor = const Color(0xFF2C2523),
}) {
  return UiTrack(
    id: id,
    title: title,
    artist: artist,
    album: 'Test Album',
    duration: const Duration(minutes: 4, seconds: 0),
    audioFormat: 'FLAC',
    filePath: '/tmp/$id.flac',
    artworkColor: artworkColor,
  );
}

class _DelayedFakeProvider implements MusicCatalogProvider {
  _DelayedFakeProvider({
    required this.providerId,
    required this.delay,
    required this.tracksToReturn,
  });

  @override
  final String providerId;
  @override
  String get displayName => providerId;
  final Duration delay;
  final List<RemoteTrack> tracksToReturn;
  int searchCalls = 0;

  @override
  Future<CatalogSearchPage> searchTracks(
    String query, {
    int limit = 20,
    int page = 1,
  }) async {
    searchCalls++;
    await Future<void>.delayed(delay);
    return CatalogSearchPage(
      page: page,
      tracks: tracksToReturn
          .map(
            (t) => RemoteTrack(
              providerId: providerId,
              externalId: '${t.externalId}_$query',
              title: '${t.title} ($query)',
              artist: t.artist,
              album: t.album,
              duration: t.duration,
            ),
          )
          .toList(),
      hasMore: false,
    );
  }

  @override
  Future<List<RemoteTrack>> getTrendingTracks({int limit = 20}) async =>
      tracksToReturn;
}

void main() {
  setUp(() {
    OnlineCollectionService.resetForTesting();
    AppPreferencesService.resetForTesting();
  });

  group('Phase 2 — Three-Line Lyrics & Reliable Sync', () {
    testWidgets(
      'Displays exactly 3 lyric lines, syncs on forward/backward seek, pause/resume, and reopen without Sync',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final t1 = _localTrack('t1', 'Sync Song', 'Sync Artist');
        final t2 = _localTrack('t2', 'Next Song', 'Other Artist');
        final lyrics1 = TrackLyricsData(
          trackId: t1.canonicalId,
          syncedLyrics:
              '[00:00.00] Line Zero\n'
              '[00:05.00] Line One\n'
              '[00:10.00] Line Two\n'
              '[00:15.00] Line Three\n'
              '[00:20.00] Line Four',
          updatedAt: DateTime(2026, 1, 1),
        );

        final fakeFacade = FakeAudioPlayerFacade();
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            trackLyricsProvider(
              t1.canonicalId,
            ).overrideWith((ref) async => lyrics1),
            trackLyricsProvider(
              t2.canonicalId,
            ).overrideWith((ref) async => null),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(playerProvider.notifier)
            .playTrack(t1, queue: [t1, t2]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const PlayerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Only 3 inline lyric slots exist
        expect(find.byKey(const Key('inline_lyric_prev')), findsOneWidget);
        expect(find.byKey(const Key('inline_lyric_current')), findsOneWidget);
        expect(find.byKey(const Key('inline_lyric_next')), findsOneWidget);
        expect(find.text('Line Zero'), findsOneWidget);
        expect(find.text('Line One'), findsOneWidget);
        expect(find.text('Line Two'), findsNothing);

        // Forward seek to 16s -> Line Three active, Line Two prev, Line Four next
        await container
            .read(playerProvider.notifier)
            .seekTo(const Duration(seconds: 16));
        await tester.pumpAndSettle();
        expect(find.text('Line Two'), findsOneWidget);
        expect(find.text('Line Three'), findsOneWidget);
        expect(find.text('Line Four'), findsOneWidget);
        expect(find.text('Line Zero'), findsNothing);

        // Backward seek to 6s -> Line One active, Line Zero prev, Line Two next
        await container
            .read(playerProvider.notifier)
            .seekTo(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(find.text('Line Zero'), findsOneWidget);
        expect(find.text('Line One'), findsOneWidget);
        expect(find.text('Line Two'), findsOneWidget);

        // Pause & leave Now Playing, then reopen -> restores Line One immediately
        await container.read(playerProvider.notifier).togglePlayPause();
        expect(container.read(playerProvider).isPlaying, isFalse);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(body: Text('Away')),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const PlayerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Line Zero'), findsOneWidget);
        expect(find.text('Line One'), findsOneWidget);
        expect(find.text('Line Two'), findsOneWidget);

        // Switch track -> no stale lyrics from t1
        await container
            .read(playerProvider.notifier)
            .playTrack(t2, queue: [t1, t2]);
        await tester.pumpAndSettle();
        expect(find.text('Line One'), findsNothing);
        expect(find.text('Lyrics unavailable'), findsOneWidget);
      },
    );
  });

  group('Phase 2 — Liked Songs & Recently Played Navigation', () {
    testWidgets(
      'Tapping Liked Songs and Recently Played cards opens dedicated screens without starting playback',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final t1 = _localTrack('l1', 'Liked Track', 'Liked Artist');
        final t2 = _localTrack('r1', 'Recent Track', 'Recent Artist');
        container.read(onlineCollectionProvider.notifier).toggleLike(t1);
        container.read(onlineCollectionProvider.notifier).recordPlay(t2);

        final router = container.read(routerProvider);
        router.go('/');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(playerProvider).isPlaying, isFalse);
        expect(container.read(playerProvider).track, isNull);

        // Tap Liked Songs card -> opens LikedSongsScreen, does NOT start playback
        await tester.tap(find.byKey(const Key('quick_access_liked')));
        await tester.pumpAndSettle();
        expect(find.byType(LikedSongsScreen), findsOneWidget);
        expect(find.text('Liked Track'), findsOneWidget);
        expect(container.read(playerProvider).isPlaying, isFalse);

        // Go back to Home and tap Recently Played card -> opens RecentlyPlayedScreen, does NOT start playback
        router.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('quick_access_recent')));
        await tester.pumpAndSettle();
        expect(find.byType(RecentlyPlayedScreen), findsOneWidget);
        expect(find.text('Recent Track'), findsOneWidget);
        expect(container.read(playerProvider).isPlaying, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );
  });

  group('Phase 2 — Progressive Search Performance & Race Safety', () {
    test(
      'UnifiedCatalogRepository emits fast provider results progressively before slow provider completes',
      () async {
        final fastProvider = _DelayedFakeProvider(
          providerId: 'fast',
          delay: const Duration(milliseconds: 20),
          tracksToReturn: [
            const RemoteTrack(
              providerId: 'fast',
              externalId: 'f1',
              title: 'Fast Track',
              artist: 'Fast Artist',
              album: 'Fast Album',
              duration: Duration(minutes: 3),
            ),
          ],
        );
        final slowProvider = _DelayedFakeProvider(
          providerId: 'slow',
          delay: const Duration(milliseconds: 250),
          tracksToReturn: [
            const RemoteTrack(
              providerId: 'slow',
              externalId: 's1',
              title: 'Slow Track',
              artist: 'Slow Artist',
              album: 'Slow Album',
              duration: Duration(minutes: 3),
            ),
          ],
        );

        final repo = UnifiedCatalogRepository(
          providers: [fastProvider, slowProvider],
        );

        final partials = <UnifiedSearchResult>[];
        final finalResult = await repo.searchTracks(
          'jazz',
          onPartialResult: partials.add,
        );

        expect(partials.isNotEmpty, isTrue);
        expect(partials.first.tracks.length, 1);
        expect(partials.first.tracks.first.providerId, 'fast');
        expect(finalResult.tracks.length, 2);
      },
    );

    testWidgets(
      'SearchScreen debounces, avoids duplicate requests, and ignores outdated responses',
      (tester) async {
        final fakeProvider = _DelayedFakeProvider(
          providerId: 'test_src',
          delay: const Duration(milliseconds: 120),
          tracksToReturn: [
            const RemoteTrack(
              providerId: 'test_src',
              externalId: '1',
              title: 'Song',
              artist: 'Artist',
              album: 'Album',
              duration: Duration(minutes: 3),
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            unifiedCatalogRepositoryProvider.overrideWithValue(
              UnifiedCatalogRepository(providers: [fakeProvider]),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const SearchScreen(),
            ),
          ),
        );
        await tester.pump();

        // Rapid typing: first query 'old' then immediately 'new' before debounce completes
        await tester.enterText(find.byType(TextField), 'old');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.enterText(find.byType(TextField), 'new');
        await tester.pump(const Duration(milliseconds: 240));
        await tester.pump(const Duration(milliseconds: 200));

        // Only 'new' was searched and rendered
        expect(fakeProvider.searchCalls, 1);
        expect(find.text('Song (new)'), findsOneWidget);
        expect(find.text('Song (old)'), findsNothing);

        // Submitting identical query again does not fire a duplicate request
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        expect(fakeProvider.searchCalls, 1);
      },
    );
  });

  group('Phase 2 — Floating Glass Card & Dynamic Dark Gray Theme', () {
    testWidgets(
      'Floating glass info card stays on the left with BackdropFilter while capsule stays on the right',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final router = GoRouter(
          initialLocation: '/library',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, _, shell) => AppShell(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/library',
                      builder: (_, _) => const LibraryPlaylistsScreen(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/search',
                      builder: (_, _) => const SizedBox.shrink(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/settings',
                      builder: (_, _) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('New'));
        await tester.pumpAndSettle();

        final blurBackdrop = find.byKey(const Key('overlay_background_blur'));
        final glassCard = find.byKey(const Key('floating_glass_info_card'));
        final capsule = find.byKey(const Key('smart_nav_capsule'));
        expect(blurBackdrop, findsOneWidget);
        expect(glassCard, findsOneWidget);
        expect(capsule, findsOneWidget);
        expect(
          find.descendant(
            of: blurBackdrop,
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );

        // Verify left card right edge does not overlap right-side capsule left edge
        final cardRect = tester.getRect(glassCard);
        final capsuleRect = tester.getRect(capsule);
        expect(cardRect.right, lessThanOrEqualTo(capsuleRect.left + 1));

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );

    test(
      'DynamicThemePalette keeps bright artwork surfaces dark gray and maintains readable accent',
      () {
        final neutral = DynamicThemePalette.fromSeed(
          null,
          ThemeAccent.roseBlush,
        );
        expect(neutral.background, AppColors.darkBackground);
        expect(neutral.isArtworkDerived, isFalse);

        // Bright yellow/white artwork seed must still produce a dark-gray background
        final brightAdapted = DynamicThemePalette.fromSeed(
          const Color(0xFFFFF59D),
          ThemeAccent.roseBlush,
        );
        expect(brightAdapted.isArtworkDerived, isTrue);
        expect(brightAdapted.background.computeLuminance(), lessThan(0.05));
        expect(brightAdapted.surface.computeLuminance(), lessThan(0.08));
        expect(brightAdapted.accent.computeLuminance(), greaterThan(0.35));
      },
    );

    testWidgets(
      'SettingsScreen and AppearanceSettingsScreen have no Light/Dark mode switchers',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Light'), findsNothing);
        expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const AppearanceSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Dynamic Dark Gray Theme'), findsOneWidget);
        expect(find.text('Light'), findsNothing);
        expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);
      },
    );
  });
}
