import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../player/presentation/player_state.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final collection = ref.watch(onlineCollectionProvider);
    final profile = collection.profile;
    final minutes = (collection.totalListeningSeconds / 60).round();
    final hasAvatar =
        profile.avatarPath != null && profile.avatarPath!.isNotEmpty;
    final initial = profile.displayName.isNotEmpty
        ? profile.displayName[0].toUpperCase()
        : 'L';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Edit profile',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/profile/edit'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Container(
              padding: AppSpacing.insetsLg,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(profile.bannerColorValue).withValues(
                      alpha: theme.brightness == Brightness.dark ? 0.9 : 0.2,
                    ),
                    sonora.surfaceElevated,
                  ],
                ),
                borderRadius: AppSpacing.roundedXl,
                border: Border.all(
                  color: theme.colorScheme.outline.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: Color(profile.avatarColorValue),
                        child: hasAvatar
                            ? ClipOval(
                                child: SizedBox(
                                  width: 72,
                                  height: 72,
                                  child: Transform.scale(
                                    scale: profile.avatarZoom,
                                    child: Image.file(
                                      File(profile.avatarPath!),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Center(
                                        child: Text(
                                          initial,
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                                color: Colors.black,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : Text(
                                initial,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '@${profile.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: AppSpacing.roundedFull,
                              ),
                              child: Text(
                                'Stored locally on this device',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (profile.bio.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      profile.bio,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.85,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/profile/edit'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit Profile'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Listening Statistics',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.0,
              children: [
                _StatCard(
                  label: 'Tracks Played',
                  value: '${collection.totalPlays}',
                ),
                _StatCard(label: 'Minutes Listened', value: '$minutes min'),
                _StatCard(
                  label: 'Liked Songs',
                  value: '${collection.likedSongs.length}',
                ),
                _StatCard(
                  label: 'Playlists',
                  value: '${collection.playlists.length}',
                ),
              ],
            ),
            if (collection.topArtists.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Top Artists',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ...collection.topArtists.map(
                (entry) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const SonoraArtwork(
                    size: 40,
                    borderRadius: AppSpacing.roundedFull,
                  ),
                  title: Text(entry.key),
                  trailing: Text(
                    '${entry.value} plays',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Your Collection',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.favorite_rounded),
              title: const Text('Liked Songs'),
              trailing: Text('${collection.likedSongs.length}'),
              onTap: () => context.go('/library'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.queue_music_rounded),
              title: const Text('Playlists'),
              trailing: Text('${collection.playlists.length}'),
              onTap: () => context.go('/library'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline_rounded),
              title: const Text('Followed Artists'),
              trailing: Text('${collection.followedArtists.length}'),
              onTap: () => context.go('/library'),
            ),
            if (collection.recentlyPlayed.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Recently Played',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              ...collection.recentlyPlayed
                  .take(5)
                  .map(
                    (track) => TrackTile(
                      track: track,
                      onTap: () => ref
                          .read(playerProvider.notifier)
                          .playTrack(track, queue: collection.recentlyPlayed),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.sonoraTheme.surfaceElevated,
        borderRadius: AppSpacing.roundedLg,
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}
