import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/app/app_shell.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/core/services/artwork_cache_service.dart';
import 'package:sonora/features/library/data/desktop_library_scanner.dart';
import 'package:sonora/features/library/data/drift_library_repository.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/shared/widgets/mini_player.dart';

void main() {
  setUp(() {
    AppPreferencesService.setTestPreferences(<String, dynamic>{});
  });

  tearDown(() {
    AppPreferencesService.resetForTesting();
  });

  group('DesktopLibraryScanner & DriftLibraryRepository', () {
    test(
      'scans valid audio files, ignores hidden/non-audio, preserves favorites, and marks deleted unavailable',
      () async {
        final tempRoot = await Directory.systemTemp.createTemp(
          'sonora_desktop_scan_',
        );
        final artDir = await Directory.systemTemp.createTemp(
          'sonora_desktop_art_',
        );
        addTearDown(() async {
          if (await tempRoot.exists()) {
            await tempRoot.delete(recursive: true);
          }
          if (await artDir.exists()) {
            await artDir.delete(recursive: true);
          }
        });

        final subDir = Directory(p.join(tempRoot.path, 'Albums'));
        await subDir.create(recursive: true);
        final validMp3 = File(p.join(subDir.path, '01_Track_One.mp3'));
        await validMp3.writeAsBytes(List<int>.filled(64, 0));
        final validFlac = File(p.join(tempRoot.path, '02_Lossless.flac'));
        await validFlac.writeAsBytes(List<int>.filled(64, 0));
        await File(p.join(tempRoot.path, 'notes.txt')).writeAsString('ignore');
        await File(p.join(tempRoot.path, 'cover.jpg')).writeAsBytes([1, 2, 3]);
        await File(p.join(tempRoot.path, '.hidden.mp3')).writeAsBytes([1, 2]);

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final scanner = DesktopLibraryScanner(
          artworkCacheService: ArtworkCacheService(customCacheDir: artDir),
        );
        final repo = DriftLibraryRepository(
          database: db,
          desktopScanner: scanner,
        );

        // Nonexistent path returns empty safely without throwing.
        final emptyItems = await scanner.scanDirectory(
          p.join(tempRoot.path, 'does_not_exist'),
        );
        expect(emptyItems, isEmpty);

        final summary = await repo.scanDesktopDirectoryPath(tempRoot.path);
        expect(summary.isSuccess, isTrue);
        expect(summary.scannedCount, 2);
        expect(summary.newlyAddedCount, 2);

        final tracks = await repo.getTracks();
        expect(tracks.length, 2);

        // Favorite one track, then rescan and confirm favorite is preserved.
        final firstId = tracks.first.id;
        await repo.toggleFavorite(firstId, true);
        final rescanSummary = await repo.scanDesktopDirectoryPath(
          tempRoot.path,
        );
        expect(rescanSummary.newlyAddedCount, 0);
        final refetched = await repo.getTrackById(firstId);
        expect(refetched?.isFavorite, isTrue);

        // Delete one file and verify availability check marks it unavailable.
        await validFlac.delete();
        final markedUnavailable = await repo.verifyDesktopTrackAvailability();
        expect(markedUnavailable, 1);

        final remaining = await repo.getTracks();
        expect(remaining.length, 1);
        expect(remaining.first.filePath, validMp3.path);
      },
    );

    test('scanFilePaths skips missing files and deduplicates paths', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'sonora_desktop_files_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final trackFile = File(p.join(tempDir.path, 'sample.m4a'));
      await trackFile.writeAsBytes(List<int>.filled(32, 0));

      final scanner = DesktopLibraryScanner();
      final items = await scanner.scanFilePaths([
        trackFile.path,
        trackFile.path,
        p.join(tempDir.path, 'missing.mp3'),
      ]);

      expect(items.length, 1);
      expect(items.first.fileExtension, 'm4a');
      expect(items.first.platformSource, 'desktop_filesystem');
    });
  });

  group('PlayerNotifier desktop volume & mute', () {
    test(
      'setVolume clamps 0..1 and toggleMute restores previous volume',
      () async {
        final fakePlayer = FakeAudioPlayerFacade();
        final container = ProviderContainer(
          overrides: [audioPlayerFacadeProvider.overrideWithValue(fakePlayer)],
        );
        addTearDown(() {
          container.dispose();
          fakePlayer.dispose();
        });

        final notifier = container.read(playerProvider.notifier);

        await notifier.setVolume(0.65);
        expect(container.read(playerProvider).volume, closeTo(0.65, 0.001));
        expect(container.read(playerProvider).isMuted, isFalse);
        expect(fakePlayer.volume, closeTo(0.65, 0.001));

        await notifier.setVolume(1.5);
        expect(container.read(playerProvider).volume, 1.0);

        await notifier.setVolume(0.4);
        await notifier.toggleMute();
        expect(container.read(playerProvider).isMuted, isTrue);
        expect(container.read(playerProvider).volume, 0.0);
        expect(fakePlayer.volume, 0.0);

        await notifier.toggleMute();
        expect(container.read(playerProvider).isMuted, isFalse);
        expect(container.read(playerProvider).volume, closeTo(0.4, 0.001));
        expect(fakePlayer.volume, closeTo(0.4, 0.001));
      },
    );
  });

  group('Desktop MiniPlayer & AppShell UI', () {
    const sampleTrack = UiTrack(
      id: 'desktop-ui-1',
      title: 'Desktop Test Track',
      artist: 'SONORA Artist',
      album: 'Test Album',
      duration: Duration(minutes: 3, seconds: 20),
      audioFormat: 'FLAC',
    );

    testWidgets(
      'MiniPlayer shows previous and volume slider on wide layout, hides on mobile',
      (tester) async {
        final fakePlayer = FakeAudioPlayerFacade();
        final container = ProviderContainer(
          overrides: [audioPlayerFacadeProvider.overrideWithValue(fakePlayer)],
        );
        addTearDown(() {
          container.dispose();
          fakePlayer.dispose();
        });

        await container
            .read(playerProvider.notifier)
            .playTrack(sampleTrack, queue: [sampleTrack]);

        // Wide desktop layout
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(body: Center(child: MiniPlayer())),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('mini_player_prev_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('mini_player_volume_slider')),
          findsOneWidget,
        );

        // Narrow mobile layout
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(body: Center(child: MiniPlayer())),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('mini_player_prev_button')), findsNothing);
        expect(
          find.byKey(const Key('mini_player_volume_slider')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'AppShell renders NavigationRail on desktop and protects TextField from Space shortcut',
      (tester) async {
        final fakePlayer = FakeAudioPlayerFacade();
        final container = ProviderContainer(
          overrides: [audioPlayerFacadeProvider.overrideWithValue(fakePlayer)],
        );
        addTearDown(() {
          container.dispose();
          fakePlayer.dispose();
        });

        await container
            .read(playerProvider.notifier)
            .playTrack(sampleTrack, queue: [sampleTrack]);

        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final textController = TextEditingController();
        addTearDown(textController.dispose);

        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (context, state, shell) =>
                  AppShell(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/home',
                      builder: (context, state) => Scaffold(
                        body: Center(
                          child: TextField(
                            key: const Key('desktop_shortcut_field'),
                            controller: textController,
                          ),
                        ),
                      ),
                    ),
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
                      builder: (_, _) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);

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

        expect(find.byType(NavigationRail), findsOneWidget);
        expect(container.read(playerProvider).isPlaying, isTrue);

        // Space outside TextField toggles playback on desktop.
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(container.read(playerProvider).isPlaying, isFalse);

        // Focusing TextField protects Space from toggling playback.
        await tester.tap(find.byKey(const Key('desktop_shortcut_field')));
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(container.read(playerProvider).isPlaying, isFalse);
      },
    );
  });
}
