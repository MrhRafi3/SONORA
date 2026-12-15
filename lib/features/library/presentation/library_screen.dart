import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/search_bar_field.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_overlay_host.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/domain/collection_models.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../../playlists/presentation/widgets/playlist_editor_dialog.dart';

enum LibraryTab { playlists, liked, albums, artists, history, radio }

enum LikedSortOrder { recent, title, artist, duration }

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  LibraryTab _tab = LibraryTab.playlists;
  final TextEditingController _likedFilterCtrl = TextEditingController();
  String _likedFilter = '';
  LikedSortOrder _likedSort = LikedSortOrder.recent;

  @override
  void dispose() {
    _likedFilterCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreatePlaylistDialog() async {
    final result = await showSonoraOverlayDialog<PlaylistEditorResult>(
      context: context,
      ref: ref,
      builder: (_) => const PlaylistEditorDialog(
        title: 'Create Playlist',
        confirmLabel: 'Create',
      ),
    );
    if (!mounted || result == null) return;
    ref
        .read(onlineCollectionProvider.notifier)
        .createPlaylist(
          name: result.name,
          description: result.description,
          isPublic: result.isPublic,
          coverImagePath: result.coverImagePath,
        );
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
              child: Row(
                children: [
                  Text(
                    'Library',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  SonoraPillButton(
                    label: 'New Playlist',
                    icon: Icons.add_rounded,
                    isSecondary: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    onPressed: _showCreatePlaylistDialog,
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  for (final tab in LibraryTab.values) ...[
                    ChoiceChip(
                      label: Text(_tabLabel(tab)),
                      selected: _tab == tab,
                      showCheckmark: false,
                      selectedColor: theme.colorScheme.primary.withValues(
                        alpha: 0.22,
                      ),
                      backgroundColor: sonora.surfaceElevated,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: _tab == tab
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _tab == tab
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.8,
                              ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppSpacing.roundedFull,
                        side: BorderSide(
                          color: _tab == tab
                              ? theme.colorScheme.primary.withValues(alpha: 0.5)
                              : theme.colorScheme.outline.withValues(
                                  alpha: 0.35,
                                ),
                        ),
                      ),
                      onSelected: (_) => setState(() => _tab = tab),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: switch (_tab) {
                LibraryTab.playlists => _buildPlaylistsTab(context, collection),
                LibraryTab.liked => _buildLikedTab(
                  context,
                  collection.likedSongs,
                  currentTrackId,
                  isPlaying,
                ),
                LibraryTab.albums => _buildAlbumsTab(
                  context,
                  collection.savedAlbums,
                ),
                LibraryTab.artists => _buildArtistsTab(
                  context,
                  collection.followedArtists,
                ),
                LibraryTab.history => _buildHistoryTab(
                  context,
                  collection.listeningHistory,
                  currentTrackId,
                  isPlaying,
                ),
                LibraryTab.radio => _buildRadioTab(
                  context,
                  collection.savedRadioStations,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  String _tabLabel(LibraryTab tab) {
    return switch (tab) {
      LibraryTab.playlists => 'Playlists',
      LibraryTab.liked => 'Liked Songs',
      LibraryTab.albums => 'Albums',
      LibraryTab.artists => 'Artists',
      LibraryTab.history => 'History',
      LibraryTab.radio => 'Radio',
    };
  }

  Widget _buildPlaylistsTab(
    BuildContext context,
    OnlineCollectionState collection,
  ) {
    if (collection.playlists.isEmpty) {
      return EmptyStateView(
        icon: Icons.queue_music_rounded,
        title: 'No playlists yet',
        message: 'Create a playlist to organize your favorite online tracks.',
        actionLabel: 'Create Playlist',
        onAction: _showCreatePlaylistDialog,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 172),
      itemCount: collection.playlists.length,
      itemBuilder: (context, index) {
        final pl = collection.playlists[index];
        return ListTile(
          leading: SonoraPlaylistArtwork(
            playlist: pl,
            size: 52,
            borderRadius: AppSpacing.roundedMd,
          ),
          title: Text(
            pl.name,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${pl.tracks.length} tracks • ${pl.isPublic ? 'Public' : 'Private'}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push(
            '/playlist/${pl.id}?name=${Uri.encodeComponent(pl.name)}',
          ),
        );
      },
    );
  }

  List<UiTrack> _filteredAndSortedLikes(List<UiTrack> liked) {
    final q = _likedFilter.trim().toLowerCase();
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

    switch (_likedSort) {
      case LikedSortOrder.recent:
        break;
      case LikedSortOrder.title:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LikedSortOrder.artist:
        filtered.sort(
          (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
        );
      case LikedSortOrder.duration:
        filtered.sort((a, b) => a.duration.compareTo(b.duration));
    }
    return filtered;
  }

  Widget _buildLikedTab(
    BuildContext context,
    List<UiTrack> liked,
    String? currentTrackId,
    bool isPlaying,
  ) {
    if (liked.isEmpty) {
      return EmptyStateView(
        icon: Icons.favorite_border_rounded,
        title: 'No liked songs yet',
        message: 'Tap the heart on any song to save it here.',
        actionLabel: 'Discover Music',
        onAction: () => context.push('/discover'),
      );
    }

    final items = _filteredAndSortedLikes(liked);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: SearchBarField(
            controller: _likedFilterCtrl,
            hintText: 'Filter liked songs...',
            onChanged: (v) => setState(() => _likedFilter = v),
            onClear: () => setState(() => _likedFilter = ''),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            8,
            AppSpacing.md,
            4,
          ),
          child: Row(
            children: [
              Text(
                '${items.length} songs',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(width: 8),
              PopupMenuButton<LikedSortOrder>(
                initialValue: _likedSort,
                tooltip: 'Sort liked songs',
                onSelected: (v) => setState(() => _likedSort = v),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: LikedSortOrder.recent,
                    child: Text('Recently Liked'),
                  ),
                  PopupMenuItem(
                    value: LikedSortOrder.title,
                    child: Text('Title'),
                  ),
                  PopupMenuItem(
                    value: LikedSortOrder.artist,
                    child: Text('Artist'),
                  ),
                  PopupMenuItem(
                    value: LikedSortOrder.duration,
                    child: Text('Duration'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sort_rounded, size: 16),
                      const SizedBox(width: 4),
                      Text(switch (_likedSort) {
                        LikedSortOrder.recent => 'Recent',
                        LikedSortOrder.title => 'Title',
                        LikedSortOrder.artist => 'Artist',
                        LikedSortOrder.duration => 'Duration',
                      }, style: Theme.of(context).textTheme.labelMedium),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (items.isNotEmpty) ...[
                IconButton(
                  tooltip: 'Add all to queue',
                  icon: const Icon(Icons.add_to_queue_rounded, size: 20),
                  onPressed: () {
                    for (final t in items) {
                      ref.read(playerProvider.notifier).addToQueue(t);
                    }
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added ${items.length} tracks to queue'),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Shuffle all',
                  icon: const Icon(Icons.shuffle_rounded, size: 20),
                  onPressed: () {
                    final shuffled = List<UiTrack>.from(items)..shuffle();
                    ref
                        .read(playerProvider.notifier)
                        .playTrack(shuffled.first, queue: shuffled);
                  },
                ),
                SonoraPillButton(
                  label: 'Play all',
                  icon: Icons.play_arrow_rounded,
                  isSecondary: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  onPressed: () => ref
                      .read(playerProvider.notifier)
                      .playTrack(items.first, queue: items),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('No matching liked songs'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 172),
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
                            onMoreOptions: () => showTrackOptionsSheet(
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
                            color: Theme.of(context).colorScheme.primary,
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
    );
  }

  Widget _buildAlbumsTab(BuildContext context, List<SavedAlbum> albums) {
    if (albums.isEmpty) {
      return EmptyStateView(
        icon: Icons.album_outlined,
        title: 'No saved albums',
        message: 'Save albums from Search or track options to find them here.',
        actionLabel: 'Browse Search',
        onAction: () => context.go('/search'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 172),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return ListTile(
          leading: SonoraArtwork(
            size: 52,
            borderRadius: AppSpacing.roundedSm,
            artworkUrl: album.effectiveArtworkUrl,
          ),
          title: Text(
            album.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${album.artist} • ${album.tracks.length} tracks',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => ref
                .read(onlineCollectionProvider.notifier)
                .toggleSaveAlbum(album),
          ),
          onTap: () {
            if (album.tracks.isNotEmpty) {
              ref
                  .read(playerProvider.notifier)
                  .playTrack(album.tracks.first, queue: album.tracks);
            }
          },
        );
      },
    );
  }

  Widget _buildArtistsTab(BuildContext context, List<FollowedArtist> artists) {
    if (artists.isEmpty) {
      return EmptyStateView(
        icon: Icons.person_outline_rounded,
        title: 'No followed artists',
        message: 'Follow artists from Search or track options.',
        actionLabel: 'Find Artists',
        onAction: () => context.go('/search'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 172),
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return ListTile(
          leading: SonoraArtwork(
            size: 48,
            borderRadius: AppSpacing.roundedFull,
            artworkUrl: artist.artworkUrl,
          ),
          title: Text(artist.name),
          trailing: TextButton(
            onPressed: () => ref
                .read(onlineCollectionProvider.notifier)
                .toggleFollowArtist(artist),
            child: const Text('Unfollow'),
          ),
          onTap: () => context.go('/search'),
        );
      },
    );
  }

  Widget _buildHistoryTab(
    BuildContext context,
    List<ListeningHistoryEntry> history,
    String? currentTrackId,
    bool isPlaying,
  ) {
    if (history.isEmpty) {
      return EmptyStateView(
        icon: Icons.history_rounded,
        title: 'No listening history yet',
        message: 'Songs you stream will appear here automatically.',
        actionLabel: 'Explore Home',
        onAction: () => context.go('/'),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Row(
            children: [
              Text(
                '${history.length} recent plays',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Spacer(),
              TextButton(
                onPressed: () =>
                    ref.read(onlineCollectionProvider.notifier).clearHistory(),
                child: const Text('Clear history'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 172),
            itemCount: history.length,
            itemBuilder: (context, index) {
              final entry = history[index];
              final track = entry.track;
              return TrackTile(
                track: track,
                isPlaying: currentTrackId == track.canonicalId && isPlaying,
                onTap: () => ref
                    .read(playerProvider.notifier)
                    .playTrack(
                      track,
                      queue: history.map((e) => e.track).toList(),
                    ),
                onMoreOptions: () => showTrackOptionsSheet(context, ref, track),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRadioTab(
    BuildContext context,
    List<SavedRadioStation> stations,
  ) {
    if (stations.isEmpty) {
      return EmptyStateView(
        icon: Icons.radio_rounded,
        title: 'No saved radio stations',
        message: 'Start Infinite Radio from Home or any track to listen.',
        actionLabel: 'Start Infinite Radio',
        onAction: () => ref.read(playerProvider.notifier).startInfiniteRadio(),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 172),
      itemCount: stations.length,
      itemBuilder: (context, index) {
        final station = stations[index];
        return ListTile(
          leading: SonoraArtwork(
            size: 48,
            borderRadius: AppSpacing.roundedMd,
            artworkUrl: station.artworkUrl,
          ),
          title: Text(station.name),
          subtitle: Text('Seed: ${station.seedQuery}'),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => ref
                .read(onlineCollectionProvider.notifier)
                .removeRadioStation(station.id),
          ),
          onTap: () => ref
              .read(playerProvider.notifier)
              .startInfiniteRadio(
                seeds: [
                  UiTrack(
                    id: station.id,
                    title: station.seedQuery,
                    artist: station.name,
                    album: 'Radio',
                    duration: Duration.zero,
                    audioFormat: 'STREAM',
                  ),
                ],
              ),
        );
      },
    );
  }
}
