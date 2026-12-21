import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/search_bar_field.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_skeleton.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/domain/collection_models.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../home/presentation/home_providers.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../../streaming/presentation/streaming_providers.dart';

enum SearchCategoryFilter { all, songs, artists, albums, playlists, genres }

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  SearchCategoryFilter _category = SearchCategoryFilter.all;
  Timer? _debounceTimer;
  String _debouncedQuery = '';
  int _page = 1;
  bool _isLoading = false;
  bool _hasMore = false;
  String? _error;
  List<UiTrack> _tracks = const [];
  int _requestSeq = 0;

  static const List<String> _suggestions = [
    'Lana Del Rey',
    'The Weeknd',
    'Tame Impala',
    'Daft Punk',
    'Radiohead',
    'Arctic Monkeys',
    'Cigarettes After Sex',
    'Billie Eilish',
  ];

  static const List<({String name, Color color})> _genres = [
    (name: 'Pop', color: Color(0xFF6B4249)),
    (name: 'Indie', color: Color(0xFF5D6242)),
    (name: 'Rock', color: Color(0xFF5C423B)),
    (name: 'Electronic', color: Color(0xFF3E5663)),
    (name: 'Hip-Hop', color: Color(0xFF4F465C)),
    (name: 'Lo-Fi', color: Color(0xFF3D524A)),
    (name: 'Jazz', color: Color(0xFF5E4E39)),
    (name: 'Ambient', color: Color(0xFF394457)),
  ];

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final trimmed = value.trim();
    _debounceTimer?.cancel();
    if (trimmed.isEmpty) {
      setState(() {
        _debouncedQuery = '';
        _tracks = const [];
        _error = null;
        _isLoading = false;
        _hasMore = false;
        _page = 1;
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      _executeSearch(trimmed, page: 1);
    });
  }

  void _onSubmitted(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    _debounceTimer?.cancel();
    ref.read(onlineCollectionProvider.notifier).addRecentSearch(trimmed);
    _executeSearch(trimmed, page: 1);
  }

  void _selectQuery(String query) {
    _searchController.text = query;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: query.length),
    );
    ref.read(onlineCollectionProvider.notifier).addRecentSearch(query);
    _executeSearch(query, page: 1);
  }

  Future<void> _executeSearch(String query, {required int page}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    if (page == 1 &&
        _debouncedQuery.toLowerCase() == trimmed.toLowerCase() &&
        (_isLoading || (_tracks.isNotEmpty && _error == null))) {
      return;
    }

    final seq = ++_requestSeq;
    setState(() {
      _debouncedQuery = trimmed;
      _page = page;
      _isLoading = true;
      _error = null;
      if (page == 1) {
        _tracks = const [];
        _hasMore = false;
      }
    });

    try {
      final repo = ref.read(unifiedCatalogRepositoryProvider);
      final effectiveQuery = _category == SearchCategoryFilter.genres
          ? '$trimmed genre music'
          : trimmed;
      final result = await repo.searchTracks(
        effectiveQuery,
        page: page,
        limit: 18,
        onPartialResult: (partial) {
          if (!mounted || seq != _requestSeq) return;
          final mapped = partial.tracks.map((t) => t.toUiTrack()).toList();
          final combined = page == 1 ? mapped : _mergeUnique(_tracks, mapped);
          if (combined.isNotEmpty) {
            setState(() {
              _tracks = combined;
              _hasMore = partial.hasMore;
            });
          }
        },
      );
      if (!mounted || seq != _requestSeq) return;

      final mapped = result.tracks.map((t) => t.toUiTrack()).toList();
      final combined = page == 1 ? mapped : _mergeUnique(_tracks, mapped);

      String? err;
      if (combined.isEmpty && result.hasErrors) {
        err = result.providerErrors.values.first;
      }

      setState(() {
        _tracks = combined;
        _hasMore = result.hasMore;
        _isLoading = false;
        _error = err;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _isLoading = false;
        _error = 'Unable to search right now. Please try again.';
      });
    }
  }

  List<UiTrack> _mergeUnique(List<UiTrack> current, List<UiTrack> incoming) {
    final seen = current.map((t) => t.canonicalId).toSet();
    final merged = List<UiTrack>.from(current);
    for (final t in incoming) {
      if (seen.add(t.canonicalId)) merged.add(t);
    }
    return merged;
  }

  static String? _classifyVersion(String title) {
    final lower = title.toLowerCase();
    if (RegExp(r'\b(remix|mix|edit|vip|bootleg)\b').hasMatch(lower)) {
      return 'Remix';
    }
    if (RegExp(r'\b(cover|tribute|karaoke)\b').hasMatch(lower)) {
      return 'Cover';
    }
    if (RegExp(r'\b(live|concert|session)\b').hasMatch(lower)) {
      return 'Live';
    }
    if (RegExp(r'\b(acoustic|unplugged)\b').hasMatch(lower)) {
      return 'Acoustic';
    }
    if (RegExp(r'\b(instrumental)\b').hasMatch(lower)) {
      return 'Instrumental';
    }
    return 'Original';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final collection = ref.watch(onlineCollectionProvider);
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(
                'Search',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SearchBarField(
                controller: _searchController,
                hintText: 'Songs, artists, albums, genres...',
                onChanged: _onSearchChanged,
                onSubmitted: _onSubmitted,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  for (final cat in SearchCategoryFilter.values) ...[
                    ChoiceChip(
                      label: Text(_categoryLabel(cat)),
                      selected: _category == cat,
                      showCheckmark: false,
                      selectedColor: theme.colorScheme.primary.withValues(
                        alpha: 0.22,
                      ),
                      backgroundColor: sonora.surfaceElevated,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: _category == cat
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _category == cat
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.8,
                              ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppSpacing.roundedFull,
                        side: BorderSide(
                          color: _category == cat
                              ? theme.colorScheme.primary.withValues(alpha: 0.5)
                              : theme.colorScheme.outline.withValues(
                                  alpha: 0.35,
                                ),
                        ),
                      ),
                      onSelected: (_) {
                        setState(() => _category = cat);
                        if (_debouncedQuery.isNotEmpty) {
                          _executeSearch(_debouncedQuery, page: 1);
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _debouncedQuery.isEmpty
                  ? _buildDiscoveryView(context, collection.recentSearches)
                  : _buildResultsView(
                      context,
                      currentTrackId: currentTrackId,
                      isPlaying: isPlaying,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _categoryLabel(SearchCategoryFilter cat) {
    return switch (cat) {
      SearchCategoryFilter.all => 'All',
      SearchCategoryFilter.songs => 'Songs',
      SearchCategoryFilter.artists => 'Artists',
      SearchCategoryFilter.albums => 'Albums',
      SearchCategoryFilter.playlists => 'Playlists',
      SearchCategoryFilter.genres => 'Genres',
    };
  }

  Widget _buildDiscoveryView(
    BuildContext context,
    List<String> recentSearches,
  ) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        172,
      ),
      children: [
        if (recentSearches.isNotEmpty) ...[
          Row(
            children: [
              Text(
                'Recent searches',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => ref
                    .read(onlineCollectionProvider.notifier)
                    .clearRecentSearches(),
                child: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: recentSearches
                .map(
                  (q) => InputChip(
                    label: Text(q),
                    onPressed: () => _selectQuery(q),
                    onDeleted: () => ref
                        .read(onlineCollectionProvider.notifier)
                        .removeRecentSearch(q),
                    backgroundColor: sonora.surfaceElevated,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        Text(
          'Suggested searches',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              [
                    ...ref.watch(homeFeedProvider.select((f) => f.seedArtists)),
                    ..._suggestions,
                  ]
                  .fold<List<String>>([], (acc, item) {
                    final norm = item.trim().toLowerCase();
                    if (norm.isNotEmpty &&
                        !acc.any((e) => e.toLowerCase() == norm)) {
                      acc.add(item.trim());
                    }
                    return acc;
                  })
                  .take(10)
                  .map(
                    (s) => ActionChip(
                      avatar: Icon(
                        Icons.trending_up_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(s),
                      backgroundColor: sonora.surfaceElevated.withValues(
                        alpha: 0.78,
                      ),
                      onPressed: () => _selectQuery(s),
                    ),
                  )
                  .toList(),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Browse genres',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.35,
          ),
          itemCount: _genres.length,
          itemBuilder: (context, index) {
            final genre = _genres[index];
            return InkWell(
              onTap: () =>
                  context.push('/category/${Uri.encodeComponent(genre.name)}'),
              borderRadius: AppSpacing.roundedLg,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  borderRadius: AppSpacing.roundedLg,
                  gradient: LinearGradient(
                    colors: [genre.color, genre.color.withValues(alpha: 0.72)],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                alignment: Alignment.centerLeft,
                child: Text(
                  genre.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildResultsView(
    BuildContext context, {
    required String? currentTrackId,
    required bool isPlaying,
  }) {
    if (_isLoading && _tracks.isEmpty) {
      return const TrackListSkeleton(itemCount: 6);
    }

    if (_error != null && _tracks.isEmpty) {
      return EmptyStateView(
        icon: Icons.wifi_off_rounded,
        title: 'Search unavailable',
        message: _error!,
        actionLabel: 'Retry',
        onAction: () => _executeSearch(_debouncedQuery, page: 1),
      );
    }

    if (_tracks.isEmpty) {
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        message: 'Try a different song title, artist, or album.',
      );
    }

    if (_category == SearchCategoryFilter.artists) {
      return _buildArtistsList(context);
    }
    if (_category == SearchCategoryFilter.albums) {
      return _buildAlbumsList(context);
    }
    if (_category == SearchCategoryFilter.playlists) {
      return _buildMixPlaylistsList(context);
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 172),
      itemCount: _tracks.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _tracks.length) {
          if (!_isLoading) {
            Future.microtask(
              () => _executeSearch(_debouncedQuery, page: _page + 1),
            );
          }
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }

        final track = _tracks[index];
        final isCurrent = currentTrackId == track.canonicalId;
        final version = _classifyVersion(track.title);
        final subtitle = version == null
            ? track.artist
            : '${track.artist} • $version';

        return TrackTile(
          track: track.copyWith(artist: subtitle),
          isPlaying: isCurrent && isPlaying,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            ref
                .read(onlineCollectionProvider.notifier)
                .addRecentSearch(_debouncedQuery);
            ref.read(playerProvider.notifier).playTrack(track, queue: _tracks);
          },
          onMoreOptions: () =>
              showTrackOptionsSheet(context, ref, track, queue: _tracks),
        );
      },
    );
  }

  Widget _buildArtistsList(BuildContext context) {
    final theme = Theme.of(context);
    final collection = ref.watch(onlineCollectionProvider);
    final grouped = <String, List<UiTrack>>{};
    for (final t in _tracks) {
      final name = t.artist.split(RegExp(r'[,&•]')).first.trim();
      if (name.isEmpty) continue;
      grouped.putIfAbsent(name, () => []).add(t);
    }
    final artists = grouped.entries.toList();

    return ListView.builder(
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final entry = artists[index];
        final followed = collection.isArtistFollowed(entry.key);
        return ListTile(
          leading: SonoraArtwork(
            size: 48,
            borderRadius: AppSpacing.roundedFull,
            artworkUrl: entry.value.first.artworkUrl,
          ),
          title: Text(
            entry.key,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text('${entry.value.length} matching tracks'),
          trailing: TextButton(
            onPressed: () {
              ref
                  .read(onlineCollectionProvider.notifier)
                  .toggleFollowArtist(
                    FollowedArtist(
                      id: 'art_${entry.key.toLowerCase().hashCode}',
                      name: entry.key,
                      artworkUrl: entry.value.first.artworkUrl,
                      followedAt: DateTime.now(),
                    ),
                  );
            },
            child: Text(followed ? 'Following' : 'Follow'),
          ),
          onTap: () => ref
              .read(playerProvider.notifier)
              .playTrack(entry.value.first, queue: entry.value),
        );
      },
    );
  }

  Widget _buildAlbumsList(BuildContext context) {
    final theme = Theme.of(context);
    final collection = ref.watch(onlineCollectionProvider);
    final grouped = <String, List<UiTrack>>{};
    for (final t in _tracks) {
      final albumTitle = t.album.isNotEmpty && t.album != 'Single'
          ? t.album
          : t.title;
      final key = '${t.artist.toLowerCase()}::${albumTitle.toLowerCase()}';
      grouped.putIfAbsent(key, () => []).add(t);
    }
    final albums = grouped.entries.toList();

    return ListView.builder(
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final entry = albums[index];
        final first = entry.value.first;
        final title = first.album.isNotEmpty && first.album != 'Single'
            ? first.album
            : first.title;
        final albumId = 'alb_${entry.key.hashCode}';
        final saved = collection.isAlbumSaved(albumId);
        return ListTile(
          leading: SonoraArtwork(
            size: 50,
            borderRadius: AppSpacing.roundedSm,
            artworkUrl: first.artworkUrl,
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            '${first.artist} • ${entry.value.length} tracks',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            icon: Icon(
              saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: saved ? theme.colorScheme.primary : null,
            ),
            onPressed: () {
              ref
                  .read(onlineCollectionProvider.notifier)
                  .toggleSaveAlbum(
                    SavedAlbum(
                      id: albumId,
                      title: title,
                      artist: first.artist,
                      artworkUrl: first.artworkUrl,
                      tracks: entry.value,
                      savedAt: DateTime.now(),
                    ),
                  );
            },
          ),
          onTap: () => ref
              .read(playerProvider.notifier)
              .playTrack(entry.value.first, queue: entry.value),
        );
      },
    );
  }

  Widget _buildMixPlaylistsList(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: AppSpacing.insetsMd,
      children: [
        ListTile(
          shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedLg),
          tileColor: context.sonoraTheme.surfaceElevated,
          leading: SonoraArtwork(
            size: 52,
            borderRadius: AppSpacing.roundedMd,
            artworkUrl: _tracks.first.artworkUrl,
          ),
          title: Text(
            '$_debouncedQuery Mix',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text('${_tracks.length} online tracks • Instant playlist'),
          trailing: Icon(
            Icons.play_circle_fill_rounded,
            size: 36,
            color: theme.colorScheme.primary,
          ),
          onTap: () => ref
              .read(playerProvider.notifier)
              .playTrack(_tracks.first, queue: _tracks),
        ),
      ],
    );
  }
}
