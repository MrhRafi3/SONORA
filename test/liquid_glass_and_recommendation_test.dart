import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/features/collection/domain/collection_models.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/home/data/home_feed_cache_service.dart';
import 'package:sonora/features/home/data/taste_profile_service.dart';
import 'package:sonora/features/home/domain/recommendation_engine.dart';
import 'package:sonora/features/home/presentation/home_providers.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/widgets/lyrics_sheet.dart';
import 'package:sonora/features/settings/presentation/subpages/privacy_settings_screen.dart';
import 'package:sonora/shared/widgets/sonora_glass.dart';
import 'package:sonora/shared/widgets/sonora_overlay_host.dart';

UiTrack _track(String id, String title, String artist, {String album = ''}) {
  return UiTrack(
    id: id,
    title: title,
    artist: artist,
    album: album.isEmpty ? title : album,
    duration: const Duration(minutes: 3, seconds: 30),
    audioFormat: 'M4A',
    providerId: 'youtube_music',
    externalId: id,
  );
}

void main() {
  setUp(() {
    TasteProfileService.resetForTesting();
  });

  group('RecommendationEngine', () {
    const engine = RecommendationEngine();
    final now = DateTime(2026, 12, 21, 16, 0);

    test(
      'cold start produces zero maturity and preserves exploration pool',
      () {
        final catalog = [
          _track('c1', 'Song 1', 'Artist A'),
          _track('c2', 'Song 2', 'Artist B'),
          _track('c3', 'Song 3', 'Artist C'),
        ];

        final res = engine.rankAndBlendCandidates(
          personalizedCandidates: const [],
          catalogCandidates: catalog,
          collection: const OnlineCollectionState(),
          tasteProfile: const TasteProfileSnapshot(),
          now: now,
        );

        expect(res.maturity, 0.0);
        expect(res.seedArtists, isEmpty);
        expect(res.tracks.length, 3);
        expect(res.diversityRatio, 1.0);
      },
    );

    test(
      'distinguishes manual quick skip, accidental skip, buffering, and completion',
      () {
        // Accidental rapid skip (< 5s) -> neutral (ignored)
        expect(
          engine.isManualQuickSkip(
            playedMs: 2500,
            durationMs: 200000,
            isManualNext: true,
            isBufferingOrError: false,
          ),
          isFalse,
        );
        // Buffering/error -> never penalized as skip
        expect(
          engine.isManualQuickSkip(
            playedMs: 12000,
            durationMs: 200000,
            isManualNext: true,
            isBufferingOrError: true,
          ),
          isFalse,
        );
        // Genuine manual quick skip (12s / 200s = 6% < 20%)
        expect(
          engine.isManualQuickSkip(
            playedMs: 12000,
            durationMs: 200000,
            isManualNext: true,
            isBufferingOrError: false,
          ),
          isTrue,
        );
        // Completed listen (>= 75%)
        expect(
          engine.isCompletedListen(playedMs: 160000, durationMs: 200000),
          isTrue,
        );
        // Partial listen (40%) -> neither completed nor quick skip
        expect(
          engine.isCompletedListen(playedMs: 80000, durationMs: 200000),
          isFalse,
        );
      },
    );

    test(
      'likes outweigh search, repeat-play cap prevents inflation, and diversity caps at 2/artist',
      () {
        final liked = [
          _track('l1', 'Mon Ghumaye', 'Habib Wahid'),
          _track('l2', 'Din Gelo', 'Habib Wahid'),
          _track('l3', 'Alo', 'Tahsan'),
        ];
        // 10 completions of the exact same track on the same day should be capped at 2/day.
        final repeatedSignals = List.generate(
          10,
          (i) => TasteSignalEntry(
            trackId: 'remote:youtube_music:l1',
            artist: 'Habib Wahid',
            title: 'Mon Ghumaye',
            type: TasteSignalType.completion,
            timestamp: now.subtract(Duration(minutes: i * 10)),
            playedMs: 190000,
            durationMs: 210000,
          ),
        );

        final collection = OnlineCollectionState(
          likedSongs: liked,
          recentSearches: const ['Random Search Artist'],
        );
        final taste = TasteProfileSnapshot(signals: repeatedSignals);

        final affinities = engine.computeArtistAffinities(
          collection: collection,
          tasteProfile: taste,
          now: now,
        );

        expect(
          affinities['habib wahid']!.score,
          greaterThan(affinities['random search artist']!.score),
        );
        expect(
          affinities['habib wahid']!.score,
          lessThanOrEqualTo(engine.config.maxArtistScoreCeiling),
        );

        // Diversity cap: 5 candidate tracks from Habib Wahid -> at most 2 in shelf.
        final personalPool = [
          for (var i = 0; i < 5; i++)
            _track('h$i', 'Habib Song $i', 'Habib Wahid'),
          _track('t1', 'Tahsan Song 1', 'Tahsan'),
          _track('t2', 'Tahsan Song 2', 'Tahsan'),
        ];
        final explorePool = [
          _track('e1', 'Global 1', 'The Weeknd'),
          _track('e2', 'Global 2', 'Lana Del Rey'),
          _track('e3', 'Global 3', 'Taylor Swift'),
        ];

        final res = engine.rankAndBlendCandidates(
          personalizedCandidates: personalPool,
          catalogCandidates: explorePool,
          collection: collection,
          tasteProfile: taste,
          now: now,
          limit: 8,
        );

        final habibCount = res.tracks
            .where((t) => t.artist == 'Habib Wahid')
            .length;
        expect(habibCount, lessThanOrEqualTo(2));
        expect(res.diversityRatio, greaterThanOrEqualTo(0.5));
      },
    );

    test(
      'repeated skips strongly demote track while recent play applies cooldown',
      () {
        final skippedTrack = _track('sk1', 'Skipped Song', 'Some Artist');
        final recentTrack = _track('rc1', 'Recent Song', 'Other Artist');
        final taste = TasteProfileSnapshot(
          signals: [
            for (var i = 0; i < 3; i++)
              TasteSignalEntry(
                trackId: skippedTrack.canonicalId,
                artist: skippedTrack.artist,
                title: skippedTrack.title,
                type: TasteSignalType.quickSkip,
                timestamp: now.subtract(Duration(hours: i + 1)),
                playedMs: 10000,
                durationMs: 200000,
              ),
          ],
        );
        final collection = OnlineCollectionState(
          listeningHistory: [
            ListeningHistoryEntry(
              track: recentTrack,
              playedAt: now.subtract(const Duration(hours: 2)),
            ),
          ],
        );

        final penalties = engine.computeTrackPenalties(
          collection: collection,
          tasteProfile: taste,
          now: now,
        );

        expect(penalties[skippedTrack.canonicalId]!, lessThan(-4.0));
        expect(penalties[recentTrack.canonicalId]!, lessThan(0.0));
      },
    );
  });

  group('HomeFeedCacheSnapshot TTL', () {
    test('detects fresh vs stale public (6h) and personalized (3h) caches', () {
      final now = DateTime(2026, 12, 21, 16, 0);
      final fresh = HomeFeedCacheSnapshot(
        genre: 'All',
        trending: const [],
        discover: const [],
        newReleases: const [],
        savedAt: now.subtract(const Duration(hours: 2)),
        personalizedSavedAt: now.subtract(const Duration(hours: 1)),
      );
      expect(fresh.isPublicStale(now), isFalse);
      expect(fresh.isPersonalizedStale(now), isFalse);

      final stale = HomeFeedCacheSnapshot(
        genre: 'All',
        trending: const [],
        discover: const [],
        newReleases: const [],
        savedAt: now.subtract(const Duration(hours: 7)),
        personalizedSavedAt: now.subtract(const Duration(hours: 4)),
      );
      expect(stale.isPublicStale(now), isTrue);
      expect(stale.isPersonalizedStale(now), isTrue);
    });
  });

  group('Liquid Glass UI & Privacy Reset', () {
    testWidgets('SonoraGlassContainer.card renders without BackdropFilter', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: SonoraGlassContainer.card(child: Text('Glass Card')),
          ),
        ),
      );

      expect(find.text('Glass Card'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets(
      'Lyrics overlay mounts full-screen BackdropFilter blur and sharp glass sheet card',
      (tester) async {
        final track = _track('lyr1', 'Blinding Lights', 'The Weeknd');
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => Center(
                    child: ElevatedButton(
                      onPressed: () => showSonoraOverlaySheet<void>(
                        context: context,
                        ref: ref,
                        isScrollControlled: true,
                        builder: (_) => LyricsSheet(track: track),
                      ),
                      child: const Text('Open Lyrics'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Lyrics'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('overlay_background_blur')),
          findsOneWidget,
        );
        expect(find.byType(BackdropFilter), findsOneWidget);
        expect(
          find.byKey(const Key('floating_glass_info_card')),
          findsOneWidget,
        );
        expect(find.text('Blinding Lights'), findsOneWidget);
      },
    );

    testWidgets(
      'PrivacyPermissionsSettingsScreen clears taste signals and personalized state on confirmation',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container
            .read(tasteProfileProvider.notifier)
            .recordCompletion(
              _track('p1', 'Test Song', 'Habib Wahid'),
              playedMs: 180000,
              durationMs: 200000,
            );
        expect(container.read(tasteProfileProvider).signals.length, 1);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const PrivacyPermissionsSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final clearTile = find.text('Clear Taste & Recommendation History');
        await tester.scrollUntilVisible(clearTile, 200);
        await tester.tap(clearTile);
        await tester.pumpAndSettle();

        expect(
          find.text('Clear taste & recommendation history?'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
        await tester.pumpAndSettle();

        expect(container.read(tasteProfileProvider).signals, isEmpty);
        expect(container.read(homeFeedProvider).personalizedTracks, isEmpty);
      },
    );
  });
}
