import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';

void main() {
  setUp(OnlineCollectionService.resetForTesting);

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

      expect(find.text('Select a song to start streaming.'), findsOneWidget);
    },
  );

  testWidgets(
    'PlayerScreen renders full-screen player with controls and online actions',
    (tester) async {
      final track = UiTrack(
        id: 'remote:youtube_music:vid1',
        title: 'Brooklyn Baby',
        artist: 'Lana Del Rey',
        album: 'Ultraviolence',
        duration: const Duration(minutes: 5, seconds: 52),
        audioFormat: 'OPUS',
        providerId: 'youtube_music',
        externalId: 'vid1',
        sourceRef: const RemoteMediaSource(
          providerId: 'youtube_music',
          externalId: 'vid1',
        ),
      );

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
          .playTrack(track, queue: [track]);
      await tester.pumpAndSettle();

      expect(find.text('NOW PLAYING'), findsOneWidget);
      expect(find.text('Brooklyn Baby'), findsOneWidget);
      expect(find.text('Lyrics'), findsOneWidget);
      expect(find.text('Queue'), findsOneWidget);
      expect(find.text('EQ'), findsOneWidget);

      final favButton = find.byTooltip('Like song');
      expect(favButton, findsOneWidget);
      await tester.tap(favButton);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Remove from Liked Songs'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
}
