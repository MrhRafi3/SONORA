import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../../shared/widgets/sonora_profile_avatar.dart';
import '../../../shared/widgets/sonora_profile_popup.dart';
import '../../../shared/widgets/sonora_skeleton.dart';
import '../../../shared/widgets/track_options_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../downloads/presentation/download_providers.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../data/taste_profile_service.dart';
import 'home_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _greetingForHour(int hour) {
    if (hour >= 5 && hour < 12) return 'Good morning';
    if (hour >= 12 && hour < 17) return 'Good afternoon';
    if (hour >= 17 && hour < 22) return 'Good evening';
    return 'Good night';
  }

  String _formatCurrentDate(DateTime now) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final feed = ref.watch(homeFeedProvider);
    final recentlyPlayed = ref.watch(
      onlineCollectionProvider.select((s) => s.recentlyPlayed),
    );
    final likedSongs = ref.watch(
      onlineCollectionProvider.select((s) => s.likedSongs),
    );
    final playlists = ref.watch(
      onlineCollectionProvider.select((s) => s.playlists),
    );
    final currentTrackId = ref.watch(
      playerProvider.select((s) => s.track?.canonicalId),
    );
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final activeDownloadCount = ref.watch(
      downloadsProvider.select(
        (s) => s.downloadingRecords.length + s.queuedRecords.length,
      ),
    );

    final now = DateTime.now();
    final heroArtwork =
        recentlyPlayed
            .map((t) => t.artworkUrl)
            .firstWhere(
              (u) => SonoraArtwork.parseValidHttpsUrl(u) != null,
              orElse: () => null,
            ) ??
        likedSongs
            .map((t) => t.artworkUrl)
            .firstWhere(
              (u) => SonoraArtwork.parseValidHttpsUrl(u) != null,
              orElse: () => null,
            ) ??
        feed.trendingTracks
            .map((t) => t.artworkUrl)
            .firstWhere(
              (u) => SonoraArtwork.parseValidHttpsUrl(u) != null,
              orElse: () => null,
            );

    final likedArtworks = [
      for (final t in likedSongs)
        ArtworkSource(path: t.artworkPath, url: t.artworkUrl),
    ];
    final discoverSourceTracks = feed.discoverTracks.isNotEmpty
        ? feed.discoverTracks
        : feed.trendingTracks;
    final discoverArtworks = [
      for (final t in discoverSourceTracks)
        ArtworkSource(path: t.artworkPath, url: t.artworkUrl),
    ];
    final recentArtworks = [
      for (final t in recentlyPlayed)
        ArtworkSource(path: t.artworkPath, url: t.artworkUrl),
    ];
    final playlistArtworks = <ArtworkSource>[
      for (final pl in playlists)
        if (pl.hasCustomCover)
          ArtworkSource(path: pl.coverImagePath, url: pl.artworkUrl)
        else
          ...pl.collageArtworkSources,
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RepaintBoundary(
          child: RefreshIndicator(
            color: theme.colorScheme.primary,
            onRefresh: () => ref.read(homeFeedProvider.notifier).loadFeed(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                // Floating translucent top bar
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Text(
                          'Home',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const Spacer(),
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            SonoraGlassIconButton(
                              key: const Key('home_downloads_button'),
                              icon: Icons.cloud_download_outlined,
                              tooltip: 'Downloads',
                              onPressed: () => context.push('/downloads'),
                            ),
                            if (activeDownloadCount > 0)
                              Positioned(
                                right: 6,
                                top: 6,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 8),
                        SonoraGlassIconButton(
                          icon: Icons.search_rounded,
                          tooltip: 'Search',
                          onPressed: () => context.go('/search'),
                        ),
                        const SizedBox(width: 8),
                        const _HomeProfileAvatarButton(),
                      ],
                    ),
                  ),
                ),

                // Greeting & Date
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greetingForHour(now.hour),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatCurrentDate(now),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.62,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Infinite Radio Hero Card
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    child: _InfiniteRadioCard(
                      artworkUrl: heroArtwork,
                      onPlay: () {
                        final seeds = recentlyPlayed.isNotEmpty
                            ? recentlyPlayed
                            : feed.trendingTracks;
                        ref
                            .read(playerProvider.notifier)
                            .startInfiniteRadio(seeds: seeds);
                      },
                    ),
                  ),
                ),

                // Quick Access Container
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: SonoraGlassContainer.card(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      borderRadius: BorderRadius.circular(24),
                      tintColor: sonora.surfaceElevated.withValues(alpha: 0.72),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'Quick access',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 178,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              children: [
                                _QuickAccessCard(
                                  key: const Key('quick_access_liked'),
                                  title: 'Liked Songs',
                                  subtitle: '${likedSongs.length} tracks',
                                  icon: Icons.favorite_rounded,
                                  gradientColors: const [
                                    Color(0xFF6B4249),
                                    Color(0xFF3A2227),
                                  ],
                                  artworks: likedArtworks,
                                  onTap: () => context.push('/liked-songs'),
                                ),
                                const SizedBox(width: 12),
                                _QuickAccessCard(
                                  key: const Key('quick_access_discover'),
                                  title: 'Discover',
                                  subtitle: 'Made for you',
                                  icon: Icons.explore_rounded,
                                  gradientColors: const [
                                    Color(0xFF5D6242),
                                    Color(0xFF2D301F),
                                  ],
                                  artworks: discoverArtworks,
                                  onTap: () => context.push('/discover'),
                                ),
                                const SizedBox(width: 12),
                                _QuickAccessCard(
                                  key: const Key('quick_access_recent'),
                                  title: 'Recently Played',
                                  subtitle: '${recentlyPlayed.length} played',
                                  icon: Icons.history_rounded,
                                  gradientColors: const [
                                    Color(0xFF4F465C),
                                    Color(0xFF26212E),
                                  ],
                                  artworks: recentArtworks,
                                  onTap: () => context.push('/recently-played'),
                                ),
                                const SizedBox(width: 12),
                                _QuickAccessCard(
                                  key: const Key('quick_access_playlists'),
                                  title: 'Playlists',
                                  subtitle: '${playlists.length} lists',
                                  icon: Icons.queue_music_rounded,
                                  gradientColors: const [
                                    Color(0xFF3E5663),
                                    Color(0xFF1D2930),
                                  ],
                                  artworks: playlistArtworks,
                                  onTap: () => context.go('/library'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Genre Chips
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18, bottom: 8),
                    child: SizedBox(
                      height: 38,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        itemCount: HomeFeedNotifier.genres.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final genre = HomeFeedNotifier.genres[index];
                          final selected = feed.selectedGenre == genre;
                          return ChoiceChip(
                            label: Text(genre),
                            selected: selected,
                            showCheckmark: false,
                            selectedColor: theme.colorScheme.primary.withValues(
                              alpha: 0.22,
                            ),
                            backgroundColor: sonora.surfaceElevated,
                            labelStyle: TextStyle(
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.8,
                                    ),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppSpacing.roundedFull,
                              side: BorderSide(
                                color: selected
                                    ? theme.colorScheme.primary.withValues(
                                        alpha: 0.5,
                                      )
                                    : theme.colorScheme.outline.withValues(
                                        alpha: 0.4,
                                      ),
                              ),
                            ),
                            onSelected: (_) => ref
                                .read(homeFeedProvider.notifier)
                                .selectGenre(genre),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // Personalized Recommendations (gradual cold-start -> personalized)
                if (feed.personalizedTracks.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _SectionCarouselBlock(
                      title: feed.personalizationMaturity >= 0.65
                          ? 'Made for you'
                          : 'Picked for you',
                      tracks: feed.personalizedTracks.take(10).toList(),
                      onTrackTap: (track) {
                        ref
                            .read(tasteProfileProvider.notifier)
                            .recordRecommendationClick();
                        ref
                            .read(playerProvider.notifier)
                            .playTrack(track, queue: feed.personalizedTracks);
                      },
                    ),
                  ),

                // Continue Listening (if user has recent plays)
                if (recentlyPlayed.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _SectionCarouselBlock(
                      title: 'Continue listening',
                      tracks: recentlyPlayed.take(10).toList(),
                      onTrackTap: (track) => ref
                          .read(playerProvider.notifier)
                          .playTrack(track, queue: recentlyPlayed),
                    ),
                  ),

                // Quick Picks / Trending Songs header
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Quick picks',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Trending songs worth playing',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (feed.trendingTracks.isNotEmpty) ...[
                          SonoraGlassIconButton(
                            icon: Icons.shuffle_rounded,
                            size: 36,
                            iconSize: 18,
                            tooltip: 'Shuffle',
                            onPressed: () {
                              final shuffled = List<UiTrack>.from(
                                feed.trendingTracks,
                              )..shuffle();
                              ref
                                  .read(playerProvider.notifier)
                                  .playTrack(shuffled.first, queue: shuffled);
                            },
                          ),
                          const SizedBox(width: 8),
                          SonoraPillButton(
                            label: 'Play all',
                            icon: Icons.play_arrow_rounded,
                            isSecondary: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            onPressed: () => ref
                                .read(playerProvider.notifier)
                                .playTrack(
                                  feed.trendingTracks.first,
                                  queue: feed.trendingTracks,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Trending Songs list or loading/error state
                if (feed.isLoading && feed.trendingTracks.isEmpty)
                  const SliverToBoxAdapter(
                    child: TrackListSkeleton(itemCount: 5),
                  )
                else if (feed.errorMessage != null &&
                    feed.trendingTracks.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Container(
                        padding: AppSpacing.insetsMd,
                        decoration: BoxDecoration(
                          color: sonora.surfaceElevated,
                          borderRadius: AppSpacing.roundedLg,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              size: 36,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              feed.errorMessage!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 12),
                            SonoraPillButton(
                              label: 'Retry',
                              icon: Icons.refresh_rounded,
                              onPressed: () => ref
                                  .read(homeFeedProvider.notifier)
                                  .loadFeed(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final track = feed.trendingTracks[index];
                      final isCurrent = currentTrackId == track.canonicalId;
                      return TrackTile(
                        track: track,
                        isPlaying: isCurrent && isPlaying,
                        onTap: () => ref
                            .read(playerProvider.notifier)
                            .playTrack(track, queue: feed.trendingTracks),
                        onMoreOptions: () => showTrackOptionsSheet(
                          context,
                          ref,
                          track,
                          queue: feed.trendingTracks,
                        ),
                      );
                    }, childCount: feed.trendingTracks.take(6).length),
                  ),

                // Made For You / Discover Carousel
                if (feed.discoverTracks.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _SectionCarouselBlock(
                      title: 'Made for you',
                      tracks: feed.discoverTracks,
                      onTrackTap: (track) => ref
                          .read(playerProvider.notifier)
                          .playTrack(track, queue: feed.discoverTracks),
                    ),
                  )
                else if (feed.isLoading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: CarouselSkeleton(),
                    ),
                  ),

                // Recommended Albums
                if (feed.recommendedAlbums.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _AlbumCarouselBlock(albums: feed.recommendedAlbums),
                  ),

                // Popular Artists
                if (feed.popularArtists.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _ArtistCarouselBlock(artists: feed.popularArtists),
                  ),

                // New Releases
                if (feed.newReleaseTracks.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _SectionCarouselBlock(
                      title: 'New releases',
                      tracks: feed.newReleaseTracks,
                      onTrackTap: (track) => ref
                          .read(playerProvider.notifier)
                          .playTrack(track, queue: feed.newReleaseTracks),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 172)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeProfileAvatarButton extends ConsumerWidget {
  const _HomeProfileAvatarButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(
      onlineCollectionProvider.select((s) => s.profile),
    );
    final theme = Theme.of(context);

    return Tooltip(
      message: 'Profile',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => showSonoraProfilePopup(context, profile),
          customBorder: const CircleBorder(),
          child: Container(
            width: 42,
            height: 42,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.65),
                width: 1.5,
              ),
            ),
            child: SonoraProfileAvatar(
              size: 38,
              displayName: profile.displayName,
              avatarColorValue: profile.avatarColorValue,
              avatarPath: profile.avatarPath,
              zoom: profile.avatarZoom,
              offsetX: profile.avatarOffsetX,
              offsetY: profile.avatarOffsetY,
            ),
          ),
        ),
      ),
    );
  }
}

class _InfiniteRadioCard extends StatelessWidget {
  const _InfiniteRadioCard({this.artworkUrl, required this.onPlay});

  final String? artworkUrl;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 196,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3E3034), Color(0xFF1A1618)],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (SonoraArtwork.parseValidHttpsUrl(artworkUrl) != null)
              Opacity(
                opacity: 0.42,
                child: Image.network(
                  artworkUrl!,
                  fit: BoxFit.cover,
                  cacheWidth: 640,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    const Color(0xFF141114).withValues(alpha: 0.92),
                    const Color(0xFF141114).withValues(alpha: 0.55),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: AppSpacing.roundedFull,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'LET THE MUSIC TAKE OVER',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Stay in the Moment.',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'A continuous journey through sound.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                  const Spacer(),
                  SonoraPillButton(
                    label: 'Play',
                    icon: Icons.play_arrow_rounded,
                    onPressed: onPlay,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradientColors,
    this.artworks = const [],
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> gradientColors;
  final List<ArtworkSource> artworks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasArt = artworks.any((a) => a.hasImage);

    final fallbackBox = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withValues(alpha: 0.14),
      ),
      child: Icon(icon, size: 32, color: Colors.white),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 144,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: hasArt
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          SonoraArtworkCollage(
                            sources: artworks,
                            borderRadius: BorderRadius.circular(14),
                            separatorColor: gradientColors.last.withValues(
                              alpha: 0.85,
                            ),
                            fallback: fallbackBox,
                          ),
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.58),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 0.8,
                                ),
                              ),
                              child: Icon(icon, size: 13, color: Colors.white),
                            ),
                          ),
                        ],
                      )
                    : fallbackBox,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCarouselBlock extends ConsumerWidget {
  const _SectionCarouselBlock({
    required this.title,
    required this.tracks,
    required this.onTrackTap,
  });

  final String title;
  final List<UiTrack> tracks;
  final ValueChanged<UiTrack> onTrackTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 186,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: tracks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final track = tracks[index];
                return SizedBox(
                  width: 136,
                  child: InkWell(
                    onTap: () => onTrackTap(track),
                    onLongPress: () => showTrackOptionsSheet(
                      context,
                      ref,
                      track,
                      queue: tracks,
                    ),
                    borderRadius: AppSpacing.roundedLg,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SonoraArtwork(
                          size: 136,
                          borderRadius: AppSpacing.roundedLg,
                          artworkUrl: track.artworkUrl,
                          primaryColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          accentColor: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AlbumCarouselBlock extends ConsumerWidget {
  const _AlbumCarouselBlock({required this.albums});

  final List<HomeAlbumSummary> albums;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              'Recommended albums',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 186,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: albums.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final album = albums[index];
                return SizedBox(
                  width: 136,
                  child: InkWell(
                    onTap: () {
                      if (album.tracks.isNotEmpty) {
                        ref
                            .read(playerProvider.notifier)
                            .playTrack(album.tracks.first, queue: album.tracks);
                      }
                    },
                    borderRadius: AppSpacing.roundedLg,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SonoraArtwork(
                          size: 136,
                          borderRadius: AppSpacing.roundedLg,
                          artworkUrl: album.artworkUrl,
                          primaryColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          accentColor: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 8),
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
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtistCarouselBlock extends ConsumerWidget {
  const _ArtistCarouselBlock({required this.artists});

  final List<HomeArtistSummary> artists;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              'Popular artists',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 146,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: artists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final artist = artists[index];
                return SizedBox(
                  width: 104,
                  child: InkWell(
                    onTap: () {
                      if (artist.tracks.isNotEmpty) {
                        ref
                            .read(playerProvider.notifier)
                            .playTrack(
                              artist.tracks.first,
                              queue: artist.tracks,
                            );
                      }
                    },
                    borderRadius: AppSpacing.roundedFull,
                    child: Column(
                      children: [
                        SonoraArtwork(
                          size: 100,
                          borderRadius: AppSpacing.roundedFull,
                          artworkUrl: artist.artworkUrl,
                          primaryColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          accentColor: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
