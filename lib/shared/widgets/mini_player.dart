import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme/app_spacing.dart';
import '../../features/player/presentation/player_state.dart';
import 'animated_play_pause_button.dart';
import 'sonora_artwork.dart';
import 'sonora_glass.dart';

/// Floating translucent pill mini-player inspired by LastWave.
///
/// Isolates progress bar updates in a dedicated [Consumer] so the artwork,
/// title, and transport buttons do not rebuild on every playback position tick.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(playerProvider.select((s) => s.track));
    if (track == null) {
      return const SizedBox.shrink();
    }

    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: GestureDetector(
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -250) {
            ref.read(playerProvider.notifier).nextTrack();
          } else if (velocity > 250) {
            ref.read(playerProvider.notifier).previousTrack();
          }
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.push('/player'),
            borderRadius: BorderRadius.circular(34),
            child: SonoraGlassContainer(
              borderRadius: BorderRadius.circular(34),
              blurSigma: 20,
              child: SizedBox(
                height: 64,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          SonoraArtwork(
                            size: 46,
                            primaryColor: track.artworkColor,
                            accentColor: track.accentColor,
                            borderRadius: BorderRadius.circular(23),
                            heroTag: 'now-playing-art',
                            artworkPath: track.artworkPath,
                            artworkUrl: track.artworkUrl,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.68),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnimatedPlayPauseButton(
                            size: 40,
                            iconSize: 21,
                            isPlaying: isPlaying,
                            backgroundColor: theme.colorScheme.primary,
                            iconColor: theme.colorScheme.onPrimary,
                            onPressed: () => ref
                                .read(playerProvider.notifier)
                                .togglePlayPause(),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Next',
                            icon: Icon(
                              Icons.skip_next_rounded,
                              size: 24,
                              color: theme.colorScheme.onSurface,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                ref.read(playerProvider.notifier).nextTrack(),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 0,
                      child: _MiniPlayerProgressBar(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPlayerProgressBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(playerProvider.select((s) => s.progress));
    final isLoading = ref.watch(playerProvider.select((s) => s.isLoading));
    final primary = Theme.of(context).colorScheme.primary;

    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: LinearProgressIndicator(
        value: isLoading ? null : progress,
        minHeight: 2.2,
        backgroundColor: Colors.transparent,
        valueColor: AlwaysStoppedAnimation<Color>(primary),
      ),
    );
  }
}
