import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/presentation/liked_songs_screen.dart';
import 'package:sonora/features/collection/presentation/recently_played_screen.dart';
import 'package:sonora/features/library/presentation/library_screen.dart';
import 'package:sonora/features/library/presentation/library_section_screens.dart';

void main() {
  setUp(OnlineCollectionService.resetForTesting);

  testWidgets('LibraryScreen renders six primary square cards and navigates', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/library',
      routes: [
        GoRoute(path: '/library', builder: (_, _) => const LibraryScreen()),
        GoRoute(
          path: '/library/playlists',
          builder: (_, _) => const LibraryPlaylistsScreen(),
        ),
        GoRoute(
          path: '/liked-songs',
          builder: (_, _) => const LikedSongsScreen(),
        ),
        GoRoute(
          path: '/recently-played',
          builder: (_, _) => const RecentlyPlayedScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Playlist'), findsOneWidget);
    expect(find.text('Favourites'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Artist'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('History'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Album'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Radio'), findsNothing);
    expect(find.text('Local Files'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Favourites'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Favourites'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('No liked songs yet'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('No listening history yet'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
