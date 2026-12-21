import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/core/services/artwork_cache_service.dart';
import 'package:sonora/features/collection/data/online_collection_service.dart';
import 'package:sonora/features/downloads/data/download_repository.dart';
import 'package:sonora/features/downloads/data/download_storage_service.dart';
import 'package:sonora/features/downloads/domain/download_models.dart';
import 'package:sonora/features/downloads/presentation/download_providers.dart';
import 'package:sonora/features/metadata/data/datasources/lrclib_client.dart';
import 'package:sonora/features/metadata/data/repositories/metadata_repository.dart';
import 'package:sonora/features/metadata/domain/models/lyrics_model.dart';
import 'package:sonora/features/player/data/fake_audio_player_facade.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/stream_url_resolver.dart';
import 'package:sonora/features/player/domain/ui_track.dart';
import 'package:sonora/features/player/presentation/player_state.dart';

class _CountingResolver implements StreamUrlResolver {
  _CountingResolver({this.shouldFail = false});

  final bool shouldFail;
  int calls = 0;

  @override
  String get providerId => 'audius';

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) async {
    calls++;
    if (shouldFail) {
      throw const StreamResolutionException(
        'Offline: airplane mode enabled.',
        isNetworkError: true,
        providerId: 'audius',
      );
    }
    return ResolvedStream(
      uri: Uri.parse('https://stream.example.com/${source.externalId}.mp3'),
      providerId: providerId,
    );
  }
}

