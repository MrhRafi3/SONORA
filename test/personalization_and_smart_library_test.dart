import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/app/theme/theme_accent.dart';
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/library/data/drift_library_repository.dart';
import 'package:sonora/features/library/domain/entities.dart';
import 'package:sonora/features/library/domain/smart_playlist.dart';
import 'package:sonora/features/library/presentation/library_screen.dart';
import 'package:sonora/features/playlists/presentation/playlist_detail_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/appearance_settings_screen.dart';

void main() {
  group('Phase 08: Theme Accents & Personalization', () {
    test('ThemeAccentProvider defaults to roseBlush and switches accents', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(themeAccentProvider), ThemeAccent.roseBlush);

      container
          .read(themeAccentProvider.notifier)
          .setAccent(ThemeAccent.emeraldVelvet);
      expect(container.read(themeAccentProvider), ThemeAccent.emeraldVelvet);

      container
          .read(themeAccentProvider.notifier)
          .setAccent(ThemeAccent.sapphireTube);
      expect(container.read(themeAccentProvider), ThemeAccent.sapphireTube);
    });

    test('AppTheme.buildDarkTheme adapts to custom ThemeAccent', () {
      final darkEmerald = AppTheme.buildDarkTheme(
        accent: ThemeAccent.emeraldVelvet,
      );
      expect(
        darkEmerald.colorScheme.primary,
        ThemeAccent.emeraldVelvet.accentColor,
      );

      final ext = darkEmerald.extension<SonoraThemeExtension>();
      expect(ext, isNotNull);
      expect(ext!.accentGlow, ThemeAccent.emeraldVelvet.accentGlow);
      expect(ext.accentGold, ThemeAccent.emeraldVelvet.accentGold);
    });

    test('AppTheme.buildLightTheme adapts to custom ThemeAccent', () {
      final lightCopper = AppTheme.buildLightTheme(
        accent: ThemeAccent.roseCopper,
      );
      expect(
        lightCopper.colorScheme.primary,
        ThemeAccent.roseCopper.accentColor,
      );

      final ext = lightCopper.extension<SonoraThemeExtension>();
      expect(ext, isNotNull);
      expect(ext!.accentGlow, ThemeAccent.roseCopper.accentGlow);
    });
  });

  group('Phase 08: Smart Playlists & Filtering Domain Logic', () {
    final now = DateTime.now();

    final testTracks = [
      AudioTrack(
        id: 'track_1',
        sourceUri: 'file:///track1.flac',
        filePath: '/storage/track1.flac',
        title: 'Hi-Res Master Symphony',
        artist: 'Orchestra',
        album: 'Audiophile Collection',
        duration: const Duration(minutes: 5),
        fileExtension: 'flac',
        fileSizeBytes: 45000000,
        sampleRateHz: 96000,
        bitDepth: 24,
        dateAdded: now.subtract(const Duration(days: 3)),
        isFavorite: true,
      ),
      AudioTrack(
        id: 'track_2',
        sourceUri: 'file:///track2.mp3',
        filePath: '/storage/track2.mp3',
        title: 'Standard Acoustic Song',
        artist: 'Singer',
        album: 'Acoustic Sessions',
        duration: const Duration(minutes: 3),
        fileExtension: 'mp3',
        fileSizeBytes: 7000000,
        sampleRateHz: 44100,
        bitDepth: 16,
        dateAdded: now.subtract(const Duration(days: 1)),
        isFavorite: false,
      ),
      AudioTrack(
        id: 'track_3',
        sourceUri: 'file:///track3.wav',
        filePath: '/storage/track3.wav',
        title: 'Studio Pure Direct',
        artist: 'Jazz Trio',
        album: 'Blue Notes',
        duration: const Duration(minutes: 4),
        fileExtension: 'wav',
        fileSizeBytes: 50000000,
        sampleRateHz: 192000,
        bitDepth: 24,
        dateAdded: now,
        isFavorite: true,
      ),
    ];

    test('Favorites filter isolates starred tracks', () {
      final favorites = SmartPlaylistType.favorites.filter(testTracks);
      expect(favorites.length, 2);
      expect(favorites.map((t) => t.id), containsAll(['track_1', 'track_3']));
    });

    test(
      'Hi-Res Studio Masters isolates 24-bit / 96kHz+ / FLAC / WAV tracks',
      () {
        final hiRes = SmartPlaylistType.hiResMasters.filter(testTracks);
        expect(hiRes.length, 2);
        expect(hiRes.map((t) => t.id), containsAll(['track_1', 'track_3']));
      },
    );

    test('Lossless Vault filters FLAC and WAV audio', () {
      final lossless = SmartPlaylistType.losslessVault.filter(testTracks);
      expect(lossless.length, 2);
      expect(lossless.map((t) => t.id), containsAll(['track_1', 'track_3']));
    });

    test('Recently Added sorts tracks chronologically descending', () {
      final recents = SmartPlaylistType.recentlyAdded.filter(testTracks);
      expect(recents.first.id, 'track_3');
      expect(recents[1].id, 'track_2');
      expect(recents.last.id, 'track_1');
    });

    test('LibraryAudioFilter matches correct audio format profiles', () {
      expect(LibraryAudioFilter.all.matches(testTracks[0]), isTrue);
      expect(LibraryAudioFilter.all.matches(testTracks[1]), isTrue);

      expect(LibraryAudioFilter.hiRes.matches(testTracks[0]), isTrue);
      expect(LibraryAudioFilter.hiRes.matches(testTracks[1]), isFalse);

      expect(LibraryAudioFilter.lossless.matches(testTracks[0]), isTrue);
      expect(LibraryAudioFilter.lossless.matches(testTracks[1]), isFalse);
      expect(LibraryAudioFilter.lossless.matches(testTracks[2]), isTrue);

      expect(LibraryAudioFilter.standard.matches(testTracks[1]), isTrue);
      expect(LibraryAudioFilter.standard.matches(testTracks[0]), isFalse);
    });
  });

  group('Phase 08: Database Playlist CRUD & Reordering Integration', () {
    late AppDatabase db;
    late DriftLibraryRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftLibraryRepository(database: db);
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'Create, populate, reorder, and remove tracks in custom playlist',
      () async {
        final now = DateTime.now();

        // Seed 3 tracks
        await repo.database.batchInsertTracks([
          TracksCompanion.insert(
            id: 'song_a',
            sourceUri: 'file:///song_a.flac',
            filePath: '/storage/song_a.flac',
            title: 'Song Alpha',
            artist: 'Artist A',
            album: 'Album 1',
            durationMs: 180000,
            fileExtension: 'flac',
            fileSizeBytes: 20000000,
            dateAdded: now,
          ),
          TracksCompanion.insert(
            id: 'song_b',
            sourceUri: 'file:///song_b.flac',
            filePath: '/storage/song_b.flac',
            title: 'Song Beta',
            artist: 'Artist B',
            album: 'Album 2',
            durationMs: 200000,
            fileExtension: 'flac',
            fileSizeBytes: 22000000,
            dateAdded: now,
          ),
          TracksCompanion.insert(
            id: 'song_c',
            sourceUri: 'file:///song_c.flac',
            filePath: '/storage/song_c.flac',
            title: 'Song Gamma',
            artist: 'Artist C',
            album: 'Album 3',
            durationMs: 240000,
            fileExtension: 'flac',
            fileSizeBytes: 25000000,
            dateAdded: now,
          ),
        ]);

        // 1. Create playlist
        final playlist = await repo.createPlaylist('Late Night Listening');
        expect(playlist.name, 'Late Night Listening');

        // 2. Add tracks in initial order (Alpha, Beta, Gamma)
        await repo.addTrackToPlaylist(playlist.id, 'song_a');
        await repo.addTrackToPlaylist(playlist.id, 'song_b');
        await repo.addTrackToPlaylist(playlist.id, 'song_c');

        var playlistTracks = await repo.getTracksForPlaylist(playlist.id);
        expect(playlistTracks.length, 3);
        expect(playlistTracks.map((t) => t.id).toList(), [
          'song_a',
          'song_b',
          'song_c',
        ]);

        // 3. Reorder tracks to Gamma, Alpha, Beta
        await repo.reorderPlaylistTracks(playlist.id, [
          'song_c',
          'song_a',
          'song_b',
        ]);

        playlistTracks = await repo.getTracksForPlaylist(playlist.id);
        expect(playlistTracks.map((t) => t.id).toList(), [
          'song_c',
          'song_a',
          'song_b',
        ]);

        // 4. Remove Song Alpha
        await repo.removeTrackFromPlaylist(playlist.id, 'song_a');
        playlistTracks = await repo.getTracksForPlaylist(playlist.id);
        expect(playlistTracks.length, 2);
        expect(playlistTracks.map((t) => t.id).toList(), ['song_c', 'song_b']);

        // 5. Rename playlist
        await repo.renamePlaylist(playlist.id, 'Midnight Audiophile Session');
        final allPlaylists = await repo.database.watchAllPlaylists().first;
        expect(allPlaylists.first.name, 'Midnight Audiophile Session');

        // 6. Delete playlist
        await repo.deletePlaylist(playlist.id);
        final remainingPlaylists = await repo.database
            .watchAllPlaylists()
            .first;
        expect(remainingPlaylists, isEmpty);
      },
    );
  });

  group('Phase 08: Widget & UI Personalization Verification', () {
    testWidgets(
      'AppearanceSettingsScreen allows tapping and selecting audiophile accent color',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const AppearanceSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Audiophile Accents'), findsOneWidget);
        expect(find.text('Rose Blush'), findsOneWidget);

        // Verify all accents are rendered
        for (final accent in ThemeAccent.values) {
          expect(find.text(accent.name), findsOneWidget);
        }

        // Tap Emerald Velvet
        await tester.ensureVisible(find.text('Emerald Velvet'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Emerald Velvet'));
        await tester.pumpAndSettle();

        expect(container.read(themeAccentProvider), ThemeAccent.emeraldVelvet);
        expect(find.text('Emerald Velvet'), findsOneWidget);
      },
    );

    testWidgets(
      'LibraryScreen Playlists tab renders Online Collection controls',
      (tester) async {
        OnlineCollectionService.resetForTesting();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const LibraryScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();

        expect(find.text('New Playlist'), findsOneWidget);
        expect(find.text('Create Playlist'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );

    testWidgets(
      'PlaylistDetailScreen renders online playlist with controls and drag handles',
      (tester) async {
        OnlineCollectionService.resetForTesting();
        tester.view.physicalSize = const Size(1200, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);
        const t1 = UiTrack(
          id: 'remote:youtube_music:t1',
          title: 'Track One',
          artist: 'Artist One',
          album: 'Album One',
          duration: Duration(minutes: 3),
          audioFormat: 'OPUS',
          providerId: 'youtube_music',
          externalId: 't1',
          sourceRef: RemoteMediaSource(
            providerId: 'youtube_music',
            externalId: 't1',
          ),
        );
        const t2 = UiTrack(
          id: 'remote:youtube_music:t2',
          title: 'Track Two',
          artist: 'Artist Two',
          album: 'Album Two',
          duration: Duration(minutes: 3, seconds: 30),
          audioFormat: 'OPUS',
          providerId: 'youtube_music',
          externalId: 't2',
          sourceRef: RemoteMediaSource(
            providerId: 'youtube_music',
            externalId: 't2',
          ),
        );

        final p = container
            .read(onlineCollectionProvider.notifier)
            .createPlaylist(
              name: 'Acoustic Masterworks',
              initialTracks: [t1, t2],
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: PlaylistDetailScreen(
                playlistId: p.id,
                initialTitle: 'Acoustic Masterworks',
                isSmart: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Acoustic Masterworks'), findsWidgets);
        expect(find.text('Play all'), findsOneWidget);
        expect(find.text('Shuffle'), findsOneWidget);
        expect(find.text('Track One'), findsOneWidget);
        expect(find.text('Track Two'), findsOneWidget);
        expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(2));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );

    testWidgets(
      'LibraryScreen Liked Songs tab displays persisted liked tracks',
      (tester) async {
        OnlineCollectionService.resetForTesting();
        final container = ProviderContainer();
        addTearDown(container.dispose);

        const s1 = UiTrack(
          id: 'remote:youtube_music:s1',
          title: 'Master Symphony',
          artist: 'Orchestra',
          album: 'Online Collection',
          duration: Duration(minutes: 5),
          audioFormat: 'OPUS',
          providerId: 'youtube_music',
          externalId: 's1',
          sourceRef: RemoteMediaSource(
            providerId: 'youtube_music',
            externalId: 's1',
          ),
        );
        container.read(onlineCollectionProvider.notifier).toggleLike(s1);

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

        expect(find.text('Master Symphony'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );

    testWidgets(
      'HomeScreen renders Quick access cards for Liked Songs and Discover',
      (tester) async {
        OnlineCollectionService.resetForTesting();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Quick access'), findsOneWidget);
        expect(find.text('Liked Songs'), findsOneWidget);
        expect(find.text('Discover'), findsOneWidget);
        expect(find.text('Infinite Radio'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );
  });
}
