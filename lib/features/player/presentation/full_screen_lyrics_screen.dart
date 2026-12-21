import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/animated_play_pause_button.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_glass.dart';
import 'player_state.dart';
import 'widgets/live_lyrics_view.dart';

/// Full-screen Spotify-style live lyrics experience.
class FullScreenLyricsScreen extends ConsumerWidget {
  const FullScreenLyricsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final track = ref.watch(playerProvider.select((s) => s.track));
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    if (track == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lyrics')),
        body: const Center(child: Text('No active track playing.')),
      );
    }

    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF281F23), AppColors.darkBackground]
                : [
                    theme.colorScheme.primary.withValues(alpha: 0.12),
                    theme.scaffoldBackgroundColor,
                  ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              SonoraGlassContainer.card(
                margin: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 6,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [],
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      onPressed: () => context.pop(),
                    ),
                    SonoraArtwork(
                      size: 38,
                      borderRadius: AppSpacing.roundedSm,
                      artworkPath: track.artworkPath,
                      artworkUrl: track.artworkUrl,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.65,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: LiveLyricsView(track: track, isFullScreen: true)),
              SonoraGlassContainer.card(
                margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                borderRadius: BorderRadius.circular(22),
                child: Column(
                  children: [
                    _LyricsProgressStrip(),
                    const SizedBox(height: 10),
                    AnimatedPlayPauseButton(
                      size: 54,
                      iconSize: 28,
                      isPlaying: isPlaying,
                      onPressed: () =>
                          ref.read(playerProvider.notifier).togglePlayPause(),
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

class _LyricsProgressStrip extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(playerProvider.select((s) => s.progress));
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: progress,
        minHeight: 3,
        backgroundColor: Theme.of(
          context,
        ).colorScheme.onSurface.withValues(alpha: 0.14),
        valueColor: AlwaysStoppedAnimation<Color>(
          Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
