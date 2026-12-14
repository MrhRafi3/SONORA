import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../player/domain/ui_track.dart';
import '../../streaming/presentation/streaming_providers.dart';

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

  bool _didLoadInitial = false;

  @override
  HomeFeedState build() {
    if (!Platform.environment.containsKey('FLUTTER_TEST') && !_didLoadInitial) {
      _didLoadInitial = true;
      Future.microtask(() => loadFeed());
    }
    return const HomeFeedState();
  }

  Future<void> selectGenre(String genre) async {
    if (state.selectedGenre == genre && state.trendingTracks.isNotEmpty) return;
    state = state.copyWith(selectedGenre: genre);
    await loadFeed(genre: genre);
  }

  Future<void> loadFeed({String? genre}) async {
    final activeGenre = genre ?? state.selectedGenre;
    state = state.copyWith(isLoading: true, clearError: true);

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

      final results = await Future.wait([
        repo.searchTracks(trendingQuery, limit: 14),
        repo.searchTracks(discoverQuery, limit: 12),
        repo.searchTracks(newReleasesQuery, limit: 12),
      ]);

      if (!ref.mounted) return;

      final trending = results[0].tracks.map((t) => t.toUiTrack()).toList();
      final discover = results[1].tracks.map((t) => t.toUiTrack()).toList();
      final newReleases = results[2].tracks.map((t) => t.toUiTrack()).toList();

      final allTracks = [...trending, ...discover, ...newReleases];
      final albums = _groupAlbums(allTracks);
      final artists = _groupArtists(allTracks);

      final allFailed =
          allTracks.isEmpty &&
          results.every((r) => r.providerErrors.isNotEmpty);

      state = state.copyWith(
        trendingTracks: List.unmodifiable(trending),
        discoverTracks: List.unmodifiable(discover),
        newReleaseTracks: List.unmodifiable(newReleases),
        recommendedAlbums: List.unmodifiable(albums),
        popularArtists: List.unmodifiable(artists),
        isLoading: false,
        errorMessage: allFailed
            ? 'Unable to reach online music catalog. Pull to refresh.'
            : null,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to load online music feed. Check connection.',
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
      return HomeAlbumSummary(
        id: 'alb_${entry.key.hashCode}',
        title: title,
        artist: first.artist,
        artworkUrl: first.artworkUrl,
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
      return HomeArtistSummary(
        name: entry.key,
        artworkUrl: entry.value.first.artworkUrl,
        tracks: List.unmodifiable(entry.value),
      );
    }).toList();
  }
}

final homeFeedProvider = NotifierProvider<HomeFeedNotifier, HomeFeedState>(
  HomeFeedNotifier.new,
);
