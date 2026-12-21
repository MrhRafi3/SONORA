import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/shell_overlay_controller.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_theme.dart';
import '../../features/collection/domain/collection_models.dart';
import '../../features/collection/presentation/collection_providers.dart';
import '../../features/downloads/domain/download_models.dart';
import '../../features/downloads/presentation/download_providers.dart';
import '../../features/player/domain/ui_track.dart';
import '../../features/player/presentation/player_state.dart';
import '../../features/player/presentation/widgets/audio_inspector_sheet.dart';
import '../../features/playlists/presentation/widgets/playlist_editor_dialog.dart';
import 'sonora_artwork.dart';
import 'sonora_artwork_collage.dart';
import 'sonora_glass.dart';
import 'sonora_overlay_host.dart';

/// Opens a context actions sheet for [track]: Play Next, Add to Queue,
/// Like/Unlike, Add to Playlist (with duplicate detection), Save Album,
/// Follow Artist, and Start Track Radio.
Future<void> showTrackOptionsSheet(
  BuildContext context,
  WidgetRef ref,
  UiTrack track, {
  List<UiTrack>? queue,
}) async {
  final useCapsule = isInsideCompactAppShell(context);
  final overlayNotifier = ref.read(shellOverlayProvider.notifier);
  final flowToken = useCapsule ? overlayNotifier.acquire() : null;
  Future<void> Function()? chainedAction;

  try {
    await showSonoraOverlaySheet<void>(
      context: context,
      ref: ref,
      backgroundColor: context.sonoraTheme.surfaceElevated.withValues(
        alpha: 0.92,
      ),
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: AppSpacing.cornerLg),
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.10),
          width: 0.8,
        ),
      ),
      builder: (sheetContext) {
        return Consumer(
          builder: (context, ref, _) {
            final collection = ref.watch(onlineCollectionProvider);
            final isLiked = collection.isLiked(track.canonicalId);
            final primaryArtist = track.artist
                .split(RegExp(r'[,&•]'))
                .first
                .trim();
            final isFollowed = collection.isArtistFollowed(primaryArtist);
            final albumTitle = track.album.isNotEmpty && track.album != 'Single'
                ? track.album
                : track.title;
            final albumId =
                'alb_${'${track.artist.toLowerCase()}::${albumTitle.toLowerCase()}'.hashCode}';
            final isAlbumSaved = collection.isAlbumSaved(albumId);

            return SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SonoraGlassSheetHandle(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          SonoraArtwork(
                            size: 48,
                            primaryColor: track.artworkColor,
                            accentColor: track.accentColor,
                            artworkPath: track.artworkPath,
                            artworkUrl: track.artworkUrl,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(sheetContext)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  '${track.artist} • ${track.album}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(sheetContext)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: Theme.of(sheetContext)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.6),
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.playlist_play_rounded),
                      title: const Text('Play Next'),
                      onTap: () async {
                        Navigator.pop(sheetContext);
                        await ref.read(playerProvider.notifier).playNext(track);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Queued "${track.title}" to play next',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.add_to_queue_rounded),
                      title: const Text('Add to Queue'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        ref.read(playerProvider.notifier).addToQueue(track);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added "${track.title}" to queue'),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.radio_rounded),
                      title: const Text('Start Track Radio'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        ref
                            .read(playerProvider.notifier)
                            .startRadioFromTrack(track);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isLiked
                            ? Theme.of(sheetContext).colorScheme.primary
                            : null,
                      ),
                      title: Text(
                        isLiked
                            ? 'Remove from Liked Songs'
                            : 'Add to Liked Songs',
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        final nowLiked = ref
                            .read(onlineCollectionProvider.notifier)
                            .toggleLike(track);
                        ref
                            .read(playerProvider.notifier)
                            .syncTrackFavorite(track.canonicalId, nowLiked);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.playlist_add_rounded),
                      title: const Text('Add to Playlist'),
                      onTap: () {
                        chainedAction = () =>
                            _showPlaylistPicker(context, ref, track);
                        Navigator.pop(sheetContext);
                      },
                    ),
                    _buildDownloadOptionTile(
                      sheetContext: sheetContext,
                      hostContext: context,
                      ref: ref,
                      track: track,
                    ),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: const Text('Song Info & Audio Specs'),
                      onTap: () {
                        chainedAction = () => showSonoraOverlaySheet<void>(
                          context: context,
                          ref: ref,
                          isScrollControlled: true,
                          builder: (_) => AudioInspectorSheet(track: track),
                        );
                        Navigator.pop(sheetContext);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        isAlbumSaved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        color: isAlbumSaved
                            ? Theme.of(sheetContext).colorScheme.primary
                            : null,
                      ),
                      title: Text(
                        isAlbumSaved ? 'Remove Saved Album' : 'Save Album',
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        ref
                            .read(onlineCollectionProvider.notifier)
                            .toggleSaveAlbum(
                              SavedAlbum(
                                id: albumId,
                                title: albumTitle,
                                artist: track.artist,
                                artworkUrl: track.artworkUrl,
                                tracks: queue != null && queue.isNotEmpty
                                    ? queue
                                    : [track],
                                savedAt: DateTime.now(),
                              ),
                            );
                      },
                    ),
                    if (primaryArtist.isNotEmpty)
                      ListTile(
                        leading: Icon(
                          isFollowed
                              ? Icons.person_remove_outlined
                              : Icons.person_add_outlined,
                        ),
                        title: Text(
                          isFollowed
                              ? 'Unfollow $primaryArtist'
                              : 'Follow $primaryArtist',
                        ),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          ref
                              .read(onlineCollectionProvider.notifier)
                              .toggleFollowArtist(
                                FollowedArtist(
                                  id: 'art_${primaryArtist.toLowerCase().hashCode}',
                                  name: primaryArtist,
                                  artworkUrl: track.artworkUrl,
                                  followedAt: DateTime.now(),
                                ),
                              );
                        },
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (chainedAction != null && context.mounted) {
      await chainedAction!();
    }
  } finally {
    if (flowToken != null) {
      overlayNotifier.release(flowToken);
    }
  }
}

Future<void> _showPlaylistPicker(
  BuildContext context,
  WidgetRef ref,
  UiTrack track,
) async {
  bool openCreateDialog = false;
  await showSonoraOverlaySheet<void>(
    context: context,
    ref: ref,
    backgroundColor: context.sonoraTheme.surfaceElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: AppSpacing.cornerLg),
    ),
    builder: (sheetContext) {
      return Consumer(
        builder: (context, ref, _) {
          final playlists = ref.watch(
            onlineCollectionProvider.select((s) => s.playlists),
          );

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add to Playlist',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('New'),
                        onPressed: () {
                          openCreateDialog = true;
                          Navigator.pop(sheetContext);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (playlists.isEmpty)
                  Padding(
                    padding: AppSpacing.insetsLg,
                    child: Text(
                      'No playlists yet. Tap "New" to create one.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: playlists.length,
                      itemBuilder: (context, index) {
                        final pl = playlists[index];
                        final alreadyIn = pl.tracks.any(
                          (t) => t.canonicalId == track.canonicalId,
                        );
                        return ListTile(
                          leading: SonoraPlaylistArtwork(
                            playlist: pl,
                            size: 42,
                            borderRadius: AppSpacing.roundedSm,
                          ),
                          title: Text(pl.name),
                          subtitle: Text(
                            alreadyIn
                                ? '${pl.tracks.length} tracks • Already added'
                                : '${pl.tracks.length} tracks',
                          ),
                          trailing: alreadyIn
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: Theme.of(context).colorScheme.primary,
                                )
                              : const Icon(Icons.add_rounded),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            final added = ref
                                .read(onlineCollectionProvider.notifier)
                                .addTrackToPlaylist(pl.id, track);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? 'Added to "${pl.name}"'
                                        : '"${track.title}" is already in "${pl.name}"',
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      );
    },
  );
  if (openCreateDialog && context.mounted) {
    await _createAndAddPlaylist(context, ref, track);
  }
}

Widget _buildDownloadOptionTile({
  required BuildContext sheetContext,
  required BuildContext hostContext,
  required WidgetRef ref,
  required UiTrack track,
}) {
  final record = ref.watch(trackDownloadRecordProvider(track.canonicalId));
  final status = record?.status ?? DownloadStatus.notDownloaded;
  final notifier = ref.read(downloadsProvider.notifier);

  if (status == DownloadStatus.completed) {
    return ListTile(
      leading: Icon(
        Icons.download_done_rounded,
        color: Theme.of(sheetContext).colorScheme.primary,
      ),
      title: const Text('Remove Download'),
      subtitle: Text(
        'Saved offline • ${record?.formattedFileSize ?? ''}'.trim(),
      ),
      onTap: () async {
        Navigator.pop(sheetContext);
        await notifier.deleteDownload(track.canonicalId);
        if (hostContext.mounted) {
          ScaffoldMessenger.of(hostContext).showSnackBar(
            SnackBar(content: Text('Removed download for "${track.title}"')),
          );
        }
      },
    );
  }

  if (status == DownloadStatus.downloading || status == DownloadStatus.queued) {
    final pct = record?.progress != null
        ? ' (${(record!.progress! * 100).round()}%)'
        : '';
    return ListTile(
      leading: const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      title: Text(
        status == DownloadStatus.queued
            ? 'Queued for Download'
            : 'Downloading$pct',
      ),
      subtitle: const Text('Tap to pause • Use button to cancel'),
      trailing: IconButton(
        tooltip: 'Cancel download',
        icon: const Icon(Icons.close_rounded),
        onPressed: () {
          Navigator.pop(sheetContext);
          notifier.cancelDownload(track.canonicalId);
        },
      ),
      onTap: () {
        Navigator.pop(sheetContext);
        notifier.pauseDownload(track.canonicalId);
      },
    );
  }

  if (status == DownloadStatus.paused) {
    return ListTile(
      leading: const Icon(Icons.play_for_work_rounded),
      title: const Text('Resume Download'),
      subtitle: Text(record?.formattedProgressSize ?? 'Paused'),
      trailing: IconButton(
        tooltip: 'Cancel download',
        icon: const Icon(Icons.close_rounded),
        onPressed: () {
          Navigator.pop(sheetContext);
          notifier.cancelDownload(track.canonicalId);
        },
      ),
      onTap: () {
        Navigator.pop(sheetContext);
        notifier.resumeDownload(track.canonicalId);
      },
    );
  }

  if (status == DownloadStatus.failed) {
    return ListTile(
      leading: Icon(
        Icons.error_outline_rounded,
        color: Theme.of(sheetContext).colorScheme.error,
      ),
      title: const Text('Retry Download'),
      subtitle: Text(
        record?.errorMessage ?? 'Previous download failed.',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        Navigator.pop(sheetContext);
        notifier.retryDownload(track.canonicalId);
      },
    );
  }

  final eligibility = notifier.checkEligibility(track);
  if (!eligibility.isEligible) {
    return ListTile(
      enabled: false,
      leading: const Icon(Icons.cloud_off_rounded),
      title: const Text('Download Unavailable'),
      subtitle: Text(eligibility.reason ?? 'Cannot download this track.'),
    );
  }

  return ListTile(
    leading: const Icon(Icons.download_outlined),
    title: const Text('Download for Offline'),
    subtitle: eligibility.supportedFormats.isNotEmpty
        ? Text('Saves audio, artwork & synced lyrics')
        : null,
    onTap: () {
      Navigator.pop(sheetContext);
      notifier.downloadTrack(track);
      ScaffoldMessenger.of(hostContext).showSnackBar(
        SnackBar(content: Text('Downloading "${track.title}"...')),
      );
    },
  );
}

Future<void> _createAndAddPlaylist(
  BuildContext context,
  WidgetRef ref,
  UiTrack track,
) async {
  final result = await showSonoraOverlayDialog<PlaylistEditorResult>(
    context: context,
    ref: ref,
    builder: (_) => const PlaylistEditorDialog(
      title: 'New Playlist',
      confirmLabel: 'Create',
    ),
  );
  if (result == null) return;
  final pl = ref
      .read(onlineCollectionProvider.notifier)
      .createPlaylist(
        name: result.name,
        description: result.description,
        isPublic: result.isPublic,
        coverImagePath: result.coverImagePath,
        initialTracks: [track],
      );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Created "${pl.name}" with "${track.title}"')),
    );
  }
}
