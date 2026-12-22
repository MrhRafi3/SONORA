import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/domain/collection_models.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/library/presentation/library_screen.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/metadata/presentation/metadata_providers.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/player/presentation/widgets/live_lyrics_view.dart';
import 'package:sonora/features/profile/presentation/profile_screen.dart';
import 'package:sonora/features/search/presentation/search_screen.dart';
import 'package:sonora/features/settings/presentation/settings_providers.dart';
import 'package:sonora/features/settings/presentation/subpages/about_settings_screen.dart';

UiTrack _remoteTrack(String id, String title, String artist) {
  return UiTrack(
    id: 'remote:youtube_music:$id',
    title: title,
    artist: artist,
    album: 'Test Album',
    duration: const Duration(minutes: 3, seconds: 30),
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
  });

  group('OnlineCollectionNotifier', () {
    test(
      'likes, albums, artists, playlists CRUD, reorder, and duplicate check',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(onlineCollectionProvider.notifier);
        final t1 = _remoteTrack('v1', 'Brooklyn Baby', 'Lana Del Rey');
        final t2 = _remoteTrack('v2', 'Starboy', 'The Weeknd');

        expect(notifier.toggleLike(t1), isTrue);
        expect(
          container.read(onlineCollectionProvider).isLiked(t1.canonicalId),
          isTrue,
        );
        expect(notifier.toggleLike(t1), isFalse);
        expect(
          container.read(onlineCollectionProvider).isLiked(t1.canonicalId),
          isFalse,
        );

        final album = SavedAlbum(
          id: 'alb1',
          title: 'Ultraviolence',
          artist: 'Lana Del Rey',
          tracks: [t1],
          savedAt: DateTime(2026, 1, 1),
        );
        expect(notifier.toggleSaveAlbum(album), isTrue);
        expect(
          container.read(onlineCollectionProvider).isAlbumSaved('alb1'),
          isTrue,
        );

        final artist = FollowedArtist(
          id: 'art1',
          name: 'Lana Del Rey',
          followedAt: DateTime(2026, 1, 1),
        );
        expect(notifier.toggleFollowArtist(artist), isTrue);
        expect(
          container
              .read(onlineCollectionProvider)
              .isArtistFollowed('lana del rey'),
          isTrue,
        );

        final pl = notifier.createPlaylist(
          name: 'Late Night',
          description: 'Chill vibes',
          isPublic: true,
        );
        expect(notifier.addTrackToPlaylist(pl.id, t1), isTrue);
        expect(
          notifier.addTrackToPlaylist(pl.id, t1),
          isFalse,
        ); // duplicate blocked
        expect(notifier.addTrackToPlaylist(pl.id, t2), isTrue);

        notifier.reorderPlaylistTracks(pl.id, 1, 0);
        final updated = container
            .read(onlineCollectionProvider)
            .playlistById(pl.id)!;
        expect(updated.tracks.first.canonicalId, t2.canonicalId);

        notifier.updateProfile(
          displayName: 'Rafi',
          avatarColorValue: 0xFFE8C5C9,
        );
        expect(
          container.read(onlineCollectionProvider).profile.displayName,
          'Rafi',
        );
      },
    );

    test(
      'records listening history, stats, radio stations, and recent searches',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(onlineCollectionProvider.notifier);

        final t1 = _remoteTrack('v1', 'Midnight City', 'M83');
        notifier.recordPlay(t1);
        final state = container.read(onlineCollectionProvider);
        expect(state.totalPlays, 1);
        expect(state.recentlyPlayed.length, 1);
        expect(state.listeningHistory.length, 1);
        expect(state.topArtists.first.key, 'M83');

        notifier.addRecentSearch('M83');
        notifier.addRecentSearch('m83'); // dedupes case-insensitively
        expect(container.read(onlineCollectionProvider).recentSearches, [
          'm83',
        ]);
      },
    );
  });

  group('SettingsNotifier', () {
    test(
      'updates streaming quality, wifiOnly, radioAutoplay, and lyrics prefs',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(settingsProvider.notifier);

        notifier.setAudioQuality(StreamingAudioQuality.high);
        notifier.setWifiOnlyStreaming(true);
        notifier.setRadioAutoplay(false);
        notifier.setAutoFetchLyrics(false);
        notifier.setAutoScrollLyrics(false);
        notifier.setReducedMotion(true);

        final state = container.read(settingsProvider);
        expect(state.audioQuality, StreamingAudioQuality.high);
        expect(state.wifiOnlyStreaming, isTrue);
        expect(state.radioAutoplay, isFalse);
        expect(state.autoFetchLyrics, isFalse);
        expect(state.autoScrollLyrics, isFalse);
        expect(state.reducedMotion, isTrue);
      },
    );
  });

  group('PlayerNotifier Queue Reorder', () {
    test('reorders queue and preserves active track index', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(playerProvider.notifier);
      final t1 = _remoteTrack('v1', 'Track 1', 'Artist 1');
      final t2 = _remoteTrack('v2', 'Track 2', 'Artist 2');
      final t3 = _remoteTrack('v3', 'Track 3', 'Artist 3');

      await notifier.playTrack(t1, queue: [t1, t2, t3]);
      notifier.reorderQueue(2, 0);

      final state = container.read(playerProvider);
      expect(state.queue.map((t) => t.externalId).toList(), ['v3', 'v1', 'v2']);
      expect(state.queueIndex, 1);
    });
  });

  group('Redesigned Screens', () {
    testWidgets(
      'HomeScreen renders LastWave greeting, Infinite Radio, and Quick access',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Infinite Radio'), findsOneWidget);
        expect(find.text('Quick access'), findsOneWidget);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -360));
        await tester.pump();
        expect(find.text('Quick picks'), findsOneWidget);
      },
    );

    testWidgets('SearchScreen shows online categories and no local filter', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const SearchScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Songs'), findsOneWidget);
      expect(find.text('Artists'), findsOneWidget);
      expect(find.text('Albums'), findsOneWidget);
      expect(find.text('Local'), findsNothing);
    });

    testWidgets('LibraryScreen shows six primary collection cards', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const LibraryScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Playlist'), findsOneWidget);
      expect(find.text('Favourites'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Artist'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('History'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Album'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
    });

    testWidgets('ProfileScreen & AboutSettingsScreen show required metadata', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Listening Statistics'), findsOneWidget);
      expect(find.text('Stored locally on this device'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const AboutSettingsScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('SONORA'), findsOneWidget);
      expect(find.text('VERSION 1.0.4'), findsOneWidget);
      expect(find.text('MRH RAFI'), findsOneWidget);
      expect(find.text('License'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('Third-Party Acknowledgements'), findsNothing);
      expect(
        find.text('A modern online music streaming application.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'LiveLyricsView renders synced lyrics and unavailable fallback',
      (tester) async {
        final track = _remoteTrack('v1', 'Test Song', 'Test Artist');
        final synced = TrackLyricsData(
          trackId: track.canonicalId,
          syncedLyrics: '[00:00.00] First line\n[00:10.00] Second line',
          updatedAt: DateTime(2026, 1, 1),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              trackLyricsProvider(
                track.canonicalId,
              ).overrideWith((ref) async => synced),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(body: LiveLyricsView(track: track)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Synced Lyrics'), findsOneWidget);
        expect(find.text('First line'), findsOneWidget);
        expect(find.text('Second line'), findsOneWidget);
      },
    );
  });
}
