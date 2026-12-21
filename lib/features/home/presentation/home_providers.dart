import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/platform_env.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../player/domain/ui_track.dart';
import '../../streaming/presentation/streaming_providers.dart';
import '../data/home_feed_cache_service.dart';
import '../data/taste_profile_service.dart';

@immutable
class HomeAlbumSummary {
  const HomeAlbumSummary({
    required this.id,
    required this.title,
    required this.artist,
    this.artworkUrl,
    required this.tracks,
  });

  final String id;
  final String title;
  final String artist;
  final String? artworkUrl;
  final List<UiTrack> tracks;
}

@immutable
class HomeArtistSummary {
  const HomeArtistSummary({
    required this.name,
    this.artworkUrl,
    required this.tracks,
  });

  final String name;
  final String? artworkUrl;
  final List<UiTrack> tracks;
}

@immutable
class HomeFeedState {
  const HomeFeedState({
    this.trendingTracks = const [],
    this.discoverTracks = const [],
    this.newReleaseTracks = const [],
    this.personalizedTracks = const [],
    this.recommendedAlbums = const [],
    this.popularArtists = const [],
    this.seedArtists = const [],
    this.personalizationMaturity = 0.0,
    this.selectedGenre = 'All',
    this.isLoading = false,
    this.errorMessage,
  });

  final List<UiTrack> trendingTracks;
  final List<UiTrack> discoverTracks;
  final List<UiTrack> newReleaseTracks;
  final List<UiTrack> personalizedTracks;
  final List<HomeAlbumSummary> recommendedAlbums;
  final List<HomeArtistSummary> popularArtists;
  final List<String> seedArtists;
  final double personalizationMaturity;
  final String selectedGenre;
  final bool isLoading;
  final String? errorMessage;

