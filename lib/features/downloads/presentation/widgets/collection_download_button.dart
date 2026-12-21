import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../player/domain/ui_track.dart';
import '../download_providers.dart';
import '../../domain/download_models.dart';

/// Reusable batch download control for playlists, liked songs, and saved albums.
///
/// Reuses [downloadsProvider] and the single unified [DownloadEngine] queue.
class CollectionDownloadButton extends ConsumerWidget {
  const CollectionDownloadButton({
    super.key,
    required this.tracks,
    this.compact = false,
  });

  final List<UiTrack> tracks;
  final bool compact;

  Future<void> _confirmRemoveAll(
    BuildContext context,
    WidgetRef ref,
    List<UiTrack> downloaded,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove downloads?'),
        content: Text(
          'Remove ${downloaded.length} downloaded ${downloaded.length == 1 ? 'track' : 'tracks'} from offline storage? Your collection stays intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref
        .read(downloadsProvider.notifier)
        .removeDownloadsForTracks(downloaded);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eligible = tracks
        .where((t) => t.isRemote && !t.isLiveStream)
        .toList(growable: false);
    if (eligible.isEmpty) return const SizedBox.shrink();

    final uniqueById = <String, UiTrack>{
      for (final t in eligible) t.canonicalId: t,
    };
    final uniqueTracks = uniqueById.values.toList(growable: false);
    final recordsById = ref.watch(
      downloadsProvider.select((s) => s.recordsById),
    );

    final downloaded = <UiTrack>[];
    var activeCount = 0;
    for (final track in uniqueTracks) {
      final status = recordsById[track.canonicalId]?.status;
      if (status == DownloadStatus.completed) {
        downloaded.add(track);
      } else if (status == DownloadStatus.downloading ||
          status == DownloadStatus.queued) {
        activeCount++;
      }
    }

    final theme = Theme.of(context);
    final allDownloaded =
        downloaded.length == uniqueTracks.length && uniqueTracks.isNotEmpty;

    if (compact) {
      if (activeCount > 0) {
        return Tooltip(
          message: 'Downloading ${downloaded.length}/${uniqueTracks.length}',
          child: IconButton(
            onPressed: () =>
                ref.read(downloadsProvider.notifier).pauseAllDownloads(),
            icon: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: downloaded.isEmpty
                    ? null
                    : downloaded.length / uniqueTracks.length,
                strokeWidth: 2,
              ),
            ),
          ),
        );
      }
      if (allDownloaded) {
        return Tooltip(
          message: 'Remove downloaded album tracks',
          child: IconButton(
            icon: Icon(
              Icons.download_done_rounded,
              color: theme.colorScheme.primary,
            ),
            onPressed: () => _confirmRemoveAll(context, ref, downloaded),
          ),
        );
      }
      return Tooltip(
        message: 'Download all tracks',
        child: IconButton(
          icon: const Icon(Icons.download_outlined),
          onPressed: () =>
              ref.read(downloadsProvider.notifier).downloadTracks(uniqueTracks),
        ),
      );
    }

    if (activeCount > 0) {
      return OutlinedButton.icon(
        icon: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            value: downloaded.isEmpty
                ? null
                : downloaded.length / uniqueTracks.length,
            strokeWidth: 2,
          ),
        ),
        label: Text('${downloaded.length}/${uniqueTracks.length}'),
        onPressed: () =>
            ref.read(downloadsProvider.notifier).pauseAllDownloads(),
      );
    }

    if (allDownloaded) {
      return OutlinedButton.icon(
        icon: Icon(
          Icons.download_done_rounded,
          size: 18,
          color: theme.colorScheme.primary,
        ),
        label: const Text('Remove'),
        onPressed: () => _confirmRemoveAll(context, ref, downloaded),
      );
    }

    return OutlinedButton.icon(
      icon: const Icon(Icons.download_outlined, size: 18),
      label: const Text('Download All'),
      onPressed: () {
        final remaining = uniqueTracks
            .where(
              (t) =>
                  recordsById[t.canonicalId]?.status !=
                  DownloadStatus.completed,
            )
            .toList(growable: false);
        ref.read(downloadsProvider.notifier).downloadTracks(remaining);
      },
    );
  }
}
