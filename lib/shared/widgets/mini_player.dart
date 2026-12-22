import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme/app_spacing.dart';
import '../../features/player/presentation/player_state.dart';
import '../../features/settings/presentation/settings_providers.dart';
import 'animated_play_pause_button.dart';
import 'sonora_artwork.dart';
import 'sonora_glass.dart';

/// Tracks whether the user has swiped the [MiniPlayer] down while paused.
///
/// Automatically restores (`false`) whenever playback starts or resumes.
class MiniPlayerDismissedNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.listen<bool>(playerProvider.select((s) => s.isPlaying), (_, isPlaying) {
      if (isPlaying && state) {
        state = false;
      }
    });
    return false;
  }

  void dismissIfPaused() {
    if (ref.read(playerProvider).isPlaying) return;
    state = true;
  }

  void restore() {
    if (state) state = false;
  }
}

final miniPlayerDismissedProvider =
    NotifierProvider<MiniPlayerDismissedNotifier, bool>(
      MiniPlayerDismissedNotifier.new,
    );

/// Floating translucent pill mini-player inspired by LastWave.
///
/// Supports downward swipe-to-dismiss while paused (restoring automatically
/// when playback resumes) and horizontal swipe for next/previous track.
class MiniPlayer extends ConsumerStatefulWidget {
  const MiniPlayer({super.key});

  @override
  ConsumerState<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends ConsumerState<MiniPlayer> {
  double _dragOffsetY = 0.0;

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(playerProvider.select((s) => s.track));
    if (track == null) {
      return const SizedBox.shrink();
    }

    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    final volume = ref.watch(playerProvider.select((s) => s.volume));
    final isMuted = ref.watch(playerProvider.select((s) => s.isMuted));
    final isDismissed = ref.watch(miniPlayerDismissedProvider);
    final reducedMotion = ref.watch(
      settingsProvider.select((s) => s.reducedMotion),
    );
    final disableAnimations =
        reducedMotion ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    final theme = Theme.of(context);
    final animDuration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 240);

    final dragFade = (1.0 - (_dragOffsetY / 110.0)).clamp(0.2, 1.0);

    return AnimatedSize(
      duration: animDuration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: isDismissed
          ? const SizedBox(width: double.infinity, height: 0)
          : AnimatedOpacity(
              duration: animDuration,
              opacity: dragFade,
              child: Transform.translate(
                offset: Offset(0, _dragOffsetY),
                child: Padding(
                  key: const Key('mini_player_card'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: GestureDetector(
                    onHorizontalDragEnd: (details) {
                      final velocity = details.primaryVelocity ?? 0;
                      if (velocity < -250) {
                        ref.read(playerProvider.notifier).nextTrack();
                      } else if (velocity > 250) {
                        ref.read(playerProvider.notifier).previousTrack();
                      }
                    },
                    onVerticalDragUpdate: isPlaying
                        ? null
                        : (details) {
                            final next = (_dragOffsetY + details.delta.dy)
                                .clamp(0.0, 140.0);
                            if (next != _dragOffsetY) {
                              setState(() => _dragOffsetY = next);
                            }
                          },
                    onVerticalDragEnd: isPlaying
                        ? null
                        : (details) {
                            final velocity = details.primaryVelocity ?? 0;
                            if (_dragOffsetY > 36 || velocity > 260) {
                              setState(() => _dragOffsetY = 0.0);
                              ref
                                  .read(miniPlayerDismissedProvider.notifier)
                                  .dismissIfPaused();
                            } else {
                              setState(() => _dragOffsetY = 0.0);
                            }
                          },
                    onVerticalDragCancel: isPlaying
                        ? null
                        : () {
                            if (_dragOffsetY != 0.0) {
                              setState(() => _dragOffsetY = 0.0);
                            }
                          },
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          context.push('/player');
                        },
                        borderRadius: BorderRadius.circular(34),
                        child: RepaintBoundary(
                          child: SonoraGlassContainer(
                            borderRadius: BorderRadius.circular(34),
                            blurSigma: 12,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 64),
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
                                          borderRadius: BorderRadius.circular(
                                            23,
                                          ),
                                          heroTag: 'now-playing-art',
                                          artworkPath: track.artworkPath,
                                          artworkUrl: track.artworkUrl,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                track.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: theme
                                                          .colorScheme
                                                          .onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 1),
                                              Text(
                                                track.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      fontSize: 12,
                                                      color: theme
                                                          .colorScheme
                                                          .onSurface
                                                          .withValues(
                                                            alpha: 0.68,
                                                          ),
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        if (isWide) ...[
                                          IconButton(
                                            key: const Key(
                                              'mini_player_prev_button',
                                            ),
                                            tooltip: 'Previous',
                                            icon: Icon(
                                              Icons.skip_previous_rounded,
                                              size: 24,
                                              color:
                                                  theme.colorScheme.onSurface,
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => ref
                                                .read(playerProvider.notifier)
                                                .previousTrack(),
                                          ),
                                          const SizedBox(width: 2),
                                        ],
                                        AnimatedPlayPauseButton(
                                          size: 40,
                                          iconSize: 21,
                                          isPlaying: isPlaying,
                                          backgroundColor:
                                              theme.colorScheme.primary,
                                          iconColor:
                                              theme.colorScheme.onPrimary,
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
                                          onPressed: () => ref
                                              .read(playerProvider.notifier)
                                              .nextTrack(),
                                        ),
                                        if (isWide) ...[
                                          const SizedBox(width: 8),
                                          IconButton(
                                            key: const Key(
                                              'mini_player_mute_button',
                                            ),
                                            tooltip: isMuted || volume == 0.0
                                                ? 'Unmute'
                                                : 'Mute',
                                            icon: Icon(
                                              isMuted || volume == 0.0
                                                  ? Icons.volume_off_rounded
                                                  : volume < 0.5
                                                  ? Icons.volume_down_rounded
                                                  : Icons.volume_up_rounded,
                                              size: 20,
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.78),
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => ref
                                                .read(playerProvider.notifier)
                                                .toggleMute(),
                                          ),
                                          SizedBox(
                                            width: 110,
                                            child: SliderTheme(
                                              data: theme.sliderTheme.copyWith(
                                                trackHeight: 3,
                                                thumbShape:
                                                    const RoundSliderThumbShape(
                                                      enabledThumbRadius: 5.5,
                                                    ),
                                                overlayShape:
                                                    const RoundSliderOverlayShape(
                                                      overlayRadius: 12,
                                                    ),
                                              ),
                                              child: Slider(
                                                key: const Key(
                                                  'mini_player_volume_slider',
                                                ),
                                                value: isMuted ? 0.0 : volume,
                                                min: 0.0,
                                                max: 1.0,
                                                onChanged: (v) => ref
                                                    .read(
                                                      playerProvider.notifier,
                                                    )
                                                    .setVolume(v),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  Positioned(
                                    left: 20,
                                    right: 20,
                                    bottom: 0,
                                    child: RepaintBoundary(
                                      child: _MiniPlayerProgressBar(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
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
