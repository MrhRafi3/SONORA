import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/search_bar_field.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../downloads/presentation/download_providers.dart';
import '../../downloads/presentation/widgets/collection_download_button.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import 'collection_providers.dart';

enum LikedSongsSortOrder { recent, title, artist, duration }

/// Dedicated Liked Songs screen opened directly from Home's Liked Songs card.
///
/// Displays the user's liked tracks with filter/sort and explicit play/shuffle
/// controls without auto-playing on open.
class LikedSongsScreen extends ConsumerStatefulWidget {
  const LikedSongsScreen({super.key});

  @override
  ConsumerState<LikedSongsScreen> createState() => _LikedSongsScreenState();
}

class _LikedSongsScreenState extends ConsumerState<LikedSongsScreen> {
  final TextEditingController _filterCtrl = TextEditingController();
  String _filter = '';
  bool _offlineOnly = false;
  LikedSongsSortOrder _sortOrder = LikedSongsSortOrder.recent;

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  List<UiTrack> _filteredAndSorted(List<UiTrack> liked) {
    final q = _filter.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<UiTrack>.from(liked)
        : liked
              .where(
                (t) =>
                    t.title.toLowerCase().contains(q) ||
                    t.artist.toLowerCase().contains(q) ||
                    t.album.toLowerCase().contains(q),
              )
              .toList();

    switch (_sortOrder) {
      case LikedSongsSortOrder.recent:
        break;
      case LikedSongsSortOrder.title:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LikedSongsSortOrder.artist:
        filtered.sort(
          (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
        );
      case LikedSongsSortOrder.duration:
        filtered.sort((a, b) => a.duration.compareTo(b.duration));
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final liked = ref.watch(
      onlineCollectionProvider.select((s) => s.likedSongs),
    );
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final downloads = ref.watch(downloadsProvider);

    final sorted = _filteredAndSorted(liked);
    final items = _offlineOnly
        ? sorted
              .where((t) => downloads.isDownloaded(t.canonicalId))
              .toList(growable: false)
        : sorted;
    final artworks = [
      for (final t in liked)
        ArtworkSource(path: t.artworkPath, url: t.artworkUrl),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Liked Songs')),
      body: SafeArea(
        bottom: false,
        child: liked.isEmpty
            ? EmptyStateView(
                icon: Icons.favorite_border_rounded,
                title: 'No liked songs yet',
                message: 'Tap the heart on any song to save it here.',
                actionLabel: 'Discover Music',
                onAction: () => context.push('/discover'),
              )
            : Column(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    padding: AppSpacing.insetsMd,
                    decoration: BoxDecoration(
                      color: sonora.surfaceElevated,
                      borderRadius: AppSpacing.roundedXl,
                      border: Border.all(
                        color: theme.colorScheme.outline.withValues(
                          alpha: 0.25,
                        ),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            SonoraArtworkCollage(
                              size: 72,
                              borderRadius: AppSpacing.roundedLg,
                              sources: artworks,
                              fallback: Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  borderRadius: AppSpacing.roundedLg,
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.16,
                                  ),
                                ),
                                child: Icon(
                                  Icons.favorite_rounded,
                                  size: 32,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Liked Songs',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${liked.length} ${liked.length == 1 ? 'track' : 'tracks'}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<LikedSongsSortOrder>(
                              initialValue: _sortOrder,
                              tooltip: 'Sort liked songs',
                              icon: const Icon(Icons.sort_rounded),
                              onSelected: (v) => setState(() => _sortOrder = v),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: LikedSongsSortOrder.recent,
                                  child: Text('Recently Liked'),
                                ),
                                PopupMenuItem(
                                  value: LikedSongsSortOrder.title,
                                  child: Text('Title'),
                                ),
                                PopupMenuItem(
                                  value: LikedSongsSortOrder.artist,
                                  child: Text('Artist'),
                                ),
                                PopupMenuItem(
                                  value: LikedSongsSortOrder.duration,
                                  child: Text('Duration'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (items.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: SonoraPillButton(
                                  label: 'Play all',
                                  icon: Icons.play_arrow_rounded,
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .playTrack(items.first, queue: items),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: SonoraPillButton(
                                  label: 'Shuffle',
                                  icon: Icons.shuffle_rounded,
                                  isSecondary: true,
                                  onPressed: () {
                                    final shuffled = List<UiTrack>.from(items)
                                      ..shuffle();
                                    ref
                                        .read(playerProvider.notifier)
                                        .playTrack(
                                          shuffled.first,
                                          queue: shuffled,
                                        );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: SearchBarField(
                      controller: _filterCtrl,
                      hintText: 'Filter liked songs...',
                      onChanged: (v) => setState(() => _filter = v),
                      onClear: () => setState(() => _filter = ''),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('Offline Only'),
                          selected: _offlineOnly,
                          onSelected: (v) => setState(() => _offlineOnly = v),
                        ),
                        const Spacer(),
                        CollectionDownloadButton(tracks: liked),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: items.isEmpty
                        ? const Center(child: Text('No matching liked songs'))
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 120),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final track = items[index];
                              return Row(
                                children: [
                                  Expanded(
                                    child: TrackTile(
                                      track: track,
                                      isPlaying:
                                          currentTrackId == track.canonicalId &&
                                          isPlaying,
                                      onTap: () => ref
                                          .read(playerProvider.notifier)
                                          .playTrack(track, queue: items),
                                      onMoreOptions: () =>
                                          showTrackOptionsSheet(
                                            context,
                                            ref,
                                            track,
                                            queue: items,
                                          ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove from Liked Songs',
                                    icon: Icon(
                                      Icons.favorite_rounded,
                                      size: 20,
                                      color: theme.colorScheme.primary,
                                    ),
                                    onPressed: () => ref
                                        .read(onlineCollectionProvider.notifier)
                                        .toggleLike(track),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}
