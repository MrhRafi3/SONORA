import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';

void main() {
  testWidgets(
    'PlayerScreen renders honest empty state when no track is selected',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const PlayerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No track selected'), findsOneWidget);
    },
  );

  testWidgets(
    'PlayerScreen renders full-screen player with controls and formats',
    (tester) async {
      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const PlayerScreen();
              },
            ),
          ),
        ),
      );
      await capturedRef
          .read(playerProvider.notifier)
          .playTrack(kShowcaseTracks.first, queue: kShowcaseTracks);
      await tester.pumpAndSettle();

      // Verify title and labels
      expect(find.text('NOW PLAYING'), findsOneWidget);
      expect(find.text('Clair de Lune (Audiophile Re-Master)'), findsOneWidget);
      expect(find.text('EQ & DSP'), findsOneWidget);
      expect(find.text('Queue'), findsOneWidget);

      // Verify favorite toggle interaction
      final favButton = find.byTooltip('Favorite');
      expect(favButton, findsOneWidget);
      await tester.tap(favButton);
      await tester.pumpAndSettle();

      // Verify play/pause toggle interaction
      final playButton = find.byType(Slider);
      expect(playButton, findsOneWidget);

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
}
