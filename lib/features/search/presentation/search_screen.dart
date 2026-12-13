import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/search_bar_field.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../library/presentation/library_providers.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../../streaming/presentation/streaming_providers.dart';

enum SearchSourceFilter { all, local, online }

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<String> _recentSearches = [];
  SearchSourceFilter _sourceFilter = SearchSourceFilter.all;
  Timer? _debounceTimer;
  String _debouncedOnlineQuery = '';
  int _onlinePage = 1;
  bool _isLoadingOnline = false;
  bool _hasMoreOnline = false;
  String? _onlineError;
  List<UiTrack> _onlineTracks = const [];
  int _onlineRequestSeq = 0;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    final trimmed = value.trim();
    ref.read(searchQueryProvider.notifier).setQuery(trimmed);
    _scheduleOnlineSearch(trimmed);
  }

  void _scheduleOnlineSearch(String query, {bool immediate = false}) {
    _debounceTimer?.cancel();
    if (query.isEmpty || _sourceFilter == SearchSourceFilter.local) {
      if (query.isEmpty) {
        setState(() {
          _debouncedOnlineQuery = '';
          _onlineTracks = const [];
          _onlineError = null;
          _isLoadingOnline = false;
          _hasMoreOnline = false;
          _onlinePage = 1;
        });
      }
      return;
    }

    if (immediate) {
      _executeOnlineSearch(query, page: 1);
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _executeOnlineSearch(query, page: 1);
    });
  }

  Future<void> _executeOnlineSearch(String query, {required int page}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final seq = ++_onlineRequestSeq;
    setState(() {
      _debouncedOnlineQuery = trimmed;
      _onlinePage = page;
      _isLoadingOnline = true;
      _onlineError = null;
      if (page == 1) {
        _onlineTracks = const [];
        _hasMoreOnline = false;
      }
    });

    try {
      final repo = ref.read(unifiedCatalogRepositoryProvider);
      final result = await repo.searchTracks(trimmed, page: page, limit: 15);
      if (!mounted || seq != _onlineRequestSeq) return;

      final mapped = result.tracks.map((t) => t.toUiTrack()).toList();
      final combined = page == 1
          ? mapped
          : _mergeUniqueTracks(_onlineTracks, mapped);

      String? errorMessage;
      if (combined.isEmpty && result.hasErrors) {
        errorMessage = result.providerErrors.values.first;
      }

      setState(() {
        _onlineTracks = combined;
        _hasMoreOnline = result.hasMore;
        _isLoadingOnline = false;
        _onlineError = errorMessage;
      });
    } catch (e) {
      if (!mounted || seq != _onlineRequestSeq) return;
      setState(() {
        _isLoadingOnline = false;
        _onlineError = e.toString();
      });
    }
  }

  List<UiTrack> _mergeUniqueTracks(
    List<UiTrack> existing,
    List<UiTrack> incoming,
  ) {
    final seen = existing.map((t) => t.canonicalId).toSet();
    final merged = List<UiTrack>.from(existing);
    for (final track in incoming) {
      if (seen.add(track.canonicalId)) {
        merged.add(track);
      }
    }
    return merged;
  }

  void _recordRecentSearch(String raw) {
    final term = raw.trim();
    if (term.isEmpty) return;
    setState(() {
      _recentSearches = [
        term,
        ..._recentSearches.where((e) => e.toLowerCase() != term.toLowerCase()),
      ].take(8).toList();
    });
  }

  void _applyRecentSearch(String term) {
    _searchController.text = term;
    _recordRecentSearch(term);
    final trimmed = term.trim();
    ref.read(searchQueryProvider.notifier).setQuery(trimmed);
    _scheduleOnlineSearch(trimmed, immediate: true);
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _onlineRequestSeq++;
    _searchController.clear();
    ref.read(searchQueryProvider.notifier).clear();
    setState(() {
      _debouncedOnlineQuery = '';
      _onlineTracks = const [];
      _onlineError = null;
      _isLoadingOnline = false;
      _hasMoreOnline = false;
      _onlinePage = 1;
    });
  }

  void _setSourceFilter(SearchSourceFilter filter) {
    if (_sourceFilter == filter) return;
    setState(() => _sourceFilter = filter);
    final query = ref.read(searchQueryProvider).trim();
    if (query.isNotEmpty &&
        filter != SearchSourceFilter.local &&
        _debouncedOnlineQuery != query) {
      _scheduleOnlineSearch(query, immediate: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final activeQuery = ref.watch(searchQueryProvider);
    final isShowcaseActive = ref.watch(libraryEmptyStateProvider);
    final hasRealMusic =
        (ref.watch(tracksStreamProvider).asData?.value ?? []).isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: SearchBarField(
                controller: _searchController,
                hintText: 'Search local library or online catalogs...',
                onChanged: _onSearch,
                onClear: _clearSearch,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  for (final filter in SearchSourceFilter.values) ...[
                    ChoiceChip(
                      label: Text(switch (filter) {
                        SearchSourceFilter.all => 'All',
                        SearchSourceFilter.local => 'Local',
                        SearchSourceFilter.online => 'Online',
                      }),
                      selected: _sourceFilter == filter,
                      onSelected: (_) => _setSourceFilter(filter),
                    ),
                    if (filter != SearchSourceFilter.online)
                      const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
            ),
            Expanded(
              child: activeQuery.isNotEmpty
                  ? _SearchResultsView(
                      query: activeQuery,
                      sourceFilter: _sourceFilter,
                      isShowcaseActive: isShowcaseActive,
                      playerState: playerState,
                      onlineTracks: _onlineTracks,
                      isLoadingOnline: _isLoadingOnline,
                      hasMoreOnline: _hasMoreOnline,
                      onlineError: _onlineError,
                      onLoadMoreOnline: () => _executeOnlineSearch(
                        activeQuery,
                        page: _onlinePage + 1,
                      ),
                      onRetryOnline: () =>
                          _executeOnlineSearch(activeQuery, page: 1),
                      onClear: _clearSearch,
                    )
                  : ListView(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.sm,
                      ),
                      children: [
                        // Recent Searches
                        if (_recentSearches.isNotEmpty) ...[
                          SectionHeader(
                            title: 'Recent Searches',
                            actionLabel: 'Clear',
                            onAction: () =>
                                setState(() => _recentSearches = []),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            child: Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.xs,
                              children: _recentSearches.map((term) {
                                return ActionChip(
                                  avatar: const Icon(
                                    Icons.history_rounded,
                                    size: 16,
                                  ),
                                  label: Text(term),
                                  onPressed: () => _applyRecentSearch(term),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],

                        // Audiophile Categories / Formats
                        SectionHeader(
                          title: hasRealMusic
                              ? 'Filter By Audio Format'
                              : 'Explore High-Resolution Formats',
                          subtitle: hasRealMusic
                              ? 'Quick searches across your indexed library'
                              : 'Quick filters for audiophile indexing',
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.xs,
                          ),
                          child: GridView.count(
                            crossAxisCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: AppSpacing.sm,
                            crossAxisSpacing: AppSpacing.sm,
                            childAspectRatio: 2.4,
                            children: hasRealMusic
                                ? [
                                    _CategoryCard(
                                      title: 'Lossless FLAC',
                                      subtitle: 'Uncompressed & high-res',
                                      icon: Icons.graphic_eq_rounded,
                                      color: AppColors.darkAccent,
                                      onTap: () => _applyRecentSearch('FLAC'),
                                    ),
                                    _CategoryCard(
                                      title: 'MP3 Collection',
                                      subtitle: 'Universal library tracks',
                                      icon: Icons.audiotrack_rounded,
                                      color: AppColors.darkAccentGold,
                                      onTap: () => _applyRecentSearch('MP3'),
                                    ),
                                    _CategoryCard(
                                      title: 'M4A / AAC',
                                      subtitle: 'Apple & encoded masters',
                                      icon: Icons.album_rounded,
                                      color: const Color(0xFF5DADE2),
                                      onTap: () => _applyRecentSearch('M4A'),
                                    ),
                                    _CategoryCard(
                                      title: 'WAV / PCM',
                                      subtitle: 'Studio uncompressed audio',
                                      icon: Icons.music_note_rounded,
                                      color: const Color(0xFF4EBA6F),
                                      onTap: () => _applyRecentSearch('WAV'),
                                    ),
                                  ]
                                : [
                                    _CategoryCard(
                                      title: 'Lossless FLAC',
                                      subtitle: '24-bit / 96–192 kHz',
                                      icon: Icons.graphic_eq_rounded,
                                      color: AppColors.darkAccent,
                                      onTap: () => _applyRecentSearch('FLAC'),
                                    ),
                                    _CategoryCard(
                                      title: 'Direct DSD',
                                      subtitle: 'Super Audio CD masters',
                                      icon: Icons.album_rounded,
                                      color: AppColors.darkAccentGold,
                                      onTap: () => _applyRecentSearch('DSD'),
                                    ),
                                    _CategoryCard(
                                      title: 'Chamber & Classical',
                                      subtitle: 'Dynamic range recordings',
                                      icon: Icons.music_note_rounded,
                                      color: const Color(0xFF5DADE2),
                                      onTap: () =>
                                          _applyRecentSearch('Debussy'),
                                    ),
                                    _CategoryCard(
                                      title: 'Acoustic Guitar',
                                      subtitle: 'Ribbon microphone captures',
                                      icon: Icons.audiotrack_rounded,
                                      color: const Color(0xFF4EBA6F),
                                      onTap: () =>
                                          _applyRecentSearch('Acoustic'),
                                    ),
                                  ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchResultsView extends ConsumerWidget {
  const _SearchResultsView({
    required this.query,
    required this.sourceFilter,
    required this.isShowcaseActive,
    required this.playerState,
    required this.onlineTracks,
    required this.isLoadingOnline,
    required this.hasMoreOnline,
    required this.onlineError,
    required this.onLoadMoreOnline,
    required this.onRetryOnline,
    required this.onClear,
  });

  final String query;
  final SearchSourceFilter sourceFilter;
  final bool isShowcaseActive;
  final PlayerState playerState;
  final List<UiTrack> onlineTracks;
  final bool isLoadingOnline;
  final bool hasMoreOnline;
  final String? onlineError;
  final VoidCallback onLoadMoreOnline;
  final VoidCallback onRetryOnline;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchResultsAsync = ref.watch(searchResultsProvider);

    return searchResultsAsync.when(
      data: (tracks) {
        List<UiTrack> localTracks = sourceFilter == SearchSourceFilter.online
            ? const []
            : tracks.map((t) => t.toUiTrack()).toList();

        // If real DB has no matches and showcase is active, filter showcase tracks
        if (sourceFilter != SearchSourceFilter.online &&
            localTracks.isEmpty &&
            isShowcaseActive) {
          final q = query.toLowerCase();
          localTracks = kShowcaseTracks.where((t) {
            return t.title.toLowerCase().contains(q) ||
                t.artist.toLowerCase().contains(q) ||
                t.album.toLowerCase().contains(q) ||
                t.audioFormat.toLowerCase().contains(q);
          }).toList();
        }

        final visibleOnlineTracks = sourceFilter == SearchSourceFilter.local
            ? const <UiTrack>[]
            : onlineTracks;

        final showOnlineSection = sourceFilter != SearchSourceFilter.local;
        final combinedQueue = [...localTracks, ...visibleOnlineTracks];

        if (localTracks.isEmpty &&
            visibleOnlineTracks.isEmpty &&
            !isLoadingOnline &&
            onlineError == null) {
          return EmptyStateView(
            title: 'No Matching Audio',
            message:
                'We could not find any tracks matching "$query". Try searching for artist, genre, or format.',
            icon: Icons.search_off_rounded,
            actionLabel: 'Clear Search',
            onAction: onClear,
          );
        }

        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            if (sourceFilter != SearchSourceFilter.online &&
                localTracks.isNotEmpty) ...[
              if (sourceFilter == SearchSourceFilter.all)
                const SectionHeader(title: 'Local Library'),
              for (final track in localTracks)
                TrackTile(
                  track: track,
                  isPlaying:
                      playerState.track?.canonicalId == track.canonicalId &&
                      playerState.isPlaying,
                  onTap: () => ref
                      .read(playerProvider.notifier)
                      .playTrack(track, queue: combinedQueue),
                  onMoreOptions: () =>
                      showTrackOptionsSheet(context, ref, track),
                ),
            ],
            if (showOnlineSection) ...[
              if (sourceFilter == SearchSourceFilter.all &&
                  (visibleOnlineTracks.isNotEmpty ||
                      isLoadingOnline ||
                      onlineError != null))
                const SectionHeader(title: 'Online Streaming'),
              if (onlineError != null && visibleOnlineTracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.cloud_off_rounded),
                      title: const Text('Online search unavailable'),
                      subtitle: Text(
                        onlineError!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: TextButton(
                        onPressed: onRetryOnline,
                        child: const Text('Retry'),
                      ),
                    ),
                  ),
                ),
              for (final track in visibleOnlineTracks)
                TrackTile(
                  track: track,
                  isPlaying:
                      playerState.track?.canonicalId == track.canonicalId &&
                      playerState.isPlaying,
                  onTap: () => ref
                      .read(playerProvider.notifier)
                      .playTrack(track, queue: combinedQueue),
                  onMoreOptions: () =>
                      showTrackOptionsSheet(context, ref, track),
                ),
              if (isLoadingOnline)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (hasMoreOnline)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: OutlinedButton(
                    onPressed: onLoadMoreOnline,
                    child: const Text('Load More Online Results'),
                  ),
                ),
            ],
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Search error: $err')),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.roundedMd,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: sonora.surfaceElevated,
            borderRadius: AppSpacing.roundedMd,
            border: Border.all(color: color.withValues(alpha: 0.25), width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.15),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
