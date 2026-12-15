import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../player/domain/ui_track.dart';
import '../../streaming/presentation/streaming_providers.dart';
import '../data/home_feed_cache_service.dart';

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
    this.recommendedAlbums = const [],
    this.popularArtists = const [],
    this.selectedGenre = 'All',
    this.isLoading = false,
    this.errorMessage,
  });

  final List<UiTrack> trendingTracks;
  final List<UiTrack> discoverTracks;
  final List<UiTrack> newReleaseTracks;
  final List<HomeAlbumSummary> recommendedAlbums;
  final List<HomeArtistSummary> popularArtists;
  final String selectedGenre;
  final bool isLoading;
  final String? errorMessage;

  HomeFeedState copyWith({
    List<UiTrack>? trendingTracks,
    List<UiTrack>? discoverTracks,
    List<UiTrack>? newReleaseTracks,
    List<HomeAlbumSummary>? recommendedAlbums,
    List<HomeArtistSummary>? popularArtists,
    String? selectedGenre,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HomeFeedState(
      trendingTracks: trendingTracks ?? this.trendingTracks,
      discoverTracks: discoverTracks ?? this.discoverTracks,
      newReleaseTracks: newReleaseTracks ?? this.newReleaseTracks,
      recommendedAlbums: recommendedAlbums ?? this.recommendedAlbums,
      popularArtists: popularArtists ?? this.popularArtists,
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
    if (!Platform.environment.containsKey('FLUTTER_TEST') && !_didLoadInitial) {
      _didLoadInitial = true;
      Future.microtask(_hydrateAndRefresh);
    }
    return const HomeFeedState();
  }

  Future<void> _hydrateAndRefresh() async {
    final cached = await _cacheService.load();
    if (!ref.mounted) return;
    if (cached != null &&
        (cached.trending.isNotEmpty ||
            cached.discover.isNotEmpty ||
            cached.newReleases.isNotEmpty)) {
      final allTracks = [
        ...cached.trending,
        ...cached.discover,
        ...cached.newReleases,
      ];
      state = state.copyWith(
        selectedGenre: cached.genre,
        trendingTracks: List.unmodifiable(cached.trending),
        discoverTracks: List.unmodifiable(cached.discover),
        newReleaseTracks: List.unmodifiable(cached.newReleases),
        recommendedAlbums: List.unmodifiable(_groupAlbums(allTracks)),
        popularArtists: List.unmodifiable(_groupArtists(allTracks)),
        isLoading: false,
        clearError: true,
      );
    }
    await loadFeed(genre: cached?.genre);
  }

  Future<void> selectGenre(String genre) async {
    if (state.selectedGenre == genre && state.trendingTracks.isNotEmpty) return;
    state = state.copyWith(selectedGenre: genre);
    await loadFeed(genre: genre);
  }

  Future<void> loadFeed({String? genre}) async {
    final activeGenre = genre ?? state.selectedGenre;
    final seq = ++_loadSeq;
    final hasWarmData =
        state.trendingTracks.isNotEmpty || state.discoverTracks.isNotEmpty;
    state = state.copyWith(isLoading: !hasWarmData, clearError: true);

    try {
      final repo = ref.read(unifiedCatalogRepositoryProvider);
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
      var failedCount = 0;

      void emitProgressive({required bool isFinal}) {
        if (!ref.mounted || seq != _loadSeq) return;
        final allTracks = [...trending, ...discover, ...newReleases];
        state = state.copyWith(
          trendingTracks: List.unmodifiable(trending),
          discoverTracks: List.unmodifiable(discover),
          newReleaseTracks: List.unmodifiable(newReleases),
          recommendedAlbums: List.unmodifiable(_groupAlbums(allTracks)),
          popularArtists: List.unmodifiable(_groupArtists(allTracks)),
          isLoading: !isFinal && trending.isEmpty && discover.isEmpty,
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

      await Future.wait<void>([
        runQuery(trendingQuery, 14, (list) => trending = list),
        runQuery(discoverQuery, 12, (list) => discover = list),
        runQuery(newReleasesQuery, 12, (list) => newReleases = list),
      ]);

      if (!ref.mounted || seq != _loadSeq) return;
      emitProgressive(isFinal: true);

      if (trending.isNotEmpty ||
          discover.isNotEmpty ||
          newReleases.isNotEmpty) {
        unawaited(
          _cacheService.save(
            genre: activeGenre,
            trending: trending,
            discover: discover,
            newReleases: newReleases,
          ),
        );
      }
    } catch (_) {
      if (!ref.mounted || seq != _loadSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: state.trendingTracks.isEmpty
            ? 'Unable to load online music feed. Check connection.'
            : null,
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
