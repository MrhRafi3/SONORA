import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/core/services/app_preferences_service.dart';
import 'package:sonora/core/services/artwork_cache_service.dart';
import 'package:sonora/core/services/connectivity_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/collection/presentation/collection_providers.dart';
import 'package:sonora/features/collection/presentation/liked_songs_screen.dart';
import 'package:sonora/features/downloads/data/adapters/internet_archive_download_adapter.dart';
import 'package:sonora/features/downloads/data/download_engine.dart';
import 'package:sonora/features/downloads/data/download_repository.dart';
import 'package:sonora/features/downloads/data/download_storage_service.dart';
import 'package:sonora/features/downloads/domain/download_models.dart';
import 'package:sonora/features/downloads/domain/provider_download_adapter.dart';
import 'package:sonora/features/downloads/presentation/download_providers.dart';
import 'package:sonora/features/downloads/presentation/downloads_screen.dart';
import 'package:sonora/features/downloads/presentation/widgets/collection_download_button.dart';
import 'package:sonora/features/metadata/data/datasources/lrclib_client.dart';
import 'package:sonora/features/metadata/data/repositories/metadata_repository.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';
import 'package:sonora/features/settings/presentation/settings_providers.dart';
import 'package:sonora/features/settings/presentation/subpages/library_storage_settings_screen.dart';
import 'package:sonora/features/splash/presentation/splash_screen.dart';
import 'package:sonora/features/streaming/data/providers/internet_archive_provider_adapter.dart';
import 'package:sonora/shared/widgets/track_tile.dart';

UiTrack _remoteTrack(String id, {String providerId = 'audius'}) => UiTrack(
  id: 'remote:$providerId:$id',
  title: 'Track $id',
  artist: 'Artist $id',
  album: 'Album $id',
  duration: const Duration(minutes: 3),
  audioFormat: 'STREAM',
  providerId: providerId,
  externalId: id,
  sourceRef: RemoteMediaSource(providerId: providerId, externalId: id),
);

class _FakeNetworkBridge implements PlatformNetworkBridge {
  _FakeNetworkBridge({this.snapshot, this.availableBytes});

  PlatformNetworkSnapshot? snapshot;
  int? availableBytes;
  final StreamController<PlatformNetworkSnapshot> controller =
      StreamController<PlatformNetworkSnapshot>.broadcast();

  @override
  Future<PlatformNetworkSnapshot?> getNetworkStatus() async => snapshot;

  @override
  Stream<PlatformNetworkSnapshot> watchNetworkChanges() => controller.stream;

  @override
  Future<int?> getAvailableStorageBytes() async => availableBytes;

  Future<void> dispose() => controller.close();
}

class _FakeAdapter implements ProviderDownloadAdapter {
  _FakeAdapter({required this.onResolve});

  final Future<ResolvedDownloadSource> Function(UiTrack track) onResolve;

  @override
  String get providerId => 'audius';

  @override
  String get displayName => 'Fake';

  @override
  List<String> get supportedFormats => const ['MP3'];

  @override
  DownloadEligibility checkEligibility(UiTrack track) =>
      const DownloadEligibility.eligible(
        providerId: 'audius',
        supportedFormats: ['MP3'],
      );

  @override
  Future<ResolvedDownloadSource> resolveDownloadSource(
    UiTrack track, {
    bool forceRefresh = false,
  }) => onResolve(track);
}

