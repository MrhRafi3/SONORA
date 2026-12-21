import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/library/presentation/library_screen.dart';

void main() {
  setUp(OnlineCollectionService.resetForTesting);

  testWidgets(
    'LibraryScreen renders Online Collection tabs and playlist creation',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const LibraryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Playlists'), findsOneWidget);
      expect(find.text('Liked Songs'), findsOneWidget);
      expect(find.text('Downloads'), findsOneWidget);
      expect(find.text('Albums'), findsOneWidget);
      expect(find.text('Artists'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Radio'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Radio'), findsOneWidget);

      await tester.tap(find.text('Liked Songs'));
      await tester.pumpAndSettle();
      expect(find.text('No liked songs yet'), findsOneWidget);

      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('No listening history yet'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
}
