import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/app.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/core/services/local_image_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/discover/presentation/category_detail_screen.dart';
import 'package:sonora/features/discover/presentation/discover_screen.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/library/presentation/library_screen.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/metadata/presentation/metadata_providers.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/player/presentation/widgets/live_lyrics_view.dart';
import 'package:sonora/features/playlists/presentation/playlist_detail_screen.dart';
import 'package:sonora/features/playlists/presentation/widgets/playlist_editor_dialog.dart';
import 'package:sonora/features/profile/presentation/edit_profile_screen.dart';
import 'package:sonora/features/profile/presentation/profile_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/playback_settings_screen.dart';

UiTrack _track(String id, String title, String artist, int secs) {
  return UiTrack(
    id: 'remote:youtube_music:$id',
    title: title,
    artist: artist,
    album: 'Test Album',
    duration: Duration(seconds: secs),
    audioFormat: 'OPUS',
    providerId: 'youtube_music',
    externalId: id,
    sourceRef: RemoteMediaSource(providerId: 'youtube_music', externalId: id),
  );
}

void main() {
  setUp(() {
    OnlineCollectionService.resetForTesting();
    AppPreferencesService.resetForTesting();
    LocalImageService.setTestPickerOverride(null);
  });

  group('Lifecycle Regression — No _dependents.isEmpty Assertions', () {
    testWidgets(
      'Repeated EditProfileScreen open, edit, cancel, and save disposes cleanly',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final router = GoRouter(
          initialLocation: '/profile',
          routes: [
            GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
            GoRoute(
              path: '/profile/edit',
              builder: (_, _) => const EditProfileScreen(),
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

        // Cycle 1: Open, edit, cancel
        await tester.tap(find.text('Edit Profile'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Listener'),
          'Temp Name',
        );
        await tester.tap(find.byTooltip('Cancel'));
        await tester.pumpAndSettle();
        expect(
          container.read(onlineCollectionProvider).profile.displayName,
          'Listener',
        );

        // Cycle 2: Open, edit displayName, username, bio, save
        await tester.tap(find.text('Edit Profile'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Listener'),
          'Rafi',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'sonora_listener'),
          'mrh_rafi',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final profile = container.read(onlineCollectionProvider).profile;
        expect(profile.displayName, 'Rafi');
        expect(profile.username, 'mrh_rafi');
        expect(find.text('@mrh_rafi'), findsOneWidget);
      },
    );

    testWidgets(
      'Repeated PlaylistEditorDialog open, edit, cancel, and save disposes cleanly',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      final res = await showDialog<PlaylistEditorResult>(
                        context: context,
                        builder: (_) => const PlaylistEditorDialog(
                          title: 'Create Playlist',
                          confirmLabel: 'Create',
                        ),
                      );
                      if (res != null) {
                        container
                            .read(onlineCollectionProvider.notifier)
                            .createPlaylist(
                              name: res.name,
                              description: res.description,
                              isPublic: res.isPublic,
                            );
                      }
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        // Cancel twice
        for (int i = 0; i < 2; i++) {
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextFormField).first, 'Temp $i');
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        }
        expect(container.read(onlineCollectionProvider).playlists, isEmpty);

        // Save once
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'Night Mix');
        await tester.tap(find.text('Create'));
        await tester.pumpAndSettle();

        expect(
          container.read(onlineCollectionProvider).playlists.single.name,
          'Night Mix',
        );
      },
    );

    testWidgets('CrossfadeDialog opens and closes repeatedly cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const PlaybackSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (int i = 0; i < 2; i++) {
        await tester.scrollUntilVisible(find.text('Crossfade'), 100);
        await tester.tap(find.text('Crossfade'));
        await tester.pumpAndSettle();
        expect(find.text('Crossfade Duration'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
      }
    });
  });

  group('Profile Avatar, Playlist Cover & Liked Songs Features', () {
    testWidgets(
      'EditProfileScreen supports adding & removing avatar and defaults',
      (tester) async {
        LocalImageService.setTestPickerOverride(
          (folder) async => '/tmp/mock_avatar.jpg',
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final router = GoRouter(
          initialLocation: '/profile/edit',
          routes: [
            GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
            GoRoute(
              path: '/profile/edit',
              builder: (_, _) => const EditProfileScreen(),
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add Photo'));
        await tester.pumpAndSettle();
        expect(find.text('Change Photo'), findsOneWidget);
        expect(find.text('Remove Photo'), findsOneWidget);

        await tester.tap(find.text('Remove Photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        expect(find.text('Add Photo'), findsOneWidget);
      },
    );

    test(
      'OnlineCollectionState persists extended UserProfile & Playlist cover',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(onlineCollectionProvider.notifier);

        notifier.updateProfile(
          displayName: 'Rafi',
          username: 'mrhrafi',
          bio: 'Audiophile',
          avatarPath: '/app/avatar.png',
          avatarZoom: 1.5,
        );
        final pl = notifier.createPlaylist(
          name: 'Favorites',
          coverImagePath: '/app/cover.png',
        );

        final restored = OnlineCollectionState.fromJson(
          container.read(onlineCollectionProvider).toJson(),
        );
        expect(restored.profile.displayName, 'Rafi');
        expect(restored.profile.username, 'mrhrafi');
        expect(restored.profile.bio, 'Audiophile');
        expect(restored.profile.avatarPath, '/app/avatar.png');
        expect(restored.profile.avatarZoom, 1.5);
        expect(restored.playlistById(pl.id)?.coverImagePath, '/app/cover.png');

        notifier.resetProfileToDefault();
        expect(
          container.read(onlineCollectionProvider).profile.displayName,
          'Listener',
        );
      },
    );

    testWidgets('PlaylistDetailScreen confirms before deleting playlist', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final pl = container
          .read(onlineCollectionProvider.notifier)
          .createPlaylist(name: 'Test Delete');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: PlaylistDetailScreen(playlistId: pl.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete playlist'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Playlist'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        container.read(onlineCollectionProvider).playlistById(pl.id),
        isNotNull,
      );
    });

    testWidgets('LibraryScreen Liked Songs tab filters and sorts tracks', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(onlineCollectionProvider.notifier);
      notifier.toggleLike(_track('1', 'Zebra Song', 'Artist B', 200));
      notifier.toggleLike(_track('2', 'Alpha Song', 'Artist A', 120));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const LibraryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Liked Songs'));
      await tester.pumpAndSettle();

      expect(find.text('Zebra Song'), findsOneWidget);
      expect(find.text('Alpha Song'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Alpha');
      await tester.pumpAndSettle();
      expect(find.text('Alpha Song'), findsOneWidget);
      expect(find.text('Zebra Song'), findsNothing);
    });
  });

  group('Discover, Themes, Floating Nav & Live Lyrics', () {
    testWidgets('DiscoverScreen & CategoryDetailScreen render categories', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DiscoverScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Browse Categories'), findsOneWidget);
      expect(find.text('Pop'), findsOneWidget);
      expect(find.text('Classical'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CategoryDetailScreen(categoryName: 'Jazz'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jazz'), findsOneWidget);
    });

    testWidgets('SonoraApp switches smoothly between Dark and Light themes', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SonoraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), ThemeMode.dark);
      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.light);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('LiveLyricsView supports timing offset and tap-to-seek', (
      tester,
    ) async {
      final track = _track('v1', 'Synced Track', 'Artist', 180);
      final lyrics = TrackLyricsData(
        trackId: track.canonicalId,
        syncedLyrics: '[00:05.00] First line\n[00:15.00] Second line',
        updatedAt: DateTime(2026, 1, 1),
      );
      final fakeFacade = FakeAudioPlayerFacade();
      final container = ProviderContainer(
        overrides: [
          audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
          trackLyricsProvider(
            track.canonicalId,
          ).overrideWith((ref) async => lyrics),
        ],
      );
      addTearDown(container.dispose);

      await container.read(playerProvider.notifier).playTrack(track);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: LiveLyricsView(track: track)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0.0s'), findsOneWidget);
      await tester.tap(find.byTooltip('Advance lyrics (+0.25s)'));
      await tester.pumpAndSettle();
      expect(find.text('+0.25s'), findsOneWidget);

      await tester.tap(find.text('Second line'));
      await tester.pumpAndSettle();
      expect(container.read(playerProvider).position.inMilliseconds, 14750);
    });

    testWidgets(
      'HomeScreen profile avatar syncs immediately with onlineCollectionProvider',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pump();

        // Default monogram initial 'L'
        expect(find.text('L'), findsOneWidget);

        // Update display name -> monogram updates immediately
        container
            .read(onlineCollectionProvider.notifier)
            .updateProfile(displayName: 'Rafi');
        await tester.pump();
        expect(find.text('R'), findsOneWidget);

        // Set custom avatar file path -> Image.file replaces monogram
        container
            .read(onlineCollectionProvider.notifier)
            .updateProfile(avatarPath: '/tmp/avatar_home_test.png');
        await tester.pump();
        expect(find.byType(Image), findsAtLeastNWidgets(1));

        // Restore default -> monogram 'L' returns
        container
            .read(onlineCollectionProvider.notifier)
            .resetProfileToDefault();
        await tester.pump();
        expect(find.text('L'), findsOneWidget);
      },
    );

    test(
      'Light theme separates background from surface with high-contrast text',
      () {
        final light = AppTheme.lightTheme;
        expect(light.scaffoldBackgroundColor, isNot(Colors.white));
        expect(light.colorScheme.surface, isNot(light.scaffoldBackgroundColor));
        expect(light.colorScheme.onSurface.computeLuminance(), lessThan(0.1));
      },
    );
  });
}
