import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_skeleton.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../home/presentation/home_providers.dart';
import '../../player/presentation/player_state.dart';

/// Dedicated Discover screen featuring genres, personalized suggestions,
/// recommended albums, and popular artists powered by the live online catalog.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  static const List<({String name, Color color, IconData icon})> categories = [
    (name: 'Pop', color: Color(0xFF6B4249), icon: Icons.star_rounded),
    (name: 'Rock', color: Color(0xFF5C423B), icon: Icons.electric_bolt_rounded),
    (
      name: 'Electronic',
      color: Color(0xFF3E5663),
      icon: Icons.graphic_eq_rounded,
    ),
    (name: 'Hip-Hop', color: Color(0xFF4F465C), icon: Icons.headphones_rounded),
    (name: 'Indie', color: Color(0xFF5D6242), icon: Icons.explore_rounded),
    (name: 'Jazz', color: Color(0xFF5E4E39), icon: Icons.music_note_rounded),
    (name: 'Classical', color: Color(0xFF4B4252), icon: Icons.piano_rounded),
    (name: 'Ambient', color: Color(0xFF394457), icon: Icons.waves_rounded),
    (name: 'Lo-Fi', color: Color(0xFF3D524A), icon: Icons.nightlight_round),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final feed = ref.watch(homeFeedProvider);
    final collection = ref.watch(onlineCollectionProvider);
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    return Scaffold(
      appBar: AppBar(title: const Text('Discover')),
      body: RefreshIndicator(
        color: theme.colorScheme.primary,
        onRefresh: () => ref.read(homeFeedProvider.notifier).loadFeed(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Browse Categories',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SonoraPillButton(
                  label: 'Radio',
                  icon: Icons.radio_rounded,
                  isSecondary: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  onPressed: () => ref
                      .read(playerProvider.notifier)
                      .startInfiniteRadio(
                        seeds: collection.recentlyPlayed.isNotEmpty
                            ? collection.recentlyPlayed
                            : feed.discoverTracks,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.3,
              ),
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final cat = categories[index];
                return InkWell(
                  onTap: () => context.push(
                    '/category/${Uri.encodeComponent(cat.name)}',
                  ),
                  borderRadius: AppSpacing.roundedLg,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: AppSpacing.roundedLg,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [cat.color, cat.color.withValues(alpha: 0.72)],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            cat.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          cat.icon,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Recommended for You',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (feed.isLoading && feed.discoverTracks.isEmpty)
              const TrackListSkeleton(itemCount: 4)
            else if (feed.discoverTracks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  feed.errorMessage ?? 'Pull to refresh recommendations.',
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else
              ...feed.discoverTracks.take(8).map((track) {
                return TrackTile(
                  track: track,
                  isPlaying: currentTrackId == track.canonicalId && isPlaying,
                  onTap: () => ref
                      .read(playerProvider.notifier)
                      .playTrack(track, queue: feed.discoverTracks),
                  onMoreOptions: () => showTrackOptionsSheet(
                    context,
                    ref,
                    track,
                    queue: feed.discoverTracks,
                  ),
                );
              }),
            if (feed.recommendedAlbums.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Recommended Albums',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 176,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: feed.recommendedAlbums.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final album = feed.recommendedAlbums[index];
                    return SizedBox(
                      width: 128,
                      child: InkWell(
                        onTap: () {
                          if (album.tracks.isNotEmpty) {
                            ref
                                .read(playerProvider.notifier)
                                .playTrack(
                                  album.tracks.first,
                                  queue: album.tracks,
                                );
                          }
                        },
                        borderRadius: AppSpacing.roundedLg,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SonoraArtwork(
                              size: 128,
                              borderRadius: AppSpacing.roundedLg,
                              artworkUrl: album.artworkUrl,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              album.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              album.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
