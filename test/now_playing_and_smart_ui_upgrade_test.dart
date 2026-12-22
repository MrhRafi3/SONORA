import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/app_shell.dart';
import 'package:sonora/app/shell_overlay_controller.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/domain/collection_models.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/library/presentation/library_section_screens.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/metadata/presentation/metadata_providers.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/player/presentation/widgets/now_playing_backdrop.dart';
import 'package:sonora/features/playlists/presentation/widgets/playlist_editor_dialog.dart';
import 'package:sonora/shared/widgets/animated_play_pause_button.dart';
import 'package:sonora/shared/widgets/sonora_artwork.dart';
import 'package:sonora/shared/widgets/sonora_artwork_collage.dart';

UiTrack _track(
  String id,
  String title,
  String artist, {
  String? artworkUrl,
  String? artworkPath,
}) {
  return UiTrack(
    id: 'remote:youtube_music:$id',
    title: title,
    artist: artist,
    album: 'Test Album',
    duration: const Duration(minutes: 4, seconds: 10),
    audioFormat: 'OPUS',
    artworkUrl: artworkUrl,
    artworkPath: artworkPath,
    providerId: 'youtube_music',
    externalId: id,
    sourceRef: RemoteMediaSource(providerId: 'youtube_music', externalId: id),
  );
}

