import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import '../utils/platform_env.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Tracks,
    Playlists,
    PlaylistTracks,
    TrackLyrics,
    AlbumArtworks,
    DownloadedTracks,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? _openConnection()) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(trackLyrics);
        await m.createTable(albumArtworks);
      }
      if (from < 3) {
        await m.createTable(downloadedTracks);
        if (from >= 2) {
          await m.addColumn(trackLyrics, trackLyrics.lyricsStatus);
          await m.addColumn(trackLyrics, trackLyrics.isInstrumental);
          await m.addColumn(trackLyrics, trackLyrics.lrclibId);
          await m.addColumn(trackLyrics, trackLyrics.trackName);
          await m.addColumn(trackLyrics, trackLyrics.artistName);
          await m.addColumn(trackLyrics, trackLyrics.albumName);
          await m.addColumn(trackLyrics, trackLyrics.durationSeconds);
        }
      }
    },
  );

  static QueryExecutor _openConnection() {
    if (isFlutterTest) {
      return NativeDatabase.memory();
    }
    return driftDatabase(
      name: 'sonora_db',
      native: isDesktop
          ? const DriftNativeOptions(
              databaseDirectory: getApplicationSupportDirectory,
            )
          : null,
    );
  }

  // --- Track Operations ---

  Stream<List<Track>> watchAllTracks({
    String sortBy = 'title',
    bool ascending = true,
  }) {
    final query = select(tracks)..where((tbl) => tbl.isAvailable.equals(true));

    switch (sortBy) {
      case 'artist':
        query.orderBy([
          (t) => OrderingTerm(
            expression: t.artist.collate(Collate.noCase),
            mode: ascending ? OrderingMode.asc : OrderingMode.desc,
          ),
          (t) => OrderingTerm(
            expression: t.title.collate(Collate.noCase),
            mode: OrderingMode.asc,
          ),
        ]);
      case 'album':
        query.orderBy([
          (t) => OrderingTerm(
            expression: t.album.collate(Collate.noCase),
            mode: ascending ? OrderingMode.asc : OrderingMode.desc,
          ),
          (t) =>
              OrderingTerm(expression: t.trackNumber, mode: OrderingMode.asc),
        ]);
      case 'dateAdded':
        query.orderBy([
          (t) => OrderingTerm(
            expression: t.dateAdded,
            mode: ascending ? OrderingMode.asc : OrderingMode.desc,
          ),
        ]);
      case 'duration':
        query.orderBy([
          (t) => OrderingTerm(
            expression: t.durationMs,
            mode: ascending ? OrderingMode.asc : OrderingMode.desc,
          ),
        ]);
      case 'title':
      default:
        query.orderBy([
          (t) => OrderingTerm(
            expression: t.title.collate(Collate.noCase),
            mode: ascending ? OrderingMode.asc : OrderingMode.desc,
          ),
        ]);
    }

    return query.watch();
  }

  Future<List<Track>> getAllTracks() async {
    return (select(tracks)..where((tbl) => tbl.isAvailable.equals(true))).get();
  }

  Future<Track?> getTrackById(String id) {
    return (select(tracks)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Track?> getTrackBySourceUri(String sourceUri) {
    return (select(
      tracks,
    )..where((t) => t.sourceUri.equals(sourceUri))).getSingleOrNull();
  }

  Future<int> insertTrack(TracksCompanion entry) {
    return into(tracks).insertOnConflictUpdate(entry);
  }

  Future<void> batchInsertTracks(List<TracksCompanion> entries) {
    return batch((batch) {
      batch.insertAllOnConflictUpdate(tracks, entries);
    });
  }

  Future<int> setFavorite(String id, bool isFavorite) {
    return (update(tracks)..where((t) => t.id.equals(id))).write(
      TracksCompanion(isFavorite: Value(isFavorite)),
    );
  }

  Future<List<Track>> searchTracks(String queryTerm) {
    final term = '%$queryTerm%';
    return (select(tracks)
          ..where(
            (t) =>
                t.isAvailable.equals(true) &
                (t.title.like(term) |
                    t.artist.like(term) |
                    t.album.like(term) |
                    t.genre.like(term) |
                    t.fileExtension.like(term)),
          )
          ..orderBy([
            (t) => OrderingTerm(expression: t.title.collate(Collate.noCase)),
          ]))
        .get();
  }

  /// Reconciles scanned tracks for [platformSource] non-destructively:
  /// - Inserts brand-new tracks.
  /// - Updates metadata on existing tracks while preserving `isFavorite`,
  ///   original `dateAdded`, and existing `artworkPath` when scan lacks art.
  /// - Marks previously indexed tracks missing from this scan as `isAvailable = false`.
  Future<({int newlyAddedCount, int updatedCount, int markedUnavailableCount})>
  reconcilePlatformTracks({
    required String platformSource,
    required List<TracksCompanion> scannedEntries,
    bool markMissingUnavailable = true,
  }) async {
    var newlyAddedCount = 0;
    var updatedCount = 0;
    var markedUnavailableCount = 0;

    await transaction(() async {
      final existingRows = await (select(
        tracks,
      )..where((t) => t.platformSource.equals(platformSource))).get();
      final existingById = {for (final row in existingRows) row.id: row};
      final scannedIds = <String>{};

      for (final entry in scannedEntries) {
        final id = entry.id.value;
        scannedIds.add(id);
        final existing = existingById[id];

        if (existing == null) {
          await into(tracks).insertOnConflictUpdate(entry);
          newlyAddedCount++;
        } else {
          final preservedArt =
              (entry.artworkPath.present && entry.artworkPath.value != null)
              ? entry.artworkPath
              : Value(existing.artworkPath);

          await (update(tracks)..where((t) => t.id.equals(id))).write(
            entry.copyWith(
              dateAdded: Value(existing.dateAdded),
              isFavorite: Value(existing.isFavorite),
              artworkPath: preservedArt,
              isAvailable: const Value(true),
            ),
          );
          updatedCount++;
        }
      }

      if (markMissingUnavailable) {
        final missingIds = existingRows
            .where((row) => row.isAvailable && !scannedIds.contains(row.id))
            .map((row) => row.id)
            .toList();

        if (missingIds.isNotEmpty) {
          markedUnavailableCount =
              await (update(tracks)..where((t) => t.id.isIn(missingIds))).write(
                const TracksCompanion(isAvailable: Value(false)),
              );
        }
      }
    });

    return (
      newlyAddedCount: newlyAddedCount,
      updatedCount: updatedCount,
      markedUnavailableCount: markedUnavailableCount,
    );
  }

  Stream<List<Track>> watchFavoriteTracks() {
    return (select(tracks)
          ..where((t) => t.isFavorite.equals(true) & t.isAvailable.equals(true))
          ..orderBy([
            (t) => OrderingTerm(expression: t.title.collate(Collate.noCase)),
          ]))
        .watch();
  }

  Future<int> deleteTrack(String id) {
    return (delete(tracks)..where((t) => t.id.equals(id))).go();
  }

  /// Marks tracks whose underlying files are no longer accessible as unavailable
  /// without deleting user playlist references or favorites.
  Future<int> markTracksUnavailable(List<String> ids) {
    if (ids.isEmpty) return Future.value(0);
    return (update(tracks)..where((t) => t.id.isIn(ids))).write(
      const TracksCompanion(isAvailable: Value(false)),
    );
  }

  /// Safely purges non-music tracks (such as WhatsApp voice notes, ringtones,
  /// call recordings, etc.) from the SQLite library index without deleting
  /// any physical files from the device filesystem.
  Future<int> purgeNonMusicTracks(
    bool Function(Track track) isNonMusicPredicate,
  ) async {
    final allTracks = await select(tracks).get();
    final nonMusicIds = allTracks
        .where(isNonMusicPredicate)
        .map((t) => t.id)
        .toList();

    if (nonMusicIds.isEmpty) return 0;

    return await (delete(tracks)..where((t) => t.id.isIn(nonMusicIds))).go();
  }

  Future<int> clearAllTracks() {
    return delete(tracks).go();
  }

  // --- Playlist Operations ---

  Stream<List<Playlist>> watchAllPlaylists() {
    return (select(
      playlists,
    )..orderBy([(p) => OrderingTerm.desc(p.updatedAt)])).watch();
  }

  Future<int> createPlaylist(String id, String name) {
    final now = DateTime.now();
    return into(playlists).insert(
      PlaylistsCompanion.insert(
        id: id,
        name: name,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<int> deletePlaylist(String id) {
    return (delete(playlists)..where((p) => p.id.equals(id))).go();
  }

  Future<void> addTrackToPlaylist(
    String playlistId,
    String trackId,
    int order,
  ) {
    return into(playlistTracks).insertOnConflictUpdate(
      PlaylistTracksCompanion.insert(
        playlistId: playlistId,
        trackId: trackId,
        sortOrder: order,
      ),
    );
  }

  Future<List<Track>> getTracksForPlaylist(String playlistId) {
    final query =
        select(tracks).join([
            innerJoin(
              playlistTracks,
              playlistTracks.trackId.equalsExp(tracks.id),
            ),
          ])
          ..where(playlistTracks.playlistId.equals(playlistId))
          ..orderBy([OrderingTerm.asc(playlistTracks.sortOrder)]);

    return query.map((row) => row.readTable(tracks)).get();
  }

  Stream<List<Track>> watchTracksForPlaylist(String playlistId) {
    final query =
        select(tracks).join([
            innerJoin(
              playlistTracks,
              playlistTracks.trackId.equalsExp(tracks.id),
            ),
          ])
          ..where(playlistTracks.playlistId.equals(playlistId))
          ..orderBy([OrderingTerm.asc(playlistTracks.sortOrder)]);

    return query.map((row) => row.readTable(tracks)).watch();
  }

  Future<int> removeTrackFromPlaylist(String playlistId, String trackId) {
    return (delete(playlistTracks)..where(
          (pt) => pt.playlistId.equals(playlistId) & pt.trackId.equals(trackId),
        ))
        .go();
  }

  Future<void> reorderPlaylistTracks(
    String playlistId,
    List<String> trackIdsInOrder,
  ) async {
    await transaction(() async {
      for (var i = 0; i < trackIdsInOrder.length; i++) {
        await (update(playlistTracks)..where(
              (pt) =>
                  pt.playlistId.equals(playlistId) &
                  pt.trackId.equals(trackIdsInOrder[i]),
            ))
            .write(PlaylistTracksCompanion(sortOrder: Value(i)));
      }
      await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
        PlaylistsCompanion(updatedAt: Value(DateTime.now())),
      );
    });
  }

  Future<int> renamePlaylist(String playlistId, String newName) {
    return (update(playlists)..where((p) => p.id.equals(playlistId))).write(
      PlaylistsCompanion(
        name: Value(newName),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Stream<List<Track>> watchRecentlyAddedTracks({int limit = 20}) {
    return (select(tracks)
          ..where((tbl) => tbl.isAvailable.equals(true))
          ..orderBy([(t) => OrderingTerm.desc(t.dateAdded)])
          ..limit(limit))
        .watch();
  }

  // --- Track Lyrics Operations ---

  Future<TrackLyric?> getLyricsForTrack(String trackId) {
    return (select(
      trackLyrics,
    )..where((l) => l.trackId.equals(trackId))).getSingleOrNull();
  }

  Stream<TrackLyric?> watchLyricsForTrack(String trackId) {
    return (select(
      trackLyrics,
    )..where((l) => l.trackId.equals(trackId))).watchSingleOrNull();
  }

  Future<void> saveLyrics({
    required String trackId,
    String? plainLyrics,
    String? syncedLyrics,
    String source = 'lrclib',
    String? lyricsStatus,
    bool isInstrumental = false,
    int? lrclibId,
    String? trackName,
    String? artistName,
    String? albumName,
    double? durationSeconds,
  }) {
    final effectiveStatus =
        lyricsStatus ??
        (isInstrumental
            ? 'instrumental'
            : (syncedLyrics != null && syncedLyrics.trim().isNotEmpty)
            ? 'synced'
            : (plainLyrics != null && plainLyrics.trim().isNotEmpty)
            ? 'plain'
            : 'not_found');

    return into(trackLyrics).insertOnConflictUpdate(
      TrackLyricsCompanion(
        trackId: Value(trackId),
        plainLyrics: Value(plainLyrics),
        syncedLyrics: Value(syncedLyrics),
        source: Value(source),
        lyricsStatus: Value(effectiveStatus),
        isInstrumental: Value(isInstrumental),
        lrclibId: Value(lrclibId),
        trackName: Value(trackName),
        artistName: Value(artistName),
        albumName: Value(albumName),
        durationSeconds: Value(durationSeconds),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> deleteLyricsForTrack(String trackId) {
    return (delete(trackLyrics)..where((l) => l.trackId.equals(trackId))).go();
  }

  // --- Downloaded Tracks Operations ---

  Stream<List<DownloadedTrack>> watchAllDownloadedTracks() {
    return (select(downloadedTracks)..orderBy([
          (d) => OrderingTerm.desc(d.downloadedAt),
          (d) => OrderingTerm.desc(d.updatedAt),
        ]))
        .watch();
  }

  Future<List<DownloadedTrack>> getAllDownloadedTracks() {
    return (select(downloadedTracks)..orderBy([
          (d) => OrderingTerm.desc(d.downloadedAt),
          (d) => OrderingTerm.desc(d.updatedAt),
        ]))
        .get();
  }

  Future<DownloadedTrack?> getDownloadedTrackById(String trackId) {
    return (select(
      downloadedTracks,
    )..where((d) => d.trackId.equals(trackId))).getSingleOrNull();
  }

  Future<int> upsertDownloadedTrack(DownloadedTracksCompanion entry) {
    return into(downloadedTracks).insertOnConflictUpdate(entry);
  }

  Future<int> updateDownloadedTrack(
    String trackId,
    DownloadedTracksCompanion companion,
  ) {
    return (update(
      downloadedTracks,
    )..where((d) => d.trackId.equals(trackId))).write(companion);
  }

  Future<int> deleteDownloadedTrack(String trackId) {
    return (delete(
      downloadedTracks,
    )..where((d) => d.trackId.equals(trackId))).go();
  }

  Future<int> deleteDownloadedTracks(List<String> trackIds) {
    if (trackIds.isEmpty) return Future.value(0);
    return (delete(
      downloadedTracks,
    )..where((d) => d.trackId.isIn(trackIds))).go();
  }

  Future<int> deleteCompletedDownloads() {
    return (delete(
      downloadedTracks,
    )..where((d) => d.status.equals('completed'))).go();
  }

  // --- Album Artworks Operations ---

  Future<AlbumArtwork?> getArtworkForAlbum(String albumKey) {
    return (select(
      albumArtworks,
    )..where((a) => a.albumKey.equals(albumKey))).getSingleOrNull();
  }

  Stream<AlbumArtwork?> watchArtworkForAlbum(String albumKey) {
    return (select(
      albumArtworks,
    )..where((a) => a.albumKey.equals(albumKey))).watchSingleOrNull();
  }

  Future<void> saveAlbumArtwork({
    required String albumKey,
    required String album,
    required String artist,
    required String artworkPath,
    String source = 'online',
  }) {
    return into(albumArtworks).insertOnConflictUpdate(
      AlbumArtworksCompanion(
        albumKey: Value(albumKey),
        album: Value(album),
        artist: Value(artist),
        artworkPath: Value(artworkPath),
        source: Value(source),
        dateAdded: Value(DateTime.now()),
      ),
    );
  }

  /// Updates all tracks of [album] and [artist] that currently lack artwork.
  /// Preserves existing embedded artwork by only targeting null or empty `artworkPath`.
  Future<int> updateAlbumTracksArtwork({
    required String artist,
    required String album,
    required String artworkPath,
  }) {
    return (update(tracks)..where(
          (t) =>
              t.album.equals(album) &
              t.artist.equals(artist) &
              (t.artworkPath.isNull() | t.artworkPath.equals('')),
        ))
        .write(TracksCompanion(artworkPath: Value(artworkPath)));
  }

  /// Directly updates artwork for a specific track (only if it currently lacks artwork,
  /// unless [overrideExisting] is explicitly true).
  Future<int> updateTrackArtwork(
    String trackId,
    String artworkPath, {
    bool overrideExisting = false,
  }) {
    final query = update(tracks)..where((t) => t.id.equals(trackId));
    if (!overrideExisting) {
      query.where((t) => t.artworkPath.isNull() | t.artworkPath.equals(''));
    }
    return query.write(TracksCompanion(artworkPath: Value(artworkPath)));
  }
}