  HomeFeedState copyWith({
    List<UiTrack>? trendingTracks,
    List<UiTrack>? discoverTracks,
    List<UiTrack>? newReleaseTracks,
    List<UiTrack>? personalizedTracks,
    List<HomeAlbumSummary>? recommendedAlbums,
    List<HomeArtistSummary>? popularArtists,
    List<String>? seedArtists,
    double? personalizationMaturity,
    String? selectedGenre,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HomeFeedState(
      trendingTracks: trendingTracks ?? this.trendingTracks,
      discoverTracks: discoverTracks ?? this.discoverTracks,
      newReleaseTracks: newReleaseTracks ?? this.newReleaseTracks,
      personalizedTracks: personalizedTracks ?? this.personalizedTracks,
      recommendedAlbums: recommendedAlbums ?? this.recommendedAlbums,
      popularArtists: popularArtists ?? this.popularArtists,
      seedArtists: seedArtists ?? this.seedArtists,
      personalizationMaturity:
          personalizationMaturity ?? this.personalizationMaturity,
      selectedGenre: selectedGenre ?? this.selectedGenre,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class HomeFeedNotifier extends Notifier<HomeFeedState> {
  static const List<String> genres = [
    'All',
    'Pop',
    'Rock',
    'Indie',
    'Electronic',
    'Hip-Hop',
    'Lo-Fi',
    'Jazz',
  ];

  static const _cacheService = HomeFeedCacheService();

  bool _didLoadInitial = false;
  int _loadSeq = 0;

  @override
  HomeFeedState build() {
    if (!isFlutterTest && !_didLoadInitial) {
      _didLoadInitial = true;
      Future.microtask(_hydrateAndRefresh);
    }
    return const HomeFeedState();
  }

  Future<void> _hydrateAndRefresh() async {
    final cached = await _cacheService.load();
    if (!ref.mounted) return;
    final now = DateTime.now();
    if (cached != null &&
        (cached.trending.isNotEmpty ||
            cached.discover.isNotEmpty ||
            cached.newReleases.isNotEmpty ||
            cached.personalized.isNotEmpty)) {
      final allTracks = [
        ...cached.personalized,
        ...cached.trending,
        ...cached.discover,
        ...cached.newReleases,
      ];
      state = state.copyWith(
        selectedGenre: cached.genre,
        trendingTracks: List.unmodifiable(cached.trending),
        discoverTracks: List.unmodifiable(cached.discover),
        newReleaseTracks: List.unmodifiable(cached.newReleases),
        personalizedTracks: List.unmodifiable(cached.personalized),
        recommendedAlbums: List.unmodifiable(_groupAlbums(allTracks)),
        popularArtists: List.unmodifiable(_groupArtists(allTracks)),
        isLoading: false,
        clearError: true,
      );

      // Skip immediate network fetch if both public & personalized caches are fresh.
      if (!cached.isPublicStale(now) && !cached.isPersonalizedStale(now)) {
        return;
      }
    }
    await loadFeed(genre: cached?.genre);
  }

  Future<void> selectGenre(String genre) async {
    if (state.selectedGenre == genre && state.trendingTracks.isNotEmpty) return;
    state = state.copyWith(selectedGenre: genre);
    await loadFeed(genre: genre);
  }

  /// Clears derived personalized recommendations in memory and disk cache
  /// while preserving public cached shelves.
  Future<void> clearPersonalizedRecommendations() async {
    state = state.copyWith(
      personalizedTracks: const [],
      seedArtists: const [],
      personalizationMaturity: 0.0,
    );
    await _cacheService.clearPersonalized();
  }

  Future<void> loadFeed({String? genre}) async {
    final activeGenre = genre ?? state.selectedGenre;
    final seq = ++_loadSeq;
    final hasWarmData =
        state.trendingTracks.isNotEmpty ||
        state.discoverTracks.isNotEmpty ||
        state.personalizedTracks.isNotEmpty;
    state = state.copyWith(isLoading: !hasWarmData, clearError: true);

    try {
      final repo = ref.read(unifiedCatalogRepositoryProvider);
      final engine = ref.read(recommendationEngineProvider);
      final collection = ref.read(onlineCollectionProvider);
      final tasteProfile = ref.read(tasteProfileProvider);
      final now = DateTime.now();

      final maturity = engine.computeMaturity(
        collection: collection,
        tasteProfile: tasteProfile,
        now: now,
      );
      final seedArtists = maturity >= 0.15
          ? engine.selectSeedArtists(
              collection: collection,
              tasteProfile: tasteProfile,
              now: now,
              limit: 2,
            )
          : const <String>[];

      final trendingQuery = activeGenre == 'All'
          ? 'top hits official audio'
          : '$activeGenre music official audio';
      final discoverQuery = activeGenre == 'All'
          ? 'indie electronic chill vibes'
          : '$activeGenre essential mix';
      final newReleasesQuery = activeGenre == 'All'
          ? 'new music 2025 2026 official'
          : 'new $activeGenre releases';

      var trending = state.trendingTracks;
      var discover = state.discoverTracks;
      var newReleases = state.newReleaseTracks;
      final personalizedPool = <UiTrack>[];
      var personalized = state.personalizedTracks;
      var failedCount = 0;
      DateTime? lastEmitAt;

      void emitProgressive({required bool isFinal}) {
        if (!ref.mounted || seq != _loadSeq) return;
        final emitNow = DateTime.now();
        final hadData =
            state.trendingTracks.isNotEmpty ||
            state.discoverTracks.isNotEmpty ||
            state.personalizedTracks.isNotEmpty;
        // Coalesce rapid partial provider updates (180ms) to avoid rebuild storms
        // during Splash -> Home handoff, while always emitting immediately on
        // first arrival or final completion.
        if (!isFinal &&
            hadData &&
            lastEmitAt != null &&
            emitNow.difference(lastEmitAt!) <
                const Duration(milliseconds: 180)) {
          return;
        }
        lastEmitAt = emitNow;
        final catalogPool = [...trending, ...discover, ...newReleases];
        if (maturity >= 0.15 &&
            (personalizedPool.isNotEmpty || catalogPool.isNotEmpty)) {
          final ranked = engine.rankAndBlendCandidates(
            personalizedCandidates: personalizedPool,
            catalogCandidates: catalogPool,
            collection: collection,
            tasteProfile: tasteProfile,
            now: now,
            limit: 14,
          );
          if (ranked.tracks.isNotEmpty) {
            personalized = ranked.tracks;
          }
        }
        final allTracks = [...personalized, ...catalogPool];
        state = state.copyWith(
          trendingTracks: List.unmodifiable(trending),
          discoverTracks: List.unmodifiable(discover),
          newReleaseTracks: List.unmodifiable(newReleases),
          personalizedTracks: List.unmodifiable(personalized),
          seedArtists: List.unmodifiable(seedArtists),
          personalizationMaturity: maturity,
          recommendedAlbums: List.unmodifiable(_groupAlbums(allTracks)),
          popularArtists: List.unmodifiable(_groupArtists(allTracks)),
          isLoading: !isFinal && allTracks.isEmpty,
          errorMessage: isFinal && allTracks.isEmpty && failedCount >= 3
              ? 'Unable to reach online music catalog. Pull to refresh.'
              : null,
        );
      }

      Future<void> runQuery(
        String query,
        int limit,
        void Function(List<UiTrack> tracks) apply,
      ) async {
        try {
          final res = await repo.searchTracks(
            query,
            limit: limit,
            onPartialResult: (partial) {
              if (!ref.mounted || seq != _loadSeq || partial.tracks.isEmpty) {
                return;
              }
              apply(partial.tracks.map((t) => t.toUiTrack()).toList());
              emitProgressive(isFinal: false);
            },
          );
          if (!ref.mounted || seq != _loadSeq) return;
          if (res.tracks.isNotEmpty) {
            apply(res.tracks.map((t) => t.toUiTrack()).toList());
          } else if (res.providerErrors.isNotEmpty) {
            failedCount++;
          }
          emitProgressive(isFinal: false);
        } catch (_) {
          failedCount++;
        }
      }

      final tasks = <Future<void>>[
        runQuery(trendingQuery, 14, (list) => trending = list),
        runQuery(discoverQuery, 12, (list) => discover = list),
        runQuery(newReleasesQuery, 12, (list) => newReleases = list),
        for (final artist in seedArtists)
          runQuery('$artist official audio', 8, (list) {
            personalizedPool.addAll(list);
          }),
      ];

      await Future.wait<void>(tasks);

      if (!ref.mounted || seq != _loadSeq) return;
      emitProgressive(isFinal: true);

      if (trending.isNotEmpty ||
          discover.isNotEmpty ||
          newReleases.isNotEmpty ||
          personalized.isNotEmpty) {
        unawaited(
          _cacheService.save(
            genre: activeGenre,
            trending: trending,
            discover: discover,
            newReleases: newReleases,
            personalized: personalized,
          ),
        );
      }
    } catch (_) {
      if (!ref.mounted || seq != _loadSeq) return;
      // Preserve stale cached recommendations on network failure.
      final hasAny =
          state.trendingTracks.isNotEmpty ||
          state.discoverTracks.isNotEmpty ||
          state.personalizedTracks.isNotEmpty;
      state = state.copyWith(
        isLoading: false,
        errorMessage: hasAny
            ? null
            : 'Unable to load online music feed. Check connection.',
      );
    }
  }

  List<HomeAlbumSummary> _groupAlbums(List<UiTrack> tracks) {
    final map = <String, List<UiTrack>>{};
    for (final t in tracks) {
      final albumName = t.album.trim();
      final key = (albumName.isEmpty || albumName.toLowerCase() == 'single')
          ? '${t.artist.toLowerCase()}::${t.title.toLowerCase()}'
          : '${t.artist.toLowerCase()}::${albumName.toLowerCase()}';
      map.putIfAbsent(key, () => []).add(t);
    }
    return map.entries.take(10).map((entry) {
      final first = entry.value.first;
      final title = first.album.isNotEmpty && first.album != 'Single'
          ? first.album
          : first.title;
      final artworkUrl = entry.value
          .map((t) => t.artworkUrl)
          .firstWhere(
            (url) => url != null && url.trim().isNotEmpty,
            orElse: () => null,
          );
      return HomeAlbumSummary(
        id: 'alb_${entry.key.hashCode}',
        title: title,
        artist: first.artist,
        artworkUrl: artworkUrl,
        tracks: List.unmodifiable(entry.value),
      );
    }).toList();
  }

  List<HomeArtistSummary> _groupArtists(List<UiTrack> tracks) {
    final map = <String, List<UiTrack>>{};
    for (final t in tracks) {
      final artist = t.artist.split(RegExp(r'[,&•]')).first.trim();
      if (artist.isEmpty) continue;
      map.putIfAbsent(artist, () => []).add(t);
    }
    return map.entries.take(10).map((entry) {
      final artworkUrl = entry.value
          .map((t) => t.artworkUrl)
          .firstWhere(
            (url) => url != null && url.trim().isNotEmpty,
            orElse: () => null,
          );
      return HomeArtistSummary(
        name: entry.key,
        artworkUrl: artworkUrl,
        tracks: List.unmodifiable(entry.value),
      );
    }).toList();
  }
}

final homeFeedProvider = NotifierProvider<HomeFeedNotifier, HomeFeedState>(
  HomeFeedNotifier.new,
);
