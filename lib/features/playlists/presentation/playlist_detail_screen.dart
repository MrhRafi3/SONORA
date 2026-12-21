import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/services/local_image_service.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_overlay_host.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/domain/collection_models.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../downloads/presentation/download_providers.dart';
import '../../downloads/presentation/widgets/collection_download_button.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import 'widgets/playlist_editor_dialog.dart';

class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
    this.initialTitle = 'Playlist',
    this.isSmart = false,
  });

  final String playlistId;
  final String initialTitle;
  final bool isSmart;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  bool _offlineOnly = false;

  Future<void> _editPlaylist(
    BuildContext context,
    OnlinePlaylist playlist,
  ) async {
    final result = await showSonoraOverlayDialog<PlaylistEditorResult>(
      context: context,
      ref: ref,
      builder: (_) => PlaylistEditorDialog(
        title: 'Edit Playlist',
        confirmLabel: 'Save',
        initialName: playlist.name,
        initialDescription: playlist.description,
        initialIsPublic: playlist.isPublic,
        initialCoverImagePath: playlist.coverImagePath,
      ),
    );
    if (result == null) return;

    if (playlist.coverImagePath != null &&
        (result.clearCoverImage ||
            result.coverImagePath != playlist.coverImagePath)) {
      await const LocalImageService().deletePersistedImage(
        playlist.coverImagePath,
      );
    }

    ref
        .read(onlineCollectionProvider.notifier)
        .updatePlaylist(
          playlistId: playlist.id,
          name: result.name,
          description: result.description,
          isPublic: result.isPublic,
          coverImagePath: result.coverImagePath,
          clearCoverImage: result.clearCoverImage,
        );
  }

  Future<void> _confirmDeletePlaylist(
    BuildContext context,
    OnlinePlaylist playlist,
  ) async {
    final confirmed = await showSonoraOverlayDialog<bool>(
      context: context,
      ref: ref,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Playlist'),
        content: Text('Delete "${playlist.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      if (playlist.coverImagePath != null) {
        await const LocalImageService().deletePersistedImage(
          playlist.coverImagePath,
        );
      }
      ref.read(onlineCollectionProvider.notifier).deletePlaylist(playlist.id);
      if (context.mounted) {
        context.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final collection = ref.watch(onlineCollectionProvider);
    final playlist = collection.playlistById(widget.playlistId);
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final downloads = ref.watch(downloadsProvider);

    if (playlist == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.initialTitle)),
        body: EmptyStateView(
          icon: Icons.queue_music_rounded,
          title: 'Playlist not found',
          message: 'This playlist may have been deleted.',
          actionLabel: 'Go Back',
          onAction: () =>
              context.canPop() ? context.pop() : context.go('/library'),
        ),
      );
    }

    final allTracks = playlist.tracks;
    final tracks = _offlineOnly
        ? allTracks
              .where((t) => downloads.isDownloaded(t.canonicalId))
              .toList(growable: false)
        : allTracks;

    return Scaffold(
      appBar: AppBar(
        title: Text(playlist.name),
        actions: [
          IconButton(
            tooltip: 'Edit Playlist',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _editPlaylist(context, playlist),
          ),
          PopupMenuButton<String>(
            onSelected: (action) {
              if (action == 'queue') {
                for (final t in tracks) {
                  ref.read(playerProvider.notifier).addToQueue(t);
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Added ${tracks.length} tracks to queue'),
                  ),
                );
              } else if (action == 'delete') {
                _confirmDeletePlaylist(context, playlist);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'queue', child: Text('Add all to queue')),
              PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            margin: AppSpacing.insetsMd,
            padding: AppSpacing.insetsMd,
            decoration: BoxDecoration(
              color: sonora.surfaceElevated,
              borderRadius: AppSpacing.roundedXl,
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    SonoraPlaylistArtwork(
                      playlist: playlist,
                      size: 84,
                      borderRadius: AppSpacing.roundedLg,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            playlist.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (playlist.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              playlist.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            '${tracks.length} tracks • ${playlist.isPublic ? 'Public' : 'Private'}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (allTracks.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: SonoraPillButton(
                          label: 'Play all',
                          icon: Icons.play_arrow_rounded,
                          onPressed: tracks.isEmpty
                              ? null
                              : () => ref
                                    .read(playerProvider.notifier)
                                    .playTrack(tracks.first, queue: tracks),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SonoraPillButton(
                          label: 'Shuffle',
                          icon: Icons.shuffle_rounded,
                          isSecondary: true,
                          onPressed: tracks.isEmpty
                              ? null
                              : () {
                                  final shuffled = List<UiTrack>.from(tracks)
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
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      FilterChip(
                        label: const Text('Offline Only'),
                        selected: _offlineOnly,
                        onSelected: (v) => setState(() => _offlineOnly = v),
                      ),
                      const Spacer(),
                      CollectionDownloadButton(tracks: allTracks),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: tracks.isEmpty
                ? EmptyStateView(
                    icon: Icons.music_note_rounded,
                    title: 'Playlist is empty',
                    message: 'Search for songs and tap "Add to Playlist".',
                    actionLabel: 'Search Songs',
                    onAction: () => context.go('/search'),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                    itemCount: tracks.length,
                    onReorderItem: (oldIdx, newIdx) => ref
                        .read(onlineCollectionProvider.notifier)
                        .reorderPlaylistTracks(
                          playlist.id,
                          oldIdx,
                          newIdx > oldIdx ? newIdx + 1 : newIdx,
                        ),
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return Row(
                        key: ValueKey('${track.canonicalId}_$index'),
                        children: [
                          Expanded(
                            child: TrackTile(
                              track: track,
                              isPlaying:
                                  currentTrackId == track.canonicalId &&
                                  isPlaying,
                              onTap: () => ref
                                  .read(playerProvider.notifier)
                                  .playTrack(track, queue: tracks),
                              onMoreOptions: () => showTrackOptionsSheet(
                                context,
                                ref,
                                track,
                                queue: tracks,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove from playlist',
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                            ),
                            onPressed: () => ref
                                .read(onlineCollectionProvider.notifier)
                                .removeTrackFromPlaylist(playlist.id, index),
                          ),
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
