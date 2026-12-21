import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/core/services/artwork_cache_service.dart';
import 'package:sonora/features/downloads/data/download_engine.dart';
import 'package:sonora/features/downloads/data/download_repository.dart';
import 'package:sonora/features/downloads/data/download_storage_service.dart';
import 'package:sonora/features/downloads/domain/download_models.dart';
import 'package:sonora/features/downloads/domain/provider_download_adapter.dart';
import 'package:sonora/features/metadata/data/datasources/lrclib_client.dart';
import 'package:sonora/features/metadata/data/repositories/metadata_repository.dart';
import 'package:sonora/features/player/domain/media_source_ref.dart';
import 'package:sonora/features/player/domain/ui_track.dart';

UiTrack _track(String id, {String providerId = 'audius', String? artworkUrl}) =>
    UiTrack(
      id: 'remote:$providerId:$id',
      title: 'Song $id',
      artist: 'Artist $id',
      album: 'Album $id',
      duration: const Duration(minutes: 3),
      audioFormat: 'STREAM',
      artworkUrl: artworkUrl,
      providerId: providerId,
      externalId: id,
      sourceRef: RemoteMediaSource(providerId: providerId, externalId: id),
    );

class _FakeAdapter implements ProviderDownloadAdapter {
  _FakeAdapter({required this.onResolve});

  final Future<ResolvedDownloadSource> Function(UiTrack, bool forceRefresh)
  onResolve;

  @override
  String get providerId => 'audius';

  @override
  String get displayName => 'Fake';

  @override
  List<String> get supportedFormats => const ['MP3'];

  @override
  DownloadEligibility checkEligibility(UiTrack track) =>
      DownloadEligibility.eligible(
        providerId: providerId,
        supportedFormats: supportedFormats,
      );

  @override
  Future<ResolvedDownloadSource> resolveDownloadSource(
    UiTrack track, {
    bool forceRefresh = false,
  }) => onResolve(track, forceRefresh);
}

