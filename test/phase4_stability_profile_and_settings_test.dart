import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/app/app_shell.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/domain/collection_models.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_screen.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/profile/presentation/widgets/avatar_crop_dialog.dart';
import 'package:sonora/features/settings/presentation/settings_screen.dart';
import 'package:sonora/shared/widgets/sonora_profile_avatar.dart';

UiTrack _localTrack(String id, String title, String artist) {
  return UiTrack(
    id: id,
    title: title,
    artist: artist,
    album: 'Test Album',
    duration: const Duration(minutes: 4, seconds: 0),
    audioFormat: 'FLAC',
    filePath: '/tmp/$id.flac',
  );
}

void main() {
  setUp(() {
    OnlineCollectionService.resetForTesting();
    AppPreferencesService.resetForTesting();
  });

  group('Phase 4 — Overflow-Free Transitions & Responsive PlayerScreen', () {
    testWidgets(
      'PlayerScreen renders without overflow across compact, standard, and keyboard-inset viewports',
      (tester) async {
        const viewports = [
          Size(320, 568),
          Size(360, 640),
          Size(390, 844),
          Size(800, 600),
        ];

        final track = _localTrack('ov1', 'Overflow Free Track', 'Artist');
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(
              FakeAudioPlayerFacade(),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(playerProvider.notifier).playTrack(track);

        for (final viewport in viewports) {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: viewport,
                viewInsets: const EdgeInsets.only(bottom: 300),
              ),
              child: UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  theme: AppTheme.darkTheme,
                  home: const PlayerScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Overflow Free Track'), findsOneWidget);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'Navigating from Search/Capsule to PlayerScreen produces zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final track = _localTrack('nav1', 'Capsule Track', 'Capsule Artist');
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(
              FakeAudioPlayerFacade(),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(playerProvider.notifier).playTrack(track);

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, _, shell) => AppShell(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/library',
                      builder: (_, _) => const SizedBox.shrink(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/search',
                      builder: (_, _) => const SizedBox.shrink(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/settings',
                      builder: (_, _) => const SettingsScreen(),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(path: '/player', builder: (_, _) => const PlayerScreen()),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Capsule Track'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(PlayerScreen), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      },
    );
  });

  group('Phase 4 — Glossy Settings Profile & Interactive Avatar Crop', () {
    testWidgets(
      'SettingsScreen renders glossy Profile card and updates immediately with HomeScreen',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('settings_profile_card')), findsOneWidget);
        expect(find.text('Listener'), findsOneWidget);
        expect(find.text('@sonora_listener'), findsNothing);
        expect(find.text('Edit'), findsOneWidget);

        container
            .read(onlineCollectionProvider.notifier)
            .updateProfile(
              displayName: 'Rafi',
              username: 'mrhrafi',
              avatarZoom: 1.6,
              avatarOffsetX: 0.25,
              avatarOffsetY: -0.15,
            );
        await tester.pump();

        expect(find.text('Rafi'), findsOneWidget);
        expect(find.text('@mrhrafi'), findsNothing);

        // Verify HomeScreen uses the same updated profile via SonoraProfileAvatar
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pump();
        final homeAvatar = tester.widget<SonoraProfileAvatar>(
          find.byType(SonoraProfileAvatar),
        );
        expect(homeAvatar.displayName, 'Rafi');
        expect(homeAvatar.zoom, 1.6);
        expect(homeAvatar.offsetX, 0.25);
        expect(homeAvatar.offsetY, -0.15);

        // Tapping Home profile avatar opens the Instagram-style popup
        await tester.tap(find.byType(SonoraProfileAvatar));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sonora_profile_popup')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('sonora_profile_popup')),
            matching: find.text('Rafi'),
          ),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(12, 12));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sonora_profile_popup')), findsNothing);
      },
    );

    test(
      'UserProfile persists avatarZoom, avatarOffsetX, and avatarOffsetY',
      () {
        const profile = UserProfile(
          displayName: 'Rafi',
          username: 'mrhrafi',
          avatarPath: '/tmp/avatar.png',
          avatarZoom: 1.8,
          avatarOffsetX: 0.4,
          avatarOffsetY: -0.3,
        );

        final restored = UserProfile.fromJson(profile.toJson());
        expect(restored.avatarZoom, 1.8);
        expect(restored.avatarOffsetX, 0.4);
        expect(restored.avatarOffsetY, -0.3);
        expect(restored.avatarPath, '/tmp/avatar.png');
      },
    );

    testWidgets(
      'AvatarCropDialog supports zoom adjustment, reset, cancel, and apply',
      (tester) async {
        AvatarCropResult? result;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await showDialog<AvatarCropResult>(
                      context: context,
                      builder: (_) => const AvatarCropDialog(
                        imagePath: '/tmp/sample_photo.jpg',
                        initialZoom: 1.2,
                      ),
                    );
                  },
                  child: const Text('Open Crop'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Crop'));
        await tester.pumpAndSettle();

        expect(find.text('Crop Profile Picture'), findsOneWidget);
        expect(
          find.byKey(const Key('avatar_crop_gesture_area')),
          findsOneWidget,
        );

        // Adjust zoom slider then Reset
        await tester.drag(find.byType(Slider), const Offset(80, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Apply Crop'));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.zoom, 1.0);
        expect(result!.offsetX, 0.0);
        expect(result!.offsetY, 0.0);
      },
    );

    testWidgets(
      'SonoraProfileAvatar preserves aspect ratio by avoiding dual cacheWidth/cacheHeight',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SonoraProfileAvatar(
                size: 48,
                displayName: 'Rafi',
                avatarColorValue: 0xFFE8C5C9,
                avatarPath: '/tmp/non_square_photo.jpg',
                zoom: 1.5,
                offsetX: 0.2,
                offsetY: -0.1,
              ),
            ),
          ),
        );
        await tester.pump();

        final img = tester.widget<Image>(find.byType(Image));
        final resizeProvider = img.image as ResizeImage;
        expect(resizeProvider.width, isNotNull);
        expect(resizeProvider.height, isNull);
      },
    );
  });
}
