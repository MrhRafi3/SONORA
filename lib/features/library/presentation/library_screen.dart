import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../downloads/presentation/download_providers.dart';

/// Redesigned Library screen presenting six Liquid Glass square cards:
/// Playlist, Favourites, Download, Artist, Album, and History.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final playlistsCount = ref.watch(
      onlineCollectionProvider.select((s) => s.playlists.length),
    );
    final favouritesCount = ref.watch(
      onlineCollectionProvider.select((s) => s.likedSongs.length),
    );
    final downloadsCount = ref.watch(
      downloadsProvider.select((s) => s.completedRecords.length),
    );
    final artistsCount = ref.watch(
      onlineCollectionProvider.select((s) => s.followedArtists.length),
    );
    final albumsCount = ref.watch(
      onlineCollectionProvider.select((s) => s.savedAlbums.length),
    );
    final historyCount = ref.watch(
      onlineCollectionProvider.select((s) => s.recentlyPlayed.length),
    );

    final cards = <_LibraryCardSpec>[
      _LibraryCardSpec(
        title: 'Playlist',
        subtitle: '$playlistsCount ${_plural(playlistsCount, 'playlist')}',
        icon: Icons.queue_music_rounded,
        accent: const Color(0xFFE59866),
        onTap: () => context.push('/library/playlists'),
      ),
      _LibraryCardSpec(
        title: 'Favourites',
        subtitle: '$favouritesCount ${_plural(favouritesCount, 'song')}',
        icon: Icons.favorite_rounded,
        accent: const Color(0xFFE86F82),
        onTap: () => context.push('/liked-songs'),
      ),
      _LibraryCardSpec(
        title: 'Download',
        subtitle: '$downloadsCount ${_plural(downloadsCount, 'track')}',
        icon: Icons.download_done_rounded,
        accent: const Color(0xFF52B788),
        onTap: () => context.push('/downloads'),
      ),
      _LibraryCardSpec(
        title: 'Artist',
        subtitle: '$artistsCount ${_plural(artistsCount, 'artist')}',
        icon: Icons.person_rounded,
        accent: const Color(0xFF5DADE2),
        onTap: () => context.push('/library/artists'),
      ),
      _LibraryCardSpec(
        title: 'Album',
        subtitle: '$albumsCount ${_plural(albumsCount, 'album')}',
        icon: Icons.album_rounded,
        accent: const Color(0xFFB39DDB),
        onTap: () => context.push('/library/albums'),
      ),
      _LibraryCardSpec(
        title: 'History',
        subtitle: '$historyCount ${_plural(historyCount, 'play')}',
        icon: Icons.history_rounded,
        accent: const Color(0xFFE5C07B),
        onTap: () => context.push('/recently-played'),
      ),
    ];

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.34, 1.0],
                colors: [
                  primary.withValues(alpha: 0.10),
                  theme.scaffoldBackgroundColor.withValues(alpha: 0.96),
                  theme.scaffoldBackgroundColor,
                ],
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'Library',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    172,
                  ),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 1.0,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) =>
                          _LibrarySquareCard(spec: cards[index]),
                      childCount: cards.length,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _plural(int count, String singular) {
    return count == 1 ? singular : '${singular}s';
  }
}

@immutable
class _LibraryCardSpec {
  const _LibraryCardSpec({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
}

class _LibrarySquareCard extends StatelessWidget {
  const _LibrarySquareCard({required this.spec});

  final _LibraryCardSpec spec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SonoraGlassContainer.card(
      borderRadius: AppSpacing.roundedXl,
      tintColor: Color.alphaBlend(
        spec.accent.withValues(alpha: 0.14),
        theme.colorScheme.surface.withValues(alpha: 0.80),
      ),
      borderColor: spec.accent.withValues(alpha: 0.28),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: spec.onTap,
          borderRadius: AppSpacing.roundedXl,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: AppSpacing.roundedMd,
                        color: spec.accent.withValues(alpha: 0.18),
                        border: Border.all(
                          color: spec.accent.withValues(alpha: 0.38),
                        ),
                      ),
                      child: Icon(spec.icon, color: spec.accent, size: 24),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.42,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    spec.title,
                    maxLines: 1,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  spec.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.68),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
