import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/app_shell.dart';
import 'package:sonora/app/shell_overlay_controller.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/library/presentation/library_section_screens.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/metadata/presentation/metadata_providers.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/settings/presentation/settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/advanced_settings_screen.dart';
import 'package:sonora/shared/widgets/mini_player.dart';
import 'package:sonora/shared/widgets/sonora_artwork.dart';

UiTrack _localTrack(String id, String title, String artist) {
  return UiTrack(
    id: id,
    title: title,
    artist: artist,
    album: 'Test Album',
    duration: const Duration(minutes: 4, seconds: 0),
    audioFormat: 'FLAC',
    filePath: '/tmp/$id.flac',
  );
}

void main() {
  setUp(() {
    OnlineCollectionService.resetForTesting();
    AppPreferencesService.resetForTesting();
  });

  group('Phase 3 — Now Playing Floating Lyrics & Artwork Layout', () {
    testWidgets(
      'Artwork scales dynamically, 3-line floating lyrics sit near controls and transition smoothly on seek',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final t1 = _localTrack('t1', 'Float Song', 'Float Artist');
        final t2 = _localTrack('t2', 'Second Song', 'Second Artist');
        final lyrics1 = TrackLyricsData(
          trackId: t1.canonicalId,
          syncedLyrics:
              '[00:00.00] Line Zero\n'
              '[00:05.00] Line One\n'
              '[00:10.00] Line Two\n'
              '[00:15.00] Line Three',
          updatedAt: DateTime(2026, 1, 1),
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(
              FakeAudioPlayerFacade(),
            ),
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

        final artFinder = find.byType(SonoraArtwork);
        final lyricsFinder = find.byKey(const Key('now_playing_inline_lyrics'));
        final sliderFinder = find.byType(Slider);

        expect(artFinder, findsOneWidget);
        expect(lyricsFinder, findsOneWidget);
        expect(sliderFinder, findsOneWidget);

        final artRect = tester.getRect(artFinder);
        final lyricsRect = tester.getRect(lyricsFinder);
        final sliderRect = tester.getRect(sliderFinder);

        // Large artwork and lyrics positioned close to the playback timeline
        expect(artRect.width, greaterThanOrEqualTo(280));
        expect(lyricsRect.bottom, lessThanOrEqualTo(sliderRect.top));
        expect(sliderRect.top - lyricsRect.bottom, lessThan(40));

        // Step forward by 1 line -> smooth floating transition to Line One
        await container
            .read(playerProvider.notifier)
            .seekTo(const Duration(seconds: 6));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('inline_lyric_prev')), findsOneWidget);
        expect(find.byKey(const Key('inline_lyric_current')), findsOneWidget);
        expect(find.byKey(const Key('inline_lyric_next')), findsOneWidget);
        expect(find.text('Line Zero'), findsOneWidget);
        expect(find.text('Line One'), findsOneWidget);
        expect(find.text('Line Two'), findsOneWidget);

        // Switch track -> immediately clears old lyrics
        await container
            .read(playerProvider.notifier)
            .playTrack(t2, queue: [t1, t2]);
        await tester.pumpAndSettle();
        expect(find.text('Line One'), findsNothing);
        expect(find.text('Lyrics unavailable'), findsOneWidget);
      },
    );
  });

  group('Phase 3 — Global Overlay Full-Background Blur & Capsule', () {
    testWidgets(
      'Overlay blurs full underlying app content while keeping foreground card sharp and right capsule functional',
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

        // Backdrop blur covers the full screen behind the sharp foreground card
        final blurRect = tester.getRect(blurBackdrop);
        expect(blurRect.width, closeTo(412, 1));
        expect(blurRect.height, closeTo(892, 1));

        // Foreground card itself does NOT blur its own content
        expect(
          find.descendant(of: glassCard, matching: find.byType(BackdropFilter)),
          findsNothing,
        );

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(container.read(shellOverlayProvider).isCapsuleActive, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );
  });

  group('Phase 3 — Mini-Player Swipe-to-Dismiss While Paused', () {
    testWidgets(
      'Downward swipe dismisses mini-player only while paused and playing restores it without losing track/queue',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final t1 = _localTrack('m1', 'Mini Song', 'Mini Artist');
        final t2 = _localTrack('m2', 'Queued Song', 'Mini Artist');
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(
              FakeAudioPlayerFacade(),
            ),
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
              home: const Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: MiniPlayer(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // While playing, downward swipe must NOT dismiss mini-player
        expect(container.read(playerProvider).isPlaying, isTrue);
        await tester.fling(
          find.byKey(const Key('mini_player_card')),
          const Offset(0, 120),
          600,
        );
        await tester.pumpAndSettle();
        expect(container.read(miniPlayerDismissedProvider), isFalse);
        expect(find.byKey(const Key('mini_player_card')), findsOneWidget);

        // Pause playback -> downward swipe dismisses mini-player, keeping track & queue intact
        await container.read(playerProvider.notifier).togglePlayPause();
        await tester.pumpAndSettle();
        expect(container.read(playerProvider).isPlaying, isFalse);

        await tester.fling(
          find.byKey(const Key('mini_player_card')),
          const Offset(0, 120),
          600,
        );
        await tester.pumpAndSettle();
        expect(container.read(miniPlayerDismissedProvider), isTrue);
        expect(find.byKey(const Key('mini_player_card')), findsNothing);
        expect(container.read(playerProvider).track?.canonicalId, 'm1');
        expect(container.read(playerProvider).queue.length, 2);
        expect(container.read(playerProvider).isPlaying, isFalse);

        // Resume playback -> mini-player restores automatically
        await container.read(playerProvider.notifier).togglePlayPause();
        await tester.pumpAndSettle();
        expect(container.read(miniPlayerDismissedProvider), isFalse);
        expect(find.byKey(const Key('mini_player_card')), findsOneWidget);
      },
    );
  });

  group('Phase 3 — Spotify-Inspired Settings, Advanced & About', () {
    testWidgets(
      'Main Settings shows essential options, Advanced subpage, and About with MRH RAFI & GitHub',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Profile'), findsOneWidget);
        expect(find.text('Equalizer'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);
        expect(find.text('Feedback'), findsOneWidget);
        expect(find.text('About'), findsNothing);
        expect(find.text('MRH STUDIO'), findsOneWidget);
        expect(find.text('Developed by MRH RAFI'), findsOneWidget);
        expect(find.text('V1.0.5'), findsOneWidget);
        expect(find.text('https://github.com/MrhRafi3/SONORA'), findsNothing);
        expect(find.text('GPL-3.0 License'), findsNothing);
        expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const AdvancedSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Appearance & Accent Palette'), findsOneWidget);
        expect(find.text('Reduced Motion'), findsOneWidget);
        expect(find.text('Auto-Fetch Lyrics'), findsOneWidget);
        expect(find.text('Auto-Scroll Lyrics'), findsOneWidget);
        expect(find.text('Cache & Library Maintenance'), findsOneWidget);
      },
    );
  });
}
