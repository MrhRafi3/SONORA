import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sonora/core/database/app_database.dart';
import 'package:sonora/features/downloads/data/download_repository.dart';
import 'package:sonora/features/downloads/data/download_storage_service.dart';
import 'package:sonora/features/downloads/domain/download_models.dart';

void main() {
  group('Database v2 -> v3 Migration & Storage Integrity', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sonora_dl_db_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('migrates real SQLite schema v2 to v3 preserving existing records', () async {
      final dbFile = File(p.join(tempDir.path, 'legacy_v2.sqlite'));

      // Create a genuine v2 database fixture directly via NativeDatabase.
      final seedDb = AppDatabase(
        NativeDatabase.createInBackground(
          dbFile,
          setup: (raw) {
            raw.execute('PRAGMA user_version = 2;');
            raw.execute('''
              CREATE TABLE tracks (
                id TEXT NOT NULL PRIMARY KEY,
                source_uri TEXT NOT NULL,
                file_path TEXT NOT NULL,
                title TEXT NOT NULL,
                artist TEXT NOT NULL,
                album TEXT NOT NULL,
                album_artist TEXT,
                duration_ms INTEGER NOT NULL,
                file_extension TEXT NOT NULL,
                file_size_bytes INTEGER NOT NULL,
                bitrate_kbps INTEGER,
                sample_rate_hz INTEGER,
                bit_depth INTEGER,
                track_number INTEGER,
                disc_number INTEGER,
                year INTEGER,
                genre TEXT,
                artwork_path TEXT,
                platform_source TEXT NOT NULL DEFAULT 'local',
                date_added INTEGER NOT NULL,
                date_modified INTEGER,
                is_favorite INTEGER NOT NULL DEFAULT 0,
                is_available INTEGER NOT NULL DEFAULT 1
              );
            ''');
            raw.execute('''
              CREATE TABLE playlists (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
            ''');
            raw.execute('''
              CREATE TABLE playlist_tracks (
                playlist_id TEXT NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
                track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
                sort_order INTEGER NOT NULL,
                PRIMARY KEY (playlist_id, track_id)
              );
            ''');
            raw.execute('''
              CREATE TABLE track_lyrics (
                track_id TEXT NOT NULL PRIMARY KEY,
                plain_lyrics TEXT,
                synced_lyrics TEXT,
                source TEXT NOT NULL DEFAULT 'lrclib',
                updated_at INTEGER NOT NULL
              );
            ''');
            raw.execute('''
              CREATE TABLE album_artworks (
                album_key TEXT NOT NULL PRIMARY KEY,
                album TEXT NOT NULL,
                artist TEXT NOT NULL,
                artwork_path TEXT NOT NULL,
                source TEXT NOT NULL DEFAULT 'online',
                date_added INTEGER NOT NULL
              );
            ''');
            final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
            raw.execute(
              "INSERT INTO tracks (id, source_uri, file_path, title, artist, album, duration_ms, file_extension, file_size_bytes, date_added, is_favorite, is_available) "
              "VALUES ('t1', 'file:///a.flac', '/a.flac', 'Legacy Song', 'Legacy Artist', 'Legacy Album', 210000, 'flac', 123456, $now, 1, 1);",
            );
            raw.execute(
              "INSERT INTO playlists (id, name, created_at, updated_at) VALUES ('p1', 'Favorites Mix', $now, $now);",
            );
            raw.execute(
              "INSERT INTO playlist_tracks (playlist_id, track_id, sort_order) VALUES ('p1', 't1', 0);",
            );
            raw.execute(
              "INSERT INTO track_lyrics (track_id, plain_lyrics, synced_lyrics, source, updated_at) "
              "VALUES ('t1', 'Hello world', '[00:01.00] Hello world', 'lrclib', $now);",
            );
            raw.execute(
              "INSERT INTO album_artworks (album_key, album, artist, artwork_path, source, date_added) "
              "VALUES ('legacy__album', 'Legacy Album', 'Legacy Artist', '/art.jpg', 'online', $now);",
            );
          },
        ),
      );
      // Trigger database open & setup() callback before closing.
      // Note: querying via sqlite3 directly avoids running v3 migration on seedDb.
      await seedDb.customSelect('SELECT 1').get();
      await seedDb.close();

      // Re-open with AppDatabase v3 to trigger migration from v2 -> v3.
      final migratedDb = AppDatabase(NativeDatabase(dbFile));
      addTearDown(migratedDb.close);

      final track = await migratedDb.getTrackById('t1');
      expect(track, isNotNull);
      expect(track!.title, 'Legacy Song');
      expect(track.isFavorite, isTrue);

      final plTracks = await migratedDb.getTracksForPlaylist('p1');
      expect(plTracks.length, 1);
      expect(plTracks.first.id, 't1');

      final lyrics = await migratedDb.getLyricsForTrack('t1');
      expect(lyrics, isNotNull);
      expect(lyrics!.syncedLyrics, '[00:01.00] Hello world');
      expect(lyrics.lyricsStatus, 'available');
      expect(lyrics.isInstrumental, isFalse);

      final art = await migratedDb.getArtworkForAlbum('legacy__album');
      expect(art, isNotNull);
      expect(art!.artworkPath, '/art.jpg');

      // New downloaded_tracks table is usable immediately after migration.
      final now = DateTime.now();
      final storage = DownloadStorageService(
        customRootDir: Directory(p.join(tempDir.path, 'downloads')),
      );
      final repo = DownloadRepository(
        database: migratedDb,
        storageService: storage,
      );
      await repo.upsertRecord(
        DownloadedTrackRecord(
          trackId: 'remote:audius:abc',
          providerId: 'audius',
          externalId: 'abc',
          title: 'Migrated Track',
          artist: 'Artist',
          album: 'Album',
          duration: const Duration(minutes: 3),
          audioFormat: 'MP3',
          fileExtension: 'mp3',
          status: DownloadStatus.completed,
          localFilePath: '/tmp/nonexistent.mp3',
          fileSizeBytes: 1024,
          createdAt: now,
          updatedAt: now,
          downloadedAt: now,
        ),
      );
      final fetched = await repo.getDownload('remote:audius:abc');
      expect(fetched, isNotNull);
      expect(fetched!.title, 'Migrated Track');
    });

    test('persists extended TrackLyrics metadata cleanly', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await db.saveLyrics(
        trackId: 'remote:youtube_music:vid1',
        plainLyrics: 'Line 1\nLine 2',
        syncedLyrics: '[00:02.50] Line 1\n[00:06.00] Line 2',
        source: 'lrclib_exact',
        lyricsStatus: 'synced',
        isInstrumental: false,
        lrclibId: 9991,
        trackName: 'Song Title',
        artistName: 'Song Artist',
        albumName: 'Song Album',
        durationSeconds: 185.5,
      );

      final row = await db.getLyricsForTrack('remote:youtube_music:vid1');
      expect(row, isNotNull);
      expect(row!.lyricsStatus, 'synced');
      expect(row.isInstrumental, isFalse);
      expect(row.lrclibId, 9991);
      expect(row.trackName, 'Song Title');
      expect(row.artistName, 'Song Artist');
      expect(row.albumName, 'Song Album');
      expect(row.durationSeconds, 185.5);
    });

    test(
      'path safety prevents escaping downloads root and deleting unrelated files',
      () async {
        final root = Directory(p.join(tempDir.path, 'downloads'));
        final outsideFile = File(p.join(tempDir.path, 'user_important.mp3'));
        await outsideFile.writeAsBytes([1, 2, 3, 4]);

        final storage = DownloadStorageService(customRootDir: root);
        final traversalPath = p.join(root.path, '..', 'user_important.mp3');

        expect(
          await storage.isPathWithinDownloadsDir(outsideFile.path),
          isFalse,
        );
        expect(await storage.isPathWithinDownloadsDir(traversalPath), isFalse);
        expect(await storage.deleteManagedFile(outsideFile.path), isFalse);
        expect(await storage.deleteManagedFile(traversalPath), isFalse);
        expect(await outsideFile.exists(), isTrue);

        final safePath = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:../../evil',
          extension: '../exe',
        );
        expect(await storage.isPathWithinDownloadsDir(safePath), isTrue);
        expect(safePath.endsWith('.m4a'), isTrue);
      },
    );

    test(
      'startup reconciliation recovers paused, marks missing files failed, and cleans orphans',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final root = Directory(p.join(tempDir.path, 'downloads'));
        final storage = DownloadStorageService(customRootDir: root);
        final repo = DownloadRepository(database: db, storageService: storage);

        final now = DateTime.now();

        // 1. Interrupted download WITH non-empty .part file -> becomes paused.
        final part1 = await storage.tempPartPathFor(
          canonicalId: 'remote:audius:paused1',
          extension: 'mp3',
        );
        await File(part1).parent.create(recursive: true);
        await File(part1).writeAsBytes(List.filled(512, 7));
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:paused1',
            providerId: 'audius',
            externalId: 'paused1',
            title: 'Paused Track',
            artist: 'A',
            album: 'B',
            duration: const Duration(minutes: 2),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.downloading,
            tempFilePath: part1,
            createdAt: now,
            updatedAt: now,
          ),
        );

        // 2. Completed download whose file was deleted externally -> becomes failed.
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:missing1',
            providerId: 'audius',
            externalId: 'missing1',
            title: 'Missing Track',
            artist: 'A',
            album: 'B',
            duration: const Duration(minutes: 2),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.completed,
            localFilePath: await storage.finalFilePathFor(
              canonicalId: 'remote:audius:missing1',
              extension: 'mp3',
            ),
            fileSizeBytes: 2048,
            createdAt: now,
            updatedAt: now,
            downloadedAt: now,
          ),
        );

        // 3. Valid completed download -> preserved.
        final validAudio = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:ok1',
          extension: 'mp3',
        );
        await File(validAudio).parent.create(recursive: true);
        await File(validAudio).writeAsBytes(List.filled(1024, 9));
        await repo.upsertRecord(
          DownloadedTrackRecord(
            trackId: 'remote:audius:ok1',
            providerId: 'audius',
            externalId: 'ok1',
            title: 'Valid Track',
            artist: 'A',
            album: 'B',
            duration: const Duration(minutes: 2),
            audioFormat: 'MP3',
            fileExtension: 'mp3',
            status: DownloadStatus.completed,
            localFilePath: validAudio,
            fileSizeBytes: 1024,
            createdAt: now,
            updatedAt: now,
            downloadedAt: now,
          ),
        );

        // 4. Orphaned temp & audio files -> deleted.
        final orphanTmp = File(
          p.join((await storage.getTempDir()).path, 'orphan.part'),
        );
        await orphanTmp.writeAsBytes([1, 2, 3]);
        final orphanAudio = File(
          p.join((await storage.getAudioDir()).path, 'orphan.mp3'),
        );
        await orphanAudio.writeAsBytes([4, 5, 6]);

        final report = await repo.reconcileOnStartup();
        expect(report.recoveredPaused, 1);
        expect(report.markedMissingFiles, 1);
        expect(report.cleanedOrphanTemp, 1);
        expect(report.cleanedOrphanAudio, 1);

        expect(
          (await repo.getDownload('remote:audius:paused1'))!.status,
          DownloadStatus.paused,
        );
        expect(
          (await repo.getDownload('remote:audius:missing1'))!.status,
          DownloadStatus.failed,
        );
        expect(
          (await repo.getDownload('remote:audius:ok1'))!.status,
          DownloadStatus.completed,
        );
        expect(await orphanTmp.exists(), isFalse);
        expect(await orphanAudio.exists(), isFalse);
        expect(await File(validAudio).exists(), isTrue);

        final stats = await repo.computeStats();
        expect(stats.completedCount, 1);
        expect(stats.pausedCount, 1);
        expect(stats.failedCount, 1);
        expect(stats.totalBytes, 1024);
        expect(stats.tempBytes, 512);
      },
    );

    test(
      'multi-select deletion removes records and managed files cleanly',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final root = Directory(p.join(tempDir.path, 'downloads'));
        final storage = DownloadStorageService(customRootDir: root);
        final repo = DownloadRepository(database: db, storageService: storage);
        final now = DateTime.now();

        final f1 = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:1',
          extension: 'mp3',
        );
        final f2 = await storage.finalFilePathFor(
          canonicalId: 'remote:audius:2',
          extension: 'mp3',
        );
        await File(f1).writeAsBytes([1, 2, 3]);
        await File(f2).writeAsBytes([4, 5, 6]);

        for (final item in [
          ('remote:audius:1', '1', f1),
          ('remote:audius:2', '2', f2),
        ]) {
          await repo.upsertRecord(
            DownloadedTrackRecord(
              trackId: item.$1,
              providerId: 'audius',
              externalId: item.$2,
              title: 'Song ${item.$2}',
              artist: 'A',
              album: 'B',
              duration: const Duration(minutes: 2),
              audioFormat: 'MP3',
              fileExtension: 'mp3',
              status: DownloadStatus.completed,
              localFilePath: item.$3,
              fileSizeBytes: 3,
              createdAt: now,
              updatedAt: now,
              downloadedAt: now,
            ),
          );
        }

        await repo.deleteDownloads(['remote:audius:1', 'remote:audius:2']);
        expect(await repo.getAllDownloads(), isEmpty);
        expect(await File(f1).exists(), isFalse);
        expect(await File(f2).exists(), isFalse);
      },
    );
  });
}