void main() {
  group('DownloadEngine', () {
    late Directory tempDir;
    late AppDatabase db;
    late DownloadStorageService storage;
    late DownloadRepository repo;
    late ArtworkCacheService artCache;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sonora_dl_engine_');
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

    MetadataRepository makeMetadataRepo(http.Client client) {
      return MetadataRepository(
        database: db,
        artworkCacheService: artCache,
        lrclibClient: LrclibClient(httpClient: client),
      );
    }

    test(
      'completes download atomically, caches artwork, and persists synced lyrics',
      () async {
        final audioBytes = Uint8List.fromList(
          List.generate(2048, (i) => i % 256),
        );
        final artBytes = Uint8List.fromList([
          0xFF,
          0xD8,
          0xFF,
          0xE0,
          1,
          2,
          3,
          4,
        ]);
        var lrclibCalls = 0;

        final client = MockClient((req) async {
          if (req.url.host == 'audio.test') {
            return http.Response.bytes(
              audioBytes,
              200,
              headers: {
                'content-type': 'audio/mpeg',
                'content-length': '${audioBytes.length}',
              },
            );
          }
          if (req.url.host == 'art.test') {
            return http.Response.bytes(artBytes, 200);
          }
          if (req.url.host == 'lrclib.net') {
            lrclibCalls++;
            return http.Response(
              jsonEncode({
                'id': 42,
                'trackName': 'Song a1',
                'artistName': 'Artist a1',
                'albumName': 'Album a1',
                'duration': 180.0,
                'instrumental': false,
                'syncedLyrics': '[00:01.00] First line\n[00:05.50] Second line',
                'plainLyrics': 'First line\nSecond line',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('', 404);
        });

        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (_, _) async => ResolvedDownloadSource(
                  uri: Uri.parse('https://audio.test/track.mp3'),
                  fileExtension: 'mp3',
                  audioFormat: 'MP3',
                  expectedBytes: audioBytes.length,
                  providerId: 'audius',
                ),
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: makeMetadataRepo(client),
          artworkCacheService: artCache,
          httpClient: client,
        );
        addTearDown(engine.dispose);

        final track = _track('a1', artworkUrl: 'https://art.test/cover.jpg');
        await engine.enqueueDownload(track);
        await engine.waitForIdle();

        final saved = await repo.getVerifiedDownload(track.canonicalId);
        expect(saved, isNotNull);
        expect(saved!.status, DownloadStatus.completed);
        expect(saved.fileSizeBytes, audioBytes.length);
        expect(await File(saved.localFilePath!).readAsBytes(), audioBytes);
        expect(saved.artworkPath, isNotNull);
        expect(await File(saved.artworkPath!).exists(), isTrue);

        final lyrics = await db.getLyricsForTrack(track.canonicalId);
        expect(lyrics, isNotNull);
        expect(
          lyrics!.syncedLyrics,
          '[00:01.00] First line\n[00:05.50] Second line',
        );
        expect(lyrics.lyricsStatus, 'synced');
        expect(lyrics.lrclibId, 42);
        expect(lrclibCalls, 1);

        // Duplicate enqueue does not re-download or re-query LRCLIB.
        await engine.enqueueDownload(track);
        await engine.waitForIdle();
        expect(lrclibCalls, 1);
      },
    );

    test(
      'handles HTTP Range resume (206 Partial Content) from existing .part file',
      () async {
        final fullData = Uint8List.fromList(
          List.generate(1000, (i) => i % 251),
        );
        final partPath = await storage.tempPartPathFor(
          canonicalId: 'remote:audius:r1',
          extension: 'mp3',
        );
        await File(partPath).writeAsBytes(fullData.sublist(0, 400));

        String? receivedRange;
        final client = MockClient((req) async {
          if (req.url.host == 'audio.test') {
            receivedRange = req.headers['range'] ?? req.headers['Range'];
            expect(receivedRange, 'bytes=400-');
            return http.Response.bytes(
              fullData.sublist(400),
              206,
              headers: {
                'content-type': 'audio/mpeg',
                'content-range': 'bytes 400-999/1000',
                'content-length': '600',
              },
            );
          }
          return http.Response('[]', 200);
        });

        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (_, _) async => ResolvedDownloadSource(
                  uri: Uri.parse('https://audio.test/r1.mp3'),
                  fileExtension: 'mp3',
                  audioFormat: 'MP3',
                  expectedBytes: 1000,
                  providerId: 'audius',
                ),
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: makeMetadataRepo(client),
          artworkCacheService: artCache,
          httpClient: client,
        );
        addTearDown(engine.dispose);

        await engine.enqueueDownload(_track('r1'));
        await engine.waitForIdle();

        final saved = await repo.getVerifiedDownload('remote:audius:r1');
        expect(saved, isNotNull);
        expect(await File(saved!.localFilePath!).readAsBytes(), fullData);
      },
    );

    test(
      'restarts cleanly when server ignores Range header and returns 200 OK',
      () async {
        final fullData = Uint8List.fromList(
          List.generate(500, (i) => (i + 3) % 256),
        );
        final partPath = await storage.tempPartPathFor(
          canonicalId: 'remote:audius:norange',
          extension: 'mp3',
        );
        await File(partPath).writeAsBytes(List.filled(200, 0xAA));

        final client = MockClient((req) async {
          if (req.url.host == 'audio.test') {
            return http.Response.bytes(
              fullData,
              200,
              headers: {
                'content-type': 'audio/mpeg',
                'content-length': '${fullData.length}',
              },
            );
          }
          return http.Response('[]', 200);
        });

        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (_, _) async => ResolvedDownloadSource(
                  uri: Uri.parse('https://audio.test/nr.mp3'),
                  fileExtension: 'mp3',
                  audioFormat: 'MP3',
                  expectedBytes: fullData.length,
                  providerId: 'audius',
                ),
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: makeMetadataRepo(client),
          artworkCacheService: artCache,
          httpClient: client,
        );
        addTearDown(engine.dispose);

        await engine.enqueueDownload(_track('norange'));
        await engine.waitForIdle();

        final saved = await repo.getVerifiedDownload('remote:audius:norange');
        expect(saved, isNotNull);
        expect(await File(saved!.localFilePath!).readAsBytes(), fullData);
      },
    );

    test(
      'recovers from expired 403 URL by re-resolving with forceRefresh',
      () async {
        final audioBytes = Uint8List.fromList(List.filled(300, 42));
        var resolveCount = 0;
        var sawForceRefresh = false;

        final client = MockClient((req) async {
          if (req.url.path == '/expired.mp3') {
            return http.Response('expired', 403);
          }
          if (req.url.path == '/fresh.mp3') {
            return http.Response.bytes(
              audioBytes,
              200,
              headers: {'content-type': 'audio/mpeg', 'content-length': '300'},
            );
          }
          return http.Response('[]', 200);
        });

        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (_, forceRefresh) async {
                  resolveCount++;
                  if (forceRefresh) sawForceRefresh = true;
                  return ResolvedDownloadSource(
                    uri: Uri.parse(
                      forceRefresh
                          ? 'https://audio.test/fresh.mp3'
                          : 'https://audio.test/expired.mp3',
                    ),
                    fileExtension: 'mp3',
                    audioFormat: 'MP3',
                    expectedBytes: 300,
                    providerId: 'audius',
                  );
                },
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: makeMetadataRepo(client),
          artworkCacheService: artCache,
          httpClient: client,
        );
        addTearDown(engine.dispose);

        await engine.enqueueDownload(_track('exp1'));
        await engine.waitForIdle();

        expect(resolveCount, 2);
        expect(sawForceRefresh, isTrue);
        final saved = await repo.getVerifiedDownload('remote:audius:exp1');
        expect(saved, isNotNull);
      },
    );

    test(
      'rejects truncated file and never marks incomplete download complete',
      () async {
        final client = MockClient((req) async {
          if (req.url.host == 'audio.test') {
            return http.Response.bytes(
              Uint8List.fromList([1, 2, 3, 4]),
              200,
              headers: {'content-type': 'audio/mpeg', 'content-length': '100'},
            );
          }
          return http.Response('[]', 200);
        });

        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (_, _) async => ResolvedDownloadSource(
                  uri: Uri.parse('https://audio.test/bad.mp3'),
                  fileExtension: 'mp3',
                  audioFormat: 'MP3',
                  expectedBytes: 100,
                  providerId: 'audius',
                ),
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: makeMetadataRepo(client),
          artworkCacheService: artCache,
          httpClient: client,
        );
        addTearDown(engine.dispose);

        await engine.enqueueDownload(_track('bad1'));
        await engine.waitForIdle();

        expect(await repo.getVerifiedDownload('remote:audius:bad1'), isNull);
        final rec = await repo.getDownload('remote:audius:bad1');
        expect(rec, isNotNull);
        expect(rec!.status, DownloadStatus.failed);
        expect(rec.errorMessage, contains('integrity check failed'));
      },
    );

    test(
      'runs concurrent downloads safely without duplicate transfers',
      () async {
        final audioBytes = Uint8List.fromList(List.filled(256, 5));
        var downloadRequests = 0;

        final client = MockClient((req) async {
          if (req.url.host == 'audio.test') {
            downloadRequests++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return http.Response.bytes(
              audioBytes,
              200,
              headers: {'content-type': 'audio/mpeg', 'content-length': '256'},
            );
          }
          return http.Response('[]', 200);
        });

        final engine = DownloadEngine(
          adapterRegistry: DownloadAdapterRegistry(
            adapters: [
              _FakeAdapter(
                onResolve: (track, _) async => ResolvedDownloadSource(
                  uri: Uri.parse('https://audio.test/${track.externalId}.mp3'),
                  fileExtension: 'mp3',
                  audioFormat: 'MP3',
                  expectedBytes: 256,
                  providerId: 'audius',
                ),
              ),
            ],
          ),
          repository: repo,
          storageService: storage,
          metadataRepository: makeMetadataRepo(client),
          artworkCacheService: artCache,
          httpClient: client,
          maxConcurrentDownloads: 2,
        );
        addTearDown(engine.dispose);

        final t1 = _track('c1');
        final t2 = _track('c2');
        final t3 = _track('c3');

        await Future.wait([
          engine.enqueueDownload(t1),
          engine.enqueueDownload(t1), // duplicate
          engine.enqueueDownload(t2),
          engine.enqueueDownload(t3),
        ]);
        await engine.waitForIdle();

        expect(downloadRequests, 3);
        expect(await repo.getVerifiedDownload(t1.canonicalId), isNotNull);
        expect(await repo.getVerifiedDownload(t2.canonicalId), isNotNull);
        expect(await repo.getVerifiedDownload(t3.canonicalId), isNotNull);
      },
    );
  });
}
