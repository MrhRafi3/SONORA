import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import 'collection_providers.dart';

/// Dedicated Recently Played screen opened from Home's Recently Played card.
///
/// Displays recently played tracks with explicit play/shuffle/clear controls
/// without automatically starting playback on navigation.
class RecentlyPlayedScreen extends ConsumerWidget {
  const RecentlyPlayedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final recent = ref.watch(
      onlineCollectionProvider.select((s) => s.recentlyPlayed),
    );
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    final artworks = [
      for (final t in recent)
        ArtworkSource(path: t.artworkPath, url: t.artworkUrl),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recently Played'),
        actions: [
          if (recent.isNotEmpty)
            TextButton(
              onPressed: () =>
                  ref.read(onlineCollectionProvider.notifier).clearHistory(),
              child: const Text('Clear'),
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: recent.isEmpty
            ? EmptyStateView(
                icon: Icons.history_rounded,
                title: 'No listening history yet',
                message: 'Songs you stream will appear here automatically.',
                actionLabel: 'Explore Music',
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
                                  Icons.history_rounded,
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
                                    'Recently Played',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${recent.length} recent ${recent.length == 1 ? 'track' : 'tracks'}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: SonoraPillButton(
                                label: 'Play all',
                                icon: Icons.play_arrow_rounded,
                                onPressed: () => ref
                                    .read(playerProvider.notifier)
                                    .playTrack(recent.first, queue: recent),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SonoraPillButton(
                                label: 'Shuffle',
                                icon: Icons.shuffle_rounded,
                                isSecondary: true,
                                onPressed: () {
                                  final shuffled = List<UiTrack>.from(recent)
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
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: recent.length,
                      itemBuilder: (context, index) {
                        final track = recent[index];
                        return TrackTile(
                          track: track,
                          isPlaying:
                              currentTrackId == track.canonicalId && isPlaying,
                          onTap: () => ref
                              .read(playerProvider.notifier)
                              .playTrack(track, queue: recent),
                          onMoreOptions: () => showTrackOptionsSheet(
                            context,
                            ref,
                            track,
                            queue: recent,
                          ),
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
