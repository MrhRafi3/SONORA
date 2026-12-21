import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../player/domain/ui_track.dart';
import '../../domain/download_models.dart';
import '../download_providers.dart';

/// Compact reactive download control/indicator for song tiles and toolbars.
class DownloadStatusButton extends ConsumerWidget {
  const DownloadStatusButton({
    super.key,
    required this.track,
    this.size = 20,
    this.showWhenUnavailable = false,
  });

  final UiTrack track;
  final double size;
  final bool showWhenUnavailable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final record = ref.watch(trackDownloadRecordProvider(track.canonicalId));
    final status = record?.status ?? DownloadStatus.notDownloaded;

    if (!track.isRemote) {
      return const SizedBox.shrink();
    }

    if (status == DownloadStatus.completed) {
      return Tooltip(
        message: 'Downloaded for offline playback',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(
            Icons.download_done_rounded,
            size: size,
            color: theme.colorScheme.primary,
          ),
        ),
      );
    }

    if (status == DownloadStatus.queued ||
        status == DownloadStatus.downloading) {
      final progress = record?.progress;
      return Tooltip(
        message: 'Tap to pause download',
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(
            minWidth: size + 12,
            minHeight: size + 12,
          ),
          onPressed: () => ref
              .read(downloadsProvider.notifier)
              .pauseDownload(track.canonicalId),
          icon: SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2,
                  color: theme.colorScheme.primary,
                  backgroundColor: theme.colorScheme.onSurface.withValues(
                    alpha: 0.14,
                  ),
                ),
                Icon(
                  Icons.pause_rounded,
                  size: size * 0.58,
                  color: theme.colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (status == DownloadStatus.paused) {
      return Tooltip(
        message: 'Resume download',
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(
            minWidth: size + 12,
            minHeight: size + 12,
          ),
          icon: Icon(
            Icons.play_for_work_rounded,
            size: size,
            color: theme.colorScheme.primary,
          ),
          onPressed: () => ref
              .read(downloadsProvider.notifier)
              .resumeDownload(track.canonicalId),
        ),
      );
    }

    if (status == DownloadStatus.failed) {
      return Tooltip(
        message: record?.errorMessage ?? 'Download failed — tap to retry',
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(
            minWidth: size + 12,
            minHeight: size + 12,
          ),
          icon: Icon(
            Icons.error_outline_rounded,
            size: size,
            color: theme.colorScheme.error,
          ),
          onPressed: () => ref
              .read(downloadsProvider.notifier)
              .retryDownload(track.canonicalId),
        ),
      );
    }

    final eligibility = ref
        .read(downloadsProvider.notifier)
        .checkEligibility(track);
    if (!eligibility.isEligible || status == DownloadStatus.unavailable) {
      if (!showWhenUnavailable) return const SizedBox.shrink();
      return Tooltip(
        message: eligibility.reason ?? 'Download unavailable',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(
            Icons.cloud_off_rounded,
            size: size,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
        ),
      );
    }

    return Tooltip(
      message: 'Download for offline listening',
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(minWidth: size + 12, minHeight: size + 12),
        icon: Icon(
          Icons.download_outlined,
          size: size,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
        ),
        onPressed: () =>
            ref.read(downloadsProvider.notifier).downloadTrack(track),
      ),
    );
  }
}