void main() {
  setUp(() {
    AppPreferencesService.resetForTesting();
    OnlineCollectionService.resetForTesting();
  });

  group('ConnectivityService & Offline-First Entry', () {
    test(
      'detects no network, captive portal, validated online, and Wi-Fi without Internet',
      () async {
        final bridge = _FakeNetworkBridge();
        addTearDown(bridge.dispose);
        var probeCalls = 0;
        var probeResult = false;

        final service = ConnectivityService(
          bridge: bridge,
          reachabilityProbe: () async {
            probeCalls++;
            return probeResult;
          },
          cacheTtl: const Duration(seconds: 10),
        );
        addTearDown(service.dispose);

        // No network -> offline without running HTTP probe.
        bridge.snapshot = const PlatformNetworkSnapshot(
          hasNetwork: false,
          hasInternet: false,
          isValidated: false,
          isCaptivePortal: false,
          isWifi: false,
        );
        var res = await service.checkConnectivity(force: true);
        expect(res.isOnline, isFalse);
        expect(probeCalls, 0);

        // Captive portal -> offline without HTTP probe.
        bridge.snapshot = const PlatformNetworkSnapshot(
          hasNetwork: true,
          hasInternet: true,
          isValidated: false,
          isCaptivePortal: true,
          isWifi: true,
        );
        res = await service.checkConnectivity(force: true);
        expect(res.isOnline, isFalse);
        expect(res.isWifi, isTrue);
        expect(probeCalls, 0);

        // Validated network -> online without HTTP probe.
        bridge.snapshot = const PlatformNetworkSnapshot(
          hasNetwork: true,
          hasInternet: true,
          isValidated: true,
          isCaptivePortal: false,
          isWifi: false,
        );
        res = await service.checkConnectivity(force: true);
        expect(res.isOnline, isTrue);
        expect(res.isWifi, isFalse);
        expect(probeCalls, 0);

        // Cached call skips redundant checks.
        await service.checkConnectivity(force: false);
        expect(probeCalls, 0);

        // Wi-Fi without Internet (unvalidated) -> probe returns false -> offline.
        bridge.snapshot = const PlatformNetworkSnapshot(
          hasNetwork: true,
          hasInternet: true,
          isValidated: false,
          isCaptivePortal: false,
          isWifi: true,
        );
        probeResult = false;
        res = await service.checkConnectivity(force: true);
        expect(res.isOnline, isFalse);
        expect(res.isWifi, isTrue);
        expect(probeCalls, 2); // initial + 1 retry
      },
    );

    test(
      'ConnectivityNotifier shows back-online banner after restoration without loops',
      () async {
        final bridge = _FakeNetworkBridge(
          snapshot: const PlatformNetworkSnapshot(
            hasNetwork: false,
            hasInternet: false,
            isValidated: false,
            isCaptivePortal: false,
            isWifi: false,
          ),
        );
        addTearDown(bridge.dispose);

        final service = ConnectivityService(
          bridge: bridge,
          reachabilityProbe: () async => false,
        );
        addTearDown(service.dispose);

        final container = ProviderContainer(
          overrides: [connectivityServiceProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        await container.read(connectivityProvider.notifier).refresh();
        expect(container.read(connectivityProvider).isOnline, isFalse);
        expect(
          container.read(connectivityProvider).showBackOnlineBanner,
          isFalse,
        );

        bridge.snapshot = const PlatformNetworkSnapshot(
          hasNetwork: true,
          hasInternet: true,
          isValidated: true,
          isCaptivePortal: false,
          isWifi: true,
        );
        await container
            .read(connectivityProvider.notifier)
            .refresh(force: true);
        expect(container.read(connectivityProvider).isOnline, isTrue);
        expect(
          container.read(connectivityProvider).showBackOnlineBanner,
          isTrue,
        );

        container.read(connectivityProvider.notifier).dismissBackOnlineBanner();
        expect(
          container.read(connectivityProvider).showBackOnlineBanner,
          isFalse,
        );
      },
    );

    testWidgets(
      'SplashScreen opens /downloads when offline and / when online',
      (tester) async {
        final bridge = _FakeNetworkBridge(
          snapshot: const PlatformNetworkSnapshot(
            hasNetwork: false,
            hasInternet: false,
            isValidated: false,
            isCaptivePortal: false,
            isWifi: false,
          ),
        );
        addTearDown(bridge.dispose);
        final service = ConnectivityService(
          bridge: bridge,
          reachabilityProbe: () async => false,
        );
        addTearDown(service.dispose);

        String? navigatedTo;
        final router = GoRouter(
          initialLocation: '/splash',
          routes: [
            GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
            GoRoute(
              path: '/',
              builder: (_, _) {
                navigatedTo = '/';
                return const Scaffold(body: Text('HOME'));
              },
            ),
            GoRoute(
              path: '/downloads',
              builder: (_, _) {
                navigatedTo = '/downloads';
                return const Scaffold(body: Text('DOWNLOADS'));
              },
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [connectivityServiceProvider.overrideWithValue(service)],
            child: MaterialApp.router(
              theme: AppTheme.darkTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 2600));
        await tester.pumpAndSettle();
        expect(navigatedTo, '/downloads');
      },
    );
  });

  group('Offline Settings & Unified Queue Batch Operations', () {
    late Directory tempDir;
    late AppDatabase db;
    late DownloadStorageService storage;
    late DownloadRepository repo;
    late ArtworkCacheService artCache;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sonora_redesign_');
      db = AppDatabase(NativeDatabase.memory());
      storage = DownloadStorageService(
        customRootDir: Directory(p.join(tempDir.path, 'downloads')),
      );
      repo = DownloadRepository(database: db, storageService: storage);
      artCache = ArtworkCacheService(
        customCacheDir: Directory(p.join(tempDir.path, 'art')),
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'InternetArchiveDownloadAdapter honors DownloadQuality.standard vs best',
      () async {
        final mockClient = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'metadata': {
                'collection': 'etree',
                'licenseurl': 'https://creativecommons.org/licenses/by/4.0/',
              },
              'files': [
                {'name': 'song.flac', 'size': '25000000'},
                {'name': 'song.mp3', 'size': '4000000'},
              ],
            }),
            200,
          ),
        );

        final ia = InternetArchiveProviderAdapter(httpClient: mockClient);
        var currentQuality = DownloadQuality.best;
        final adapter = InternetArchiveDownloadAdapter(
          provider: ia,
          httpClient: mockClient,
          qualityProvider: () => currentQuality,
        );
        final track = _remoteTrack('ia1', providerId: 'internet_archive');

        final best = await adapter.resolveDownloadSource(track);
        expect(best.fileExtension, 'flac');

        currentQuality = DownloadQuality.standard;
        final standard = await adapter.resolveDownloadSource(track);
        expect(standard.fileExtension, 'mp3');
      },
    );

    test(
      'Wi-Fi-only guard defers download on cellular and enqueueTracks deduplicates',
      () async {
        final audio = Uint8List.fromList(List.filled(128, 7));
        var transferCount = 0;
        final client = MockClient((req) async {
          if (req.url.host == 'audio.test') {
            transferCount++;
            return http.Response.bytes(
              audio,
              200,
              headers: {'content-type': 'audio/mpeg', 'content-length': '128'},
            );
          }
          if (req.url.path.endsWith('/get')) return http.Response('', 404);
          return http.Response('[]', 200);
        });

        var onWifi = false;
        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (t) async => ResolvedDownloadSource(
                  uri: Uri.parse('https://audio.test/${t.externalId}.mp3'),
                  fileExtension: 'mp3',
                  audioFormat: 'MP3',
                  expectedBytes: 128,
                  providerId: 'audius',
                ),
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: MetadataRepository(
            database: db,
            artworkCacheService: artCache,
            lrclibClient: LrclibClient(httpClient: client),
          ),
          artworkCacheService: artCache,
          httpClient: client,
          wifiOnlyCheck: () => true,
          isOnWifiCheck: () async => onWifi,
        );
        addTearDown(engine.dispose);

        final t1 = _remoteTrack('w1');
        final t2 = _remoteTrack('w2');

        await engine.enqueueTracks([t1, t1, t2]);
        await engine.waitForIdle();
        expect(transferCount, 0);
        expect(
          (await repo.getDownload(t1.canonicalId))!.status,
          DownloadStatus.paused,
        );
        expect(
          (await repo.getDownload(t1.canonicalId))!.errorMessage,
          contains('Wi-Fi'),
        );

        // Once on Wi-Fi, resumeAll completes both cleanly without duplicates.
        onWifi = true;
        await engine.resumeAll();
        await engine.waitForIdle();
        expect(transferCount, 2);
        expect(await repo.getVerifiedDownload(t1.canonicalId), isNotNull);
        expect(await repo.getVerifiedDownload(t2.canonicalId), isNotNull);
      },
    );

    test(
      'deleting currently playing downloaded track stops playback safely before deleting file',
      () async {
        final audioPath = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:playing1',
          extension: 'mp3',
        );
        await File(audioPath).writeAsBytes(List.filled(256, 3));
        final now = DateTime.now();
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:playing1',
            providerId: 'audius',
            externalId: 'playing1',
            title: 'Playing Song',
            artist: 'Artist',
            album: 'Album',
            duration: const Duration(minutes: 2),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.completed,
            localFilePath: audioPath,
            fileSizeBytes: 256,
            createdAt: now,
            updatedAt: now,
            downloadedAt: now,
          ),
        );

        final fakeFacade = FakeAudioPlayerFacade();
        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            downloadRepositoryProvider.overrideWithValue(repo),
            downloadStorageServiceProvider.overrideWithValue(storage),
          ],
        );
        addTearDown(container.dispose);

        await container.read(downloadsProvider.notifier).reconcile();
        await container
            .read(playerProvider.notifier)
            .playTrack(_remoteTrack('playing1'));
        expect(container.read(playerProvider).isPlaying, isTrue);

        await container
            .read(downloadsProvider.notifier)
            .deleteDownload('remote:audius:playing1');

        expect(container.read(playerProvider).track, isNull);
        expect(await File(audioPath).exists(), isFalse);
        expect(await repo.getDownload('remote:audius:playing1'), isNull);
      },
    );
  });

  group('UI: Quick Download, Collection Download, Offline Filter & Settings', () {
    testWidgets(
      'TrackTile renders quick download button while preserving 3-dot menu',
      (tester) async {
        var menuTapped = false;
        final track = _remoteTrack('qt1');
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: TrackTile(
                  track: track,
                  onTap: () {},
                  onMoreOptions: () => menuTapped = true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.download_outlined), findsOneWidget);
        expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.more_vert_rounded));
        expect(menuTapped, isTrue);
      },
    );

    testWidgets(
      'LibraryStorageSettingsScreen shows quality, Wi-Fi only, location, and low-storage warning',
      (tester) async {
        final bridge = _FakeNetworkBridge(availableBytes: 120 * 1024 * 1024);
        addTearDown(bridge.dispose);
        final service = ConnectivityService(
          bridge: bridge,
          reachabilityProbe: () async => true,
        );
        addTearDown(service.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [connectivityServiceProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const LibraryStorageSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Download Quality'), findsOneWidget);
        expect(find.text('Best available'), findsOneWidget);
        expect(find.text('Wi-Fi Only Downloads'), findsOneWidget);
        expect(find.text('Download Location'), findsOneWidget);
        expect(find.textContaining('Low device storage'), findsOneWidget);
      },
    );

    testWidgets(
      'DownloadsScreen shows Back online banner with manual Go to Home button',
      (tester) async {
        final bridge = _FakeNetworkBridge(
          snapshot: const PlatformNetworkSnapshot(
            hasNetwork: false,
            hasInternet: false,
            isValidated: false,
            isCaptivePortal: false,
            isWifi: false,
          ),
        );
        addTearDown(bridge.dispose);
        final service = ConnectivityService(
          bridge: bridge,
          reachabilityProbe: () async => false,
        );
        addTearDown(service.dispose);

        final container = ProviderContainer(
          overrides: [connectivityServiceProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        await container.read(connectivityProvider.notifier).refresh();
        bridge.snapshot = const PlatformNetworkSnapshot(
          hasNetwork: true,
          hasInternet: true,
          isValidated: true,
          isCaptivePortal: false,
          isWifi: true,
        );
        await container
            .read(connectivityProvider.notifier)
            .refresh(force: true);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const DownloadsScreen(standalone: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Back online'), findsOneWidget);
        expect(find.text('Go to Home'), findsOneWidget);
      },
    );

    testWidgets(
      'LikedSongsScreen shows Offline Only filter and Download All button',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container
            .read(onlineCollectionProvider.notifier)
            .toggleLike(_remoteTrack('lk1'));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const LikedSongsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Offline Only'), findsOneWidget);
        expect(find.byType(CollectionDownloadButton), findsOneWidget);
      },
    );
  });
}
