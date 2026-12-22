import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/collection/presentation/liked_songs_screen.dart';
import '../features/collection/presentation/recently_played_screen.dart';
import '../features/discover/presentation/category_detail_screen.dart';
import '../features/discover/presentation/discover_screen.dart';
import '../features/downloads/presentation/downloads_screen.dart';
import '../features/equalizer/presentation/equalizer_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/library/presentation/library_section_screens.dart';
import '../features/player/presentation/full_screen_lyrics_screen.dart';
import '../features/player/presentation/player_screen.dart';
import '../features/playlists/presentation/playlist_detail_screen.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/settings/presentation/subpages/about_settings_screen.dart';
import '../features/settings/presentation/subpages/advanced_settings_screen.dart';
import '../features/settings/presentation/subpages/appearance_settings_screen.dart';
import '../features/settings/presentation/subpages/feedback_screen.dart';
import '../features/settings/presentation/subpages/library_storage_settings_screen.dart';
import '../features/settings/presentation/subpages/notifications_settings_screen.dart';
import '../features/settings/presentation/subpages/playback_settings_screen.dart';
import '../features/settings/presentation/subpages/privacy_settings_screen.dart';
import '../features/splash/presentation/splash_screen.dart';
import 'app_shell.dart';
import 'theme/app_motion.dart';

/// Riverpod provider delivering the application's [GoRouter] configuration
/// with unified fluid transitions across pages and modals.
final routerProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'rootNav');
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    debugLogDiagnostics: false,
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const SplashScreen(),
          transitionType: AppTransitionType.fade,
          duration: const Duration(milliseconds: 360),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'home',
                pageBuilder: (context, state) => AppMotion.buildPage(
                  key: state.pageKey,
                  child: const HomeScreen(),
                  transitionType: AppTransitionType.fade,
                  duration: const Duration(milliseconds: 360),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                name: 'library',
                pageBuilder: (context, state) => AppMotion.buildPage(
                  key: state.pageKey,
                  child: const LibraryScreen(),
                  transitionType: AppTransitionType.fade,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                name: 'search',
                pageBuilder: (context, state) => AppMotion.buildPage(
                  key: state.pageKey,
                  child: const SearchScreen(),
                  transitionType: AppTransitionType.fade,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                pageBuilder: (context, state) => AppMotion.buildPage(
                  key: state.pageKey,
                  child: const SettingsScreen(),
                  transitionType: AppTransitionType.fade,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/player',
        name: 'player',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const PlayerScreen(),
          transitionType: AppTransitionType.modalSlideUp,
        ),
      ),
      GoRoute(
        path: '/lyrics',
        name: 'lyrics',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const FullScreenLyricsScreen(),
          transitionType: AppTransitionType.modalSlideUp,
        ),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const ProfileScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/profile/edit',
        name: 'profile_edit',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const EditProfileScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/discover',
        name: 'discover',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const DiscoverScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/liked-songs',
        name: 'liked_songs',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const LikedSongsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/recently-played',
        name: 'recently_played',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const RecentlyPlayedScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/downloads',
        name: 'downloads',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const DownloadsScreen(standalone: true),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/library/playlists',
        name: 'library_playlists',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const LibraryPlaylistsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/library/artists',
        name: 'library_artists',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const LibraryArtistsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/library/albums',
        name: 'library_albums',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const LibraryAlbumsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/category/:name',
        name: 'category_detail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final name = Uri.decodeComponent(
            state.pathParameters['name'] ?? 'Music',
          );
          return AppMotion.buildPage(
            key: state.pageKey,
            child: CategoryDetailScreen(categoryName: name),
            transitionType: AppTransitionType.sharedAxis,
          );
        },
      ),
      GoRoute(
        path: '/equalizer',
        name: 'equalizer',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const EqualizerScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/playlist/:id',
        name: 'playlist_detail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final playlistId = state.pathParameters['id'] ?? '';
          final title = state.uri.queryParameters['name'] ?? 'Playlist';
          final isSmart = state.uri.queryParameters['smart'] == 'true';
          return AppMotion.buildPage(
            key: state.pageKey,
            child: PlaylistDetailScreen(
              playlistId: playlistId,
              initialTitle: title,
              isSmart: isSmart,
            ),
            transitionType: AppTransitionType.sharedAxis,
          );
        },
      ),

      // --- Settings Subpage Routes ---
      GoRoute(
        path: '/settings/playback',
        name: 'settings_playback',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const PlaybackSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/appearance',
        name: 'settings_appearance',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const AppearanceSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/library',
        name: 'settings_library',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const LibraryStorageSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/notifications',
        name: 'settings_notifications',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const NotificationsSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/privacy',
        name: 'settings_privacy',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const PrivacyPermissionsSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/feedback',
        name: 'settings_feedback',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const FeedbackScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/about',
        name: 'settings_about',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const AboutSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
      GoRoute(
        path: '/settings/advanced',
        name: 'settings_advanced',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => AppMotion.buildPage(
          key: state.pageKey,
          child: const AdvancedSettingsScreen(),
          transitionType: AppTransitionType.sharedAxis,
        ),
      ),
    ],
  );
});
