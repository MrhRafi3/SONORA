import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/sonora_artwork.dart';
import '../../../shared/widgets/sonora_artwork_collage.dart';
import '../../../shared/widgets/sonora_buttons.dart';
import '../../../shared/widgets/sonora_overlay_host.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../downloads/presentation/widgets/collection_download_button.dart';
import '../../player/presentation/player_state.dart';
import '../../playlists/presentation/widgets/playlist_editor_dialog.dart';

/// Dedicated Playlists destination opened from the Library grid.
class LibraryPlaylistsScreen extends ConsumerWidget {
  const LibraryPlaylistsScreen({super.key});

  Future<void> _showCreatePlaylistDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final result = await showSonoraOverlayDialog<PlaylistEditorResult>(
      context: context,
      ref: ref,
      builder: (_) => const PlaylistEditorDialog(
        title: 'Create Playlist',
        confirmLabel: 'Create',
      ),
    );
    if (!context.mounted || result == null) return;
    ref
        .read(onlineCollectionProvider.notifier)
        .createPlaylist(
          name: result.name,
          description: result.description,
          isPublic: result.isPublic,
          coverImagePath: result.coverImagePath,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(
      onlineCollectionProvider.select((s) => s.playlists),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlists'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: SonoraPillButton(
              label: 'New',
              icon: Icons.add_rounded,
              isSecondary: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              onPressed: () => _showCreatePlaylistDialog(context, ref),
            ),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: playlists.isEmpty
            ? EmptyStateView(
                icon: Icons.queue_music_rounded,
                title: 'No playlists yet',
                message:
                    'Create a playlist to organize your favorite online tracks.',
                actionLabel: 'Create Playlist',
                onAction: () => _showCreatePlaylistDialog(context, ref),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: playlists.length,
                itemBuilder: (context, index) {
                  final pl = playlists[index];
                  return ListTile(
                    leading: SonoraPlaylistArtwork(
                      playlist: pl,
                      size: 52,
                      borderRadius: AppSpacing.roundedMd,
                    ),
                    title: Text(
                      pl.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${pl.tracks.length} tracks • ${pl.isPublic ? 'Public' : 'Private'}',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(
                      '/playlist/${pl.id}?name=${Uri.encodeComponent(pl.name)}',
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Dedicated Artists destination opened from the Library grid.
class LibraryArtistsScreen extends ConsumerWidget {
  const LibraryArtistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ref.watch(
      onlineCollectionProvider.select((s) => s.followedArtists),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Artists')),
      body: SafeArea(
        bottom: false,
        child: artists.isEmpty
            ? EmptyStateView(
                icon: Icons.person_outline_rounded,
                title: 'No followed artists',
                message: 'Follow artists from Search or track options.',
                actionLabel: 'Find Artists',
                onAction: () => context.go('/search'),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: artists.length,
                itemBuilder: (context, index) {
                  final artist = artists[index];
                  return ListTile(
                    leading: SonoraArtwork(
                      size: 48,
                      borderRadius: AppSpacing.roundedFull,
                      artworkUrl: artist.artworkUrl,
                    ),
                    title: Text(artist.name),
                    trailing: TextButton(
                      onPressed: () => ref
                          .read(onlineCollectionProvider.notifier)
                          .toggleFollowArtist(artist),
                      child: const Text('Unfollow'),
                    ),
                    onTap: () => context.go('/search'),
                  );
                },
              ),
      ),
    );
  }
}

/// Dedicated Albums destination opened from the Library grid.
class LibraryAlbumsScreen extends ConsumerWidget {
  const LibraryAlbumsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(
      onlineCollectionProvider.select((s) => s.savedAlbums),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Albums')),
      body: SafeArea(
        bottom: false,
        child: albums.isEmpty
            ? EmptyStateView(
                icon: Icons.album_outlined,
                title: 'No saved albums',
                message:
                    'Save albums from Search or track options to find them here.',
                actionLabel: 'Browse Search',
                onAction: () => context.go('/search'),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: albums.length,
                itemBuilder: (context, index) {
                  final album = albums[index];
                  return ListTile(
                    leading: SonoraArtwork(
                      size: 52,
                      borderRadius: AppSpacing.roundedSm,
                      artworkUrl: album.effectiveArtworkUrl,
                    ),
                    title: Text(
                      album.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${album.artist} • ${album.tracks.length} tracks',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CollectionDownloadButton(
                          tracks: album.tracks,
                          compact: true,
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => ref
                              .read(onlineCollectionProvider.notifier)
                              .toggleSaveAlbum(album),
                        ),
                      ],
                    ),
                    onTap: () {
                      if (album.tracks.isNotEmpty) {
                        ref
                            .read(playerProvider.notifier)
                            .playTrack(album.tracks.first, queue: album.tracks);
                      }
                    },
                  );
                },
              ),
      ),
    );
  }
}
