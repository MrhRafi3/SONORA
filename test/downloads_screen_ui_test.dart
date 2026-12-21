import 'dart:async';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/core/services/connectivity_service.dart';
import 'package:sonora/features/downloads/data/download_repository.dart';
import 'package:sonora/features/downloads/data/download_storage_service.dart';
import 'package:sonora/features/downloads/domain/download_models.dart';
import 'package:sonora/features/downloads/presentation/download_providers.dart';
import 'package:sonora/features/downloads/presentation/downloads_screen.dart';
import 'package:sonora/features/home/presentation/home_screen.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/metadata/presentation/metadata_providers.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/player/presentation/widgets/live_lyrics_view.dart';
import 'package:sonora/features/settings/presentation/subpages/library_storage_settings_screen.dart';

class _InMemoryDownloadRepository extends DownloadRepository {
  _InMemoryDownloadRepository({
    required super.database,
    required super.storageService,
  });

  final Map<String, DownloadedTrackRecord> _items = {};
  final StreamController<List<DownloadedTrackRecord>> _ctrl =
      StreamController<List<DownloadedTrackRecord>>.broadcast();

  void _emit() {
    if (!_ctrl.isClosed) {
      final list = _items.values.toList()
        ..sort(
          (a, b) => (b.downloadedAt ?? b.updatedAt).compareTo(
            a.downloadedAt ?? a.updatedAt,
          ),
        );
      _ctrl.add(list);
    }
  }

  @override
  Stream<List<DownloadedTrackRecord>> watchAllDownloads() async* {
    yield _items.values.toList()..sort(
      (a, b) => (b.downloadedAt ?? b.updatedAt).compareTo(
        a.downloadedAt ?? a.updatedAt,
      ),
    );
    yield* _ctrl.stream;
  }

  @override
  Future<List<DownloadedTrackRecord>> getAllDownloads() async =>
      _items.values.toList();

  @override
  Future<DownloadedTrackRecord?> getDownload(String trackId) async =>
      _items[trackId];

  @override
  Future<void> upsertRecord(DownloadedTrackRecord record) async {
    _items[record.trackId] = record;
    _emit();
  }

  @override
  Future<void> deleteDownload(String trackId) async {
    _items.remove(trackId);
    _emit();
  }

  @override
  Future<void> deleteDownloads(List<String> trackIds) async {
    for (final id in trackIds) {
      _items.remove(id);
    }
    _emit();
  }

  @override
  Future<int> clearCompletedDownloads() async {
    final before = _items.length;
    _items.removeWhere((_, v) => v.status == DownloadStatus.completed);
    _emit();
    return before - _items.length;
  }

  @override
  Future<DownloadsStats> computeStats() async {
    var completed = 0;
    var failed = 0;
    var bytes = 0;
    for (final r in _items.values) {
      if (r.status == DownloadStatus.completed) {
        completed++;
        bytes += r.fileSizeBytes;
      } else if (r.status == DownloadStatus.failed) {
        failed++;
      }
    }
    return DownloadsStats(
      completedCount: completed,
      failedCount: failed,
      totalBytes: bytes,
    );
  }

  @override
  Future<
    ({
      int recoveredPaused,
      int markedInterruptedFailed,
      int markedMissingFiles,
      int cleanedOrphanTemp,
      int cleanedOrphanAudio,
    })
  >
  reconcileOnStartup({Set<String> activeInFlightIds = const {}}) async {
    return (
      recoveredPaused: 0,
      markedInterruptedFailed: 0,
      markedMissingFiles: 0,
      cleanedOrphanTemp: 0,
      cleanedOrphanAudio: 0,
    );
  }

  Future<void> dispose() => _ctrl.close();
}