void main() {
  group('Offline Lyrics Persistence & Caching', () {
    test(
      'caches synced, plain, instrumental, and not_found without repeat calls',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final tempDir = await Directory.systemTemp.createTemp('sonora_lyr_');
        addTearDown(() async => tempDir.delete(recursive: true));

        var calls = 0;
        final client = MockClient((req) async {
          calls++;
          final title = req.url.queryParameters['track_name'] ?? '';
          if (title == 'Instrumental Track') {
            return http.Response(
              jsonEncode({
                'id': 11,
                'trackName': 'Instrumental Track',
                'artistName': 'Composer',
                'duration': 200.0,
                'instrumental': true,
              }),
              200,
            );
          }
          if (title == 'Plain Track') {
            return http.Response(
              jsonEncode({
                'id': 12,
                'trackName': 'Plain Track',
                'artistName': 'Singer',
                'duration': 180.0,
                'instrumental': false,
                'plainLyrics': 'Plain line one\nPlain line two',
              }),
              200,
            );
          }
          if (title == 'Missing Track') {
            if (req.url.path.endsWith('/get')) {
              return http.Response('', 404);
            }
            return http.Response('[]', 200);
          }
          return http.Response(
            jsonEncode({
              'id': 10,
              'trackName': 'Synced Track',
              'artistName': 'Artist',
              'duration': 180.0,
              'instrumental': false,
              'syncedLyrics': '[00:00.00] Zero\n[00:10.00] Ten',
              'plainLyrics': 'Zero\nTen',
            }),
            200,
          );
        });

        final repo = MetadataRepository(
          database: db,
          artworkCacheService: ArtworkCacheService(customCacheDir: tempDir),
          lrclibClient: LrclibClient(httpClient: client),
        );

        final synced = await repo.fetchAndCacheLyricsForOffline(
          trackId: 't_synced',
          title: 'Synced Track',
          artist: 'Artist',
          duration: const Duration(seconds: 180),
        );
        expect(synced?.effectiveStatus, LyricsAvailabilityStatus.synced);
        final callsAfterSynced = calls;
        await repo.fetchAndCacheLyricsForOffline(
          trackId: 't_synced',
          title: 'Synced Track',
          artist: 'Artist',
        );
        expect(calls, callsAfterSynced);

        final inst = await repo.fetchAndCacheLyricsForOffline(
          trackId: 't_inst',
          title: 'Instrumental Track',
          artist: 'Composer',
          duration: const Duration(seconds: 200),
        );
        expect(inst?.isInstrumental, isTrue);
        expect(inst?.effectiveStatus, LyricsAvailabilityStatus.instrumental);

        final plain = await repo.fetchAndCacheLyricsForOffline(
          trackId: 't_plain',
          title: 'Plain Track',
          artist: 'Singer',
          duration: const Duration(seconds: 180),
        );
        expect(plain?.effectiveStatus, LyricsAvailabilityStatus.plain);
        expect(plain?.hasPlain, isTrue);

        final missing = await repo.fetchAndCacheLyricsForOffline(
          trackId: 't_missing',
          title: 'Missing Track',
          artist: 'Nobody',
        );
        expect(missing?.isNotFound, isTrue);
        final callsAfterMissing = calls;
        await repo.fetchAndCacheLyricsForOffline(
          trackId: 't_missing',
          title: 'Missing Track',
          artist: 'Nobody',
        );
        expect(calls, callsAfterMissing);
      },
    );
  });

  group('Seamless Offline Player Integration', () {
    setUp(OnlineCollectionService.resetForTesting);

    test(
      'prioritizes verified local download in airplane mode and falls back online',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'sonora_offplay_',
        );
        addTearDown(() async => tempDir.delete(recursive: true));
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final storage = DownloadStorageService(
          customRootDir: Directory(p.join(tempDir.path, 'downloads')),
        );
        final repo = DownloadRepository(database: db, storageService: storage);
        final fakeFacade = FakeAudioPlayerFacade();
        final resolver = _CountingResolver(shouldFail: false);

        final localFilePath = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:dl1',
          extension: 'mp3',
        );
        await File(localFilePath).writeAsBytes(List.filled(512, 9));

        final localArt = File(p.join(tempDir.path, 'art.jpg'));
        await localArt.writeAsBytes([1, 2, 3, 4]);

        final now = DateTime.now();
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:dl1',
            providerId: 'audius',
            externalId: 'dl1',
            title: 'Offline Ready',
            artist: 'Artist',
            album: 'Album',
            duration: const Duration(minutes: 3),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.completed,
            localFilePath: localFilePath,
            artworkPath: localArt.path,
            fileSizeBytes: 512,
            createdAt: now,
            updatedAt: now,
            downloadedAt: now,
          ),
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            downloadRepositoryProvider.overrideWithValue(repo),
            streamResolverRegistryProvider.overrideWithValue(
              StreamResolverRegistry(resolvers: [resolver]),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(downloadsProvider.notifier).reconcile();

        const downloadedTrack = UiTrack(
          id: 'remote:audius:dl1',
          title: 'Offline Ready',
          artist: 'Artist',
          album: 'Album',
          duration: Duration(minutes: 3),
          audioFormat: 'STREAM',
          providerId: 'audius',
          externalId: 'dl1',
          sourceRef: RemoteMediaSource(providerId: 'audius', externalId: 'dl1'),
        );
        const onlineOnlyTrack = UiTrack(
          id: 'remote:audius:online2',
          title: 'Online Only',
          artist: 'Artist',
          album: 'Album',
          duration: Duration(minutes: 3),
          audioFormat: 'STREAM',
          providerId: 'audius',
          externalId: 'online2',
          sourceRef: RemoteMediaSource(
            providerId: 'audius',
            externalId: 'online2',
          ),
        );

        await container
            .read(playerProvider.notifier)
            .playTrack(
              downloadedTrack,
              queue: [downloadedTrack, onlineOnlyTrack],
            );

        expect(resolver.calls, 0);
        expect(fakeFacade.lastLoadedSource, localFilePath);
        expect(fakeFacade.lastLoadedIsUri, isFalse);
        expect(
          container.read(playerProvider).track?.artworkPath,
          localArt.path,
        );
        expect(container.read(playerProvider).isPlaying, isTrue);

        await container.read(playerProvider.notifier).nextTrack();
        expect(resolver.calls, 1);
        expect(fakeFacade.lastLoadedIsUri, isTrue);
        expect(
          fakeFacade.lastLoadedSource,
          'https://stream.example.com/online2.mp3',
        );
      },
    );

    test(
      'missing local file triggers reconciliation and falls back cleanly',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'sonora_missing_',
        );
        addTearDown(() async => tempDir.delete(recursive: true));
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final storage = DownloadStorageService(
          customRootDir: Directory(p.join(tempDir.path, 'downloads')),
        );
        final repo = DownloadRepository(database: db, storageService: storage);
        final fakeFacade = FakeAudioPlayerFacade();
        final resolver = _CountingResolver(shouldFail: false);

        final missingPath = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:gone',
          extension: 'mp3',
        );
        final now = DateTime.now();
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:gone',
            providerId: 'audius',
            externalId: 'gone',
            title: 'Gone',
            artist: 'A',
            album: 'B',
            duration: const Duration(minutes: 2),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.completed,
            localFilePath: missingPath,
            fileSizeBytes: 512,
            createdAt: now,
            updatedAt: now,
            downloadedAt: now,
          ),
        );

        final container = ProviderContainer(
          overrides: [
            audioPlayerFacadeProvider.overrideWithValue(fakeFacade),
            downloadRepositoryProvider.overrideWithValue(repo),
            streamResolverRegistryProvider.overrideWithValue(
              StreamResolverRegistry(resolvers: [resolver]),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(downloadsProvider.notifier).reconcile();

        const track = UiTrack(
          id: 'remote:audius:gone',
          title: 'Gone',
          artist: 'A',
          album: 'B',
          duration: Duration(minutes: 2),
          audioFormat: 'STREAM',
          providerId: 'audius',
          externalId: 'gone',
          sourceRef: RemoteMediaSource(
            providerId: 'audius',
            externalId: 'gone',
          ),
        );

        await container.read(playerProvider.notifier).playTrack(track);
        expect(resolver.calls, 1);
        final rec = await repo.getDownload(track.canonicalId);
        expect(rec!.status, DownloadStatus.failed);
      },
    );
  });
}
