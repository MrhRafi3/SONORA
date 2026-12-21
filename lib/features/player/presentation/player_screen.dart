import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/animated_play_pause_button.dart';
import '../../../shared/widgets/format_badge.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_overlay_host.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../downloads/domain/download_models.dart';
import '../../downloads/presentation/download_providers.dart';
import '../domain/ui_track.dart';
import 'player_state.dart';
import 'widgets/audio_inspector_sheet.dart';
import 'widgets/live_lyrics_view.dart';
import 'widgets/lyrics_sheet.dart';
import 'widgets/now_playing_backdrop.dart';

class PlayerScreen extends ConsumerWidget {
  const PlayerScreen({super.key});

  void _showQueueSheet(BuildContext context, WidgetRef ref) {
    showSonoraOverlaySheet<void>(
      context: context,
      ref: ref,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.65,
          child: Consumer(
            builder: (context, ref, _) {
              final queue = ref.watch(playerProvider.select((s) => s.queue));
              final queueIndex = ref.watch(
                playerProvider.select((s) => s.queueIndex),
              );
              final currentId = ref.watch(
                playerProvider.select((s) => s.track?.canonicalId),
              );
              final isPlaying = ref.watch(
                playerProvider.select((s) => s.isPlaying),
              );

              return SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              queue.isEmpty
                                  ? 'Queue'
                                  : 'Up Next (${queue.length})',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (queue.isNotEmpty) ...[
                            TextButton(
                              onPressed: () {
                                ref
                                    .read(onlineCollectionProvider.notifier)
                                    .createPlaylist(
                                      name: 'Queue Mix',
                                      initialTracks: queue,
                                    );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Saved queue as playlist'),
                                  ),
                                );
                              },
                              child: const Text('Save'),
                            ),
                            TextButton(
                              onPressed: () {
                                ref.read(playerProvider.notifier).clearQueue();
                                Navigator.pop(sheetContext);
                              },
                              child: const Text('Clear'),
                            ),
                          ],
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(sheetContext),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    if (queue.isEmpty)
                      const Expanded(
                        child: Center(child: Text('Your queue is empty.')),
                      )
                    else
                      Expanded(
                        child: ReorderableListView.builder(
                          itemCount: queue.length,
                          onReorderItem: (oldIndex, newIndex) => ref
                              .read(playerProvider.notifier)
                              .reorderQueue(
                                oldIndex,
                                newIndex > oldIndex ? newIndex + 1 : newIndex,
                              ),
                          itemBuilder: (context, index) {
                            final track = queue[index];
                            final isCurrent =
                                index == queueIndex &&
                                currentId == track.canonicalId;

                            return Row(
                              key: ValueKey('${track.canonicalId}_$index'),
                              children: [
                                Expanded(
                                  child: TrackTile(
                                    track: track,
                                    isPlaying: isCurrent && isPlaying,
                                    onTap: () {
                                      ref
                                          .read(playerProvider.notifier)
                                          .playQueueIndex(index);
                                      Navigator.pop(sheetContext);
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remove from queue',
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                    size: 20,
                                  ),
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .removeFromQueue(index),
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
            },
          ),
        );
      },
    );
  }

  String _providerLabel(String? providerId) {
    return switch (providerId) {
      'youtube_music' => 'YouTube Music',
      'audius' => 'Audius',
      'internet_archive' => 'Internet Archive',
      _ => 'Online Stream',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final track = ref.watch(playerProvider.select((s) => s.track));
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final isShuffle = ref.watch(playerProvider.select((s) => s.isShuffle));
    final repeatMode = ref.watch(playerProvider.select((s) => s.repeatMode));
    final collection = ref.watch(onlineCollectionProvider);

    if (track == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Now Playing')),
        body: const Center(child: Text('Select a song to start streaming.')),
      );
    }

    final isLiked = collection.isLiked(track.canonicalId) || track.isFavorite;
    final downloadStatus = ref.watch(
      trackDownloadStatusProvider(track.canonicalId),
    );
    final isOfflineReady = downloadStatus == DownloadStatus.completed;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          NowPlayingBackdrop(track: track),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompactHeight = constraints.maxHeight < 680;
                final reservedChrome = isCompactHeight ? 392.0 : 444.0;
                final maxArtByHeight = (constraints.maxHeight - reservedChrome)
                    .clamp(88.0, 348.0);
                final maxArtByWidth = (constraints.maxWidth - 32).clamp(
                  88.0,
                  348.0,
                );
                final artSize = math.min(maxArtByHeight, maxArtByWidth);

                final content = Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: Column(
                    children: [
                      // 1. Top navigation/actions
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 30,
                            ),
                            onPressed: () => context.pop(),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'NOW PLAYING',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    letterSpacing: 1.4,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                                Text(
                                  isOfflineReady
                                      ? 'Downloaded • Offline'
                                      : _providerLabel(track.providerId),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isOfflineReady
                                        ? theme.colorScheme.primary
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'More options',
                            icon: const Icon(Icons.more_horiz_rounded),
                            onPressed: () =>
                                showTrackOptionsSheet(context, ref, track),
                          ),
                        ],
                      ),

                      SizedBox(height: isCompactHeight ? 6 : 12),

                      // 2. Large, sharp, centered album artwork
                      Center(
                        child: AnimatedSwitcher(
                          duration: disableAnimations
                              ? Duration.zero
                              : const Duration(milliseconds: 300),
                          child: SizedBox(
                            key: ValueKey(track.canonicalId),
                            width: artSize,
                            height: artSize,
                            child: SonoraArtwork(
                              size: artSize,
                              borderRadius: BorderRadius.circular(24),
                              showGlow: true,
                              heroTag: 'now-playing-art',
                              artworkPath: track.artworkPath,
                              artworkUrl: track.artworkUrl,
                              primaryColor: track.artworkColor,
                              accentColor: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),

                      SizedBox(height: isCompactHeight ? 10 : 16),

                      // 3. Song title + artist name + like & format badge
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      (isCompactHeight
                                              ? theme.textTheme.titleLarge
                                              : theme.textTheme.headlineSmall)
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  track.album.isNotEmpty &&
                                          track.album != 'Single'
                                      ? '${track.artist} • ${track.album}'
                                      : track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.74),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () =>
                                _showAudioInspector(context, ref, track),
                            child: FormatBadge(label: track.audioFormat),
                          ),
                          SonoraAnimatedLikeButton(
                            isLiked: isLiked,
                            onPressed: () => ref
                                .read(playerProvider.notifier)
                                .toggleFavorite(),
                          ),
                        ],
                      ),

                      SizedBox(height: isCompactHeight ? 4 : 8),

                      // 4. Push floating 3-line lyrics closer to timeline & playback controls
                      const Spacer(),

                      SizedBox(
                        height: isCompactHeight ? 92 : 104,
                        child: LiveLyricsView(
                          key: const Key('now_playing_inline_lyrics'),
                          track: track,
                          isInline: true,
                        ),
                      ),

                      SizedBox(height: isCompactHeight ? 4 : 8),

                      SizedBox(height: isCompactHeight ? 4 : 8),

                      // 5. Playback progress timeline and duration
                      _PlayerSeekBar(),

                      SizedBox(height: isCompactHeight ? 4 : 10),

                      // 6. Playback controls
                      SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: math.max(
                              260.0,
                              constraints.maxWidth - AppSpacing.lg * 2,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  tooltip: 'Shuffle',
                                  icon: Icon(
                                    Icons.shuffle_rounded,
                                    color: isShuffle
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.72),
                                  ),
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .toggleShuffle(),
                                ),
                                IconButton(
                                  tooltip: 'Previous',
                                  icon: const Icon(
                                    Icons.skip_previous_rounded,
                                    size: 34,
                                  ),
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .previousTrack(),
                                ),
                                AnimatedPlayPauseButton(
                                  size: isCompactHeight ? 58 : 66,
                                  iconSize: isCompactHeight ? 30 : 34,
                                  isPlaying: isPlaying,
                                  backgroundColor: theme.colorScheme.primary,
                                  iconColor: theme.colorScheme.onPrimary,
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .togglePlayPause(),
                                ),
                                IconButton(
                                  tooltip: 'Next',
                                  icon: const Icon(
                                    Icons.skip_next_rounded,
                                    size: 34,
                                  ),
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .nextTrack(),
                                ),
                                IconButton(
                                  tooltip: 'Repeat',
                                  icon: Icon(
                                    repeatMode == PlaybackRepeatMode.one
                                        ? Icons.repeat_one_rounded
                                        : Icons.repeat_rounded,
                                    color: repeatMode != PlaybackRepeatMode.off
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.72),
                                  ),
                                  onPressed: () => ref
                                      .read(playerProvider.notifier)
                                      .toggleRepeat(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      SizedBox(height: isCompactHeight ? 4 : 10),

                      // Bottom Utility Bar (Lyrics, Queue, Equalizer)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Flexible(
                            child: TextButton.icon(
                              icon: const Icon(Icons.lyrics_outlined, size: 19),
                              label: const Text(
                                'Lyrics',
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () =>
                                  _showLyricsSheet(context, ref, track),
                            ),
                          ),
                          Flexible(
                            child: TextButton.icon(
                              icon: const Icon(
                                Icons.queue_music_rounded,
                                size: 19,
                              ),
                              label: const Text(
                                'Queue',
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () => _showQueueSheet(context, ref),
                            ),
                          ),
                          Flexible(
                            child: TextButton.icon(
                              icon: const Icon(
                                Icons.graphic_eq_rounded,
                                size: 19,
                              ),
                              label: const Text(
                                'EQ',
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () => context.push('/equalizer'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                );
                if (constraints.maxHeight < 480) {
                  return SingleChildScrollView(
                    child: SizedBox(height: 480, child: content),
                  );
                }
                return content;
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showAudioInspector(BuildContext context, WidgetRef ref, UiTrack track) {
    showSonoraOverlaySheet<void>(
      context: context,
      ref: ref,
      isScrollControlled: true,
      builder: (_) => AudioInspectorSheet(track: track),
    );
  }

  void _showLyricsSheet(BuildContext context, WidgetRef ref, UiTrack track) {
    showSonoraOverlaySheet<void>(
      context: context,
      ref: ref,
      isScrollControlled: true,
      builder: (_) => LyricsSheet(track: track),
    );
  }
}

class _PlayerSeekBar extends ConsumerWidget {
  String _format(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(playerProvider.select((s) => s.position));
    final total = ref.watch(playerProvider.select((s) => s.effectiveDuration));
    final maxMs = total.inMilliseconds > 0
        ? total.inMilliseconds.toDouble()
        : 1.0;
    final currentMs = position.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return Column(
      children: [
        Slider(
          value: currentMs,
          min: 0.0,
          max: maxMs,
          onChanged: (value) {
            ref
                .read(playerProvider.notifier)
                .seekTo(Duration(milliseconds: value.round()));
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _format(position),
                style: Theme.of(context).textTheme.labelSmall,
              ),
              Text(
                _format(total),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