void main() {
  group('DownloadsScreen UI', () {
    late Directory tempDir;
    late AppDatabase db;
    late DownloadStorageService storage;
    late _InMemoryDownloadRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sonora_dl_ui_');
      db = AppDatabase(NativeDatabase.memory());
      storage = DownloadStorageService(
        customRootDir: Directory(p.join(tempDir.path, 'downloads')),
      );
      repo = _InMemoryDownloadRepository(database: db, storageService: storage);
    });

    tearDown(() async {
      await repo.dispose();
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<void> seedCompleted({
      required String id,
      required String title,
      required String artist,
      required String album,
      required DateTime downloadedAt,
      int bytes = 1024,
    }) async {
      await repo.upsertRecord(
        DownloadedTrackRecord(
          trackId: 'remote:audius:$id',
          providerId: 'audius',
          externalId: id,
          title: title,
          artist: artist,
          album: album,
          duration: const Duration(minutes: 3),
          audioFormat: 'MP3',
          fileExtension: 'mp3',
          status: DownloadStatus.completed,
          localFilePath: '/managed/$id.mp3',
          fileSizeBytes: bytes,
          createdAt: downloadedAt,
          updatedAt: downloadedAt,
          downloadedAt: downloadedAt,
        ),
      );
    }

    Widget wrap(Widget child) => ProviderScope(
      overrides: [
        downloadRepositoryProvider.overrideWithValue(repo),
        downloadStorageServiceProvider.overrideWithValue(storage),
        audioPlayerFacadeProvider.overrideWithValue(FakeAudioPlayerFacade()),
      ],
      child: MaterialApp(theme: AppTheme.darkTheme, home: child),
    );

    testWidgets('shows empty state when no downloads exist', (tester) async {
      await tester.pumpWidget(wrap(const DownloadsScreen(standalone: true)));
      await tester.pumpAndSettle();

      expect(find.text('No downloads yet'), findsOneWidget);
    });

    testWidgets(
      'supports search, artist/album browsing, and failed state display',
      (tester) async {
        final now = DateTime.now();
        await seedCompleted(
          id: '1',
          title: 'Alpha Horizon',
          artist: 'Zed Band',
          album: 'Midnight Echo',
          downloadedAt: now.subtract(const Duration(hours: 2)),
        );
        await seedCompleted(
          id: '2',
          title: 'Beta Drift',
          artist: 'Aria Solo',
          album: 'Solar Wind',
          downloadedAt: now,
        );
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:f1',
            providerId: 'audius',
            externalId: 'f1',
            title: 'Broken Track',
            artist: 'Err Artist',
            album: 'Err Album',
            duration: const Duration(minutes: 2),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.failed,
            errorMessage: 'Network timeout',
            createdAt: now,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(wrap(const DownloadsScreen(standalone: true)));
        await tester.pumpAndSettle();

        expect(find.text('Alpha Horizon'), findsOneWidget);
        expect(find.text('Beta Drift'), findsOneWidget);
        expect(find.text('Play All'), findsOneWidget);
        expect(find.text('Shuffle'), findsOneWidget);
        expect(
          find.byKey(const Key('downloads_storage_progress')),
          findsOneWidget,
        );
        expect(find.text('01'), findsOneWidget);
        expect(find.text('02'), findsOneWidget);
        expect(find.textContaining('1.0 KB'), findsWidgets);

        await tester.enterText(find.byType(TextField), 'Alpha');
        await tester.pumpAndSettle();
        expect(find.text('Alpha Horizon'), findsOneWidget);
        expect(find.text('Beta Drift'), findsNothing);

        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Artists'));
        await tester.pumpAndSettle();
        expect(find.text('Aria Solo'), findsOneWidget);
        expect(find.text('Zed Band'), findsOneWidget);

        await tester.tap(find.text('Albums'));
        await tester.pumpAndSettle();
        expect(find.text('Midnight Echo'), findsOneWidget);
        expect(find.text('Solar Wind'), findsOneWidget);

        // Switch to Downloading tab to inspect failed download + Retry All.
        await tester.tap(find.text('Downloading'));
        await tester.pumpAndSettle();
        expect(find.text('Failed (1)'), findsOneWidget);
        expect(find.text('Broken Track'), findsOneWidget);
        expect(find.text('Retry All'), findsOneWidget);

        // Switch to Queue tab (empty state shown cleanly).
        await tester.tap(find.text('Queue'));
        await tester.pumpAndSettle();
        expect(find.text('Queue is empty'), findsOneWidget);
      },
    );

    testWidgets(
      'multi-select deletion asks for confirmation and removes selected tracks',
      (tester) async {
        final now = DateTime.now();
        await seedCompleted(
          id: '10',
          title: 'Delete Me',
          artist: 'Artist A',
          album: 'Album A',
          downloadedAt: now,
        );

        await tester.pumpWidget(wrap(const DownloadsScreen(standalone: true)));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Select multiple'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select All'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.text('Remove 1 download?'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pumpAndSettle();

        expect(await repo.getAllDownloads(), isEmpty);
        expect(find.text('No downloads yet'), findsOneWidget);
      },
    );

    testWidgets(
      'LibraryStorageSettingsScreen displays live downloads management instead of unavailable notice',
      (tester) async {
        await seedCompleted(
          id: 's1',
          title: 'Stored Song',
          artist: 'A',
          album: 'B',
          downloadedAt: DateTime.now(),
          bytes: 2048,
        );

        await tester.pumpWidget(wrap(const LibraryStorageSettingsScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Offline Downloads Unavailable'), findsNothing);
        expect(find.text('Manage Downloads'), findsOneWidget);
        expect(find.text('1 song • 2.0 KB used'), findsOneWidget);
        expect(find.text('Clear Temporary Download Files'), findsOneWidget);
        expect(find.text('Clear Completed Downloads'), findsOneWidget);
      },
    );

    testWidgets(
      'LiveLyricsView offline syncs on seek/pause/resume and renders instrumental state',
      (tester) async {
        final fakeFacade = FakeAudioPlayerFacade();
        const syncedTrack = UiTrack(
          id: 'remote:audius:s1',
          title: 'Synced',
          artist: 'Artist',
          album: 'Album',
          duration: Duration(seconds: 60),
          audioFormat: 'MP3',
          providerId: 'audius',
          externalId: 's1',
          sourceRef: RemoteMediaSource(providerId: 'audius', externalId: 's1'),
        );
        const instTrack = UiTrack(
          id: 'remote:audius:i1',
          title: 'Inst',
          artist: 'Artist',
          album: 'Album',
          duration: Duration(seconds: 60),
          audioFormat: 'MP3',
          providerId: 'audius',
          externalId: 'i1',
          sourceRef: RemoteMediaSource(providerId: 'audius', externalId: 'i1'),
        );

        final syncedData = TrackLyricsData(
          trackId: syncedTrack.canonicalId,
          syncedLyrics:
              '[00:00.00] Line One\n[00:10.00] Line Two\n[00:20.00] Line Three',
          status: LyricsAvailabilityStatus.synced,
          updatedAt: DateTime(2026),
        );
        final instData = TrackLyricsData(
          trackId: instTrack.canonicalId,
          isInstrumental: true,
          status: LyricsAvailabilityStatus.instrumental,
          updatedAt: DateTime(2026),
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            downloadRepositoryProvider.overrideWithValue(repo),
            trackLyricsProvider(
              syncedTrack.canonicalId,
            ).overrideWith((_) async => syncedData),
            trackLyricsProvider(
              instTrack.canonicalId,
            ).overrideWith((_) async => instData),
          ],
        );
        addTearDown(container.dispose);

        await container.read(playerProvider.notifier).playTrack(syncedTrack);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(
                body: LiveLyricsView(track: syncedTrack, isInline: true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Line One'), findsOneWidget);

        await container
            .read(playerProvider.notifier)
            .seekTo(const Duration(seconds: 22));
        await tester.pumpAndSettle();
        expect(find.text('Line Three'), findsOneWidget);

        await fakeFacade.pause();
        await tester.pumpAndSettle();
        expect(find.text('Line Three'), findsOneWidget);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const Scaffold(
                body: LiveLyricsView(track: instTrack, isInline: true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Instrumental track'), findsOneWidget);
      },
    );
    testWidgets(
      'Home cloud-download icon opens Downloads Hub and Queue tab renders pending tracks',
      (tester) async {
        final now = DateTime.now();
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:q1',
            providerId: 'audius',
            externalId: 'q1',
            title: 'Queued Track One',
            artist: 'Queue Artist',
            album: 'Queue Album',
            duration: const Duration(minutes: 3),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.queued,
            createdAt: now,
            updatedAt: now,
          ),
        );

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
            GoRoute(
              path: '/downloads',
              builder: (_, _) => const DownloadsScreen(
                standalone: true,
                initialTab: DownloadsHubTab.queue,
              ),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downloadRepositoryProvider.overrideWithValue(repo),
              downloadStorageServiceProvider.overrideWithValue(storage),
              audioPlayerFacadeProvider.overrideWithValue(
                FakeAudioPlayerFacade(),
              ),
              connectivityServiceProvider.overrideWithValue(
                ConnectivityService(),
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final downloadsIcon = find.byKey(const Key('home_downloads_button'));
        expect(downloadsIcon, findsOneWidget);
        expect(find.byIcon(Icons.cloud_download_outlined), findsOneWidget);

        await tester.tap(downloadsIcon);
        await tester.pumpAndSettle();

        expect(find.text('Pending Queue (1)'), findsOneWidget);
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('Queued Track One'), findsOneWidget);
      },
    );
  });
}