void main() {
  setUp(() {
    OnlineCollectionService.resetForTesting();
    AppPreferencesService.resetForTesting();
  });

  group('Now Playing Redesign, Backdrop & Inline Lyrics', () {
    testWidgets(
      'PlayerScreen renders artwork-first layout, backdrop, inline synced lyrics, and handles track changes',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final t1 = _track('t1', 'First Song', 'Artist One');
        final t2 = _track('t2', 'Second Song', 'Artist Two');
        final lyrics1 = TrackLyricsData(
          trackId: t1.canonicalId,
          syncedLyrics:
              '[00:00.00] Intro line\n[00:05.00] Chorus line\n[00:15.00] Outro line',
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

        expect(find.byType(NowPlayingBackdrop), findsOneWidget);
        expect(
          find.byKey(const Key('now_playing_inline_lyrics')),
          findsOneWidget,
        );
        expect(find.text('First Song'), findsOneWidget);
        expect(find.text('Intro line'), findsOneWidget);
        expect(find.text('Chorus line'), findsOneWidget);

        // Tap-to-seek on inline lyric updates position
        await tester.tap(find.text('Chorus line'));
        await tester.pumpAndSettle();
        expect(container.read(playerProvider).position.inMilliseconds, 5000);

        // Switch track -> updates artwork, backdrop, and shows inline unavailable fallback
        await container
            .read(playerProvider.notifier)
            .playTrack(t2, queue: [t1, t2]);
        await tester.pumpAndSettle();
        expect(find.text('Second Song'), findsOneWidget);
        expect(find.text('Lyrics unavailable'), findsOneWidget);
      },
    );

    testWidgets(
      'PlayerScreen renders cleanly with Dynamic Dark Gray theme without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final t1 = _track('t1', 'Daylight Track', 'Dynamic Artist');
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(
              FakeAudioPlayerFacade(),
            ),
            trackLyricsProvider(
              t1.canonicalId,
            ).overrideWith((ref) async => null),
          ],
        );
        addTearDown(container.dispose);
        await container.read(playerProvider.notifier).playTrack(t1);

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

        expect(find.text('Daylight Track'), findsOneWidget);
        expect(find.byType(NowPlayingBackdrop), findsOneWidget);
      },
    );
  });

  group('Smart Mini-Player + Bottom Nav Capsule Transformation', () {
    test('ShellOverlayNotifier reference-counts stacked overlays cleanly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shellOverlayProvider.notifier);
      expect(container.read(shellOverlayProvider).isCapsuleActive, isFalse);

      final token1 = notifier.acquire();
      expect(container.read(shellOverlayProvider).isCapsuleActive, isTrue);
      expect(container.read(shellOverlayProvider).activeCount, 1);

      final token2 = notifier.acquire();
      expect(container.read(shellOverlayProvider).activeCount, 2);

      // Releasing first token must NOT restore bottom bar yet
      notifier.release(token1);
      expect(container.read(shellOverlayProvider).isCapsuleActive, isTrue);
      expect(container.read(shellOverlayProvider).activeCount, 1);

      // Releasing final token restores normal chrome
      notifier.release(token2);
      expect(container.read(shellOverlayProvider).isCapsuleActive, isFalse);
      expect(container.read(shellOverlayProvider).activeCount, 0);
    });

    testWidgets(
      'AppShell morphs into vertical capsule on Create Playlist dialog and keeps playback uninterrupted',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const track = UiTrack(
          id: 'local_v1',
          title: 'Midnight Stream',
          artist: 'Neon Artist',
          album: 'Test Album',
          duration: Duration(minutes: 4, seconds: 10),
          audioFormat: 'FLAC',
          filePath: '/tmp/midnight_stream.flac',
        );
        final fakeFacade = FakeAudioPlayerFacade();
        final container = ProviderContainer(
          overrides: [audioPlayerFacadeProvider.overrideWithValue(fakeFacade)],
        );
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

        await container.read(playerProvider.notifier).playTrack(track);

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

        expect(container.read(playerProvider).isPlaying, isTrue);
        expect(find.byKey(const Key('smart_nav_bottom_bar')), findsOneWidget);
        expect(find.byKey(const Key('smart_nav_capsule')), findsNothing);

        // Open Create Playlist dialog -> morphs into vertical capsule
        await tester.tap(find.text('New'));
        await tester.pumpAndSettle();

        expect(container.read(shellOverlayProvider).isCapsuleActive, isTrue);
        expect(find.byKey(const Key('smart_nav_capsule')), findsOneWidget);
        expect(container.read(playerProvider).isPlaying, isTrue);

        // Toggle play/pause directly from the vertical capsule while dialog stays open
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('smart_nav_capsule')),
            matching: find.byType(AnimatedPlayPauseButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(container.read(playerProvider).isPlaying, isFalse);
        expect(find.byType(PlaylistEditorDialog), findsOneWidget);

        // Dismiss dialog -> restores normal bottom bar
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(container.read(shellOverlayProvider).isCapsuleActive, isFalse);
        expect(find.byKey(const Key('smart_nav_bottom_bar')), findsOneWidget);
        expect(find.byKey(const Key('smart_nav_capsule')), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );
  });

  group('Dynamic Activity-Based Artwork & Collages', () {
    testWidgets(
      'HomeScreen Liked Songs and Recently Played cards reactively show activity artwork collages',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Initially no collage widgets in Quick Access
        expect(find.byType(SonoraArtworkCollage), findsNothing);

        // Like 2 tracks with valid HTTPS artwork -> Liked Songs card renders collage
        final collection = container.read(onlineCollectionProvider.notifier);
        collection.toggleLike(
          _track(
            'l1',
            'Liked 1',
            'Artist 1',
            artworkUrl: 'https://example.com/art1.jpg',
          ),
        );
        collection.toggleLike(
          _track(
            'l2',
            'Liked 2',
            'Artist 2',
            artworkUrl: 'https://example.com/art2.jpg',
          ),
        );
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const Key('quick_access_liked')),
            matching: find.byType(SonoraArtworkCollage),
          ),
          findsOneWidget,
        );

        // Record play -> Recently Played card renders collage
        collection.recordPlay(
          _track(
            'r1',
            'Recent 1',
            'Artist R',
            artworkUrl: 'https://example.com/recent1.jpg',
          ),
        );
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const Key('quick_access_recent')),
            matching: find.byType(SonoraArtworkCollage),
          ),
          findsOneWidget,
        );

        // Clear history -> Recently Played card returns to clean icon fallback
        collection.clearHistory();
        await tester.pump();
        expect(
          find.descendant(
            of: find.byKey(const Key('quick_access_recent')),
            matching: find.byType(SonoraArtworkCollage),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'SonoraPlaylistArtwork prioritizes custom cover over track collage and falls back gracefully',
      (tester) async {
        final now = DateTime(2026, 1, 1);
        final t1 = _track(
          'p1',
          'Track 1',
          'A1',
          artworkUrl: 'https://example.com/p1.jpg',
        );
        final t2 = _track(
          'p2',
          'Track 2',
          'A2',
          artworkUrl: 'https://example.com/p2.jpg',
        );

        final customCoverPlaylist = OnlinePlaylist(
          id: 'pl_custom',
          name: 'Custom',
          coverImagePath: '/tmp/custom_cover.png',
          tracks: [t1, t2],
          createdAt: now,
          updatedAt: now,
        );
        final collagePlaylist = OnlinePlaylist(
          id: 'pl_collage',
          name: 'Collage',
          tracks: [t1, t2],
          createdAt: now,
          updatedAt: now,
        );
        final emptyPlaylist = OnlinePlaylist(
          id: 'pl_empty',
          name: 'Empty',
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Row(
                children: [
                  SonoraPlaylistArtwork(
                    playlist: customCoverPlaylist,
                    size: 64,
                  ),
                  SonoraPlaylistArtwork(playlist: collagePlaylist, size: 64),
                  SonoraPlaylistArtwork(playlist: emptyPlaylist, size: 64),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        // Only the track-collage playlist uses SonoraArtworkCollage; custom cover & empty use SonoraArtwork
        expect(find.byType(SonoraArtworkCollage), findsOneWidget);
        expect(find.byType(SonoraArtwork), findsNWidgets(2));
      },
    );
  });
}
