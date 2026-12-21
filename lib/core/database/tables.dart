import 'package:drift/drift.dart';

/// Database table representing audio tracks in SONORA.
@TableIndex(name: 'idx_tracks_title', columns: {#title})
@TableIndex(name: 'idx_tracks_artist', columns: {#artist})
@TableIndex(name: 'idx_tracks_album', columns: {#album})
@TableIndex(name: 'idx_tracks_favorite', columns: {#isFavorite})
@TableIndex(name: 'idx_tracks_date_added', columns: {#dateAdded})
@TableIndex(name: 'idx_tracks_duration', columns: {#durationMs})
class Tracks extends Table {
  TextColumn get id => text()();
  TextColumn get sourceUri => text()();
  TextColumn get filePath => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get album => text()();
  TextColumn get albumArtist => text().nullable()();
  IntColumn get durationMs => integer()();
  TextColumn get fileExtension => text()();
  IntColumn get fileSizeBytes => integer()();
  IntColumn get bitrateKbps => integer().nullable()();
  IntColumn get sampleRateHz => integer().nullable()();
  IntColumn get bitDepth => integer().nullable()();
  IntColumn get trackNumber => integer().nullable()();
  IntColumn get discNumber => integer().nullable()();
  IntColumn get year => integer().nullable()();
  TextColumn get genre => text().nullable()();
  TextColumn get artworkPath => text().nullable()();
  TextColumn get platformSource =>
      text().withDefault(const Constant('local'))();
  DateTimeColumn get dateAdded => dateTime()();
  DateTimeColumn get dateModified => dateTime().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get isAvailable => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Database table representing user playlists.
class Playlists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Junction table mapping tracks to playlists with ordering.
@TableIndex(
  name: 'idx_playlist_tracks_order',
  columns: {#playlistId, #sortOrder},
)
class PlaylistTracks extends Table {
  TextColumn get playlistId =>
      text().references(Playlists, #id, onDelete: KeyAction.cascade)();
  TextColumn get trackId =>
      text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();

  @override
  Set<Column> get primaryKey => {playlistId, trackId};
}

/// Persisted lyrics for tracks (LRC synchronized and plain text).
class TrackLyrics extends Table {
  TextColumn get trackId => text()();
  TextColumn get plainLyrics => text().nullable()();
  TextColumn get syncedLyrics => text().nullable()();
  TextColumn get source => text().withDefault(const Constant('lrclib'))();
  TextColumn get lyricsStatus =>
      text().withDefault(const Constant('available'))();
  BoolColumn get isInstrumental =>
      boolean().withDefault(const Constant(false))();
  IntColumn get lrclibId => integer().nullable()();
  TextColumn get trackName => text().nullable()();
  TextColumn get artistName => text().nullable()();
  TextColumn get albumName => text().nullable()();
  RealColumn get durationSeconds => real().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {trackId};
}

/// Offline downloaded audio tracks indexed by canonical track identity.
@TableIndex(name: 'idx_downloaded_tracks_status', columns: {#status})
@TableIndex(
  name: 'idx_downloaded_tracks_downloaded_at',
  columns: {#downloadedAt},
)
@TableIndex(name: 'idx_downloaded_tracks_artist', columns: {#artist})
@TableIndex(name: 'idx_downloaded_tracks_album', columns: {#album})
class DownloadedTracks extends Table {
  TextColumn get trackId => text()();
  TextColumn get providerId => text()();
  TextColumn get externalId => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get album => text()();
  IntColumn get durationMs => integer()();
  TextColumn get audioFormat => text().withDefault(const Constant('AUDIO'))();
  TextColumn get fileExtension => text().withDefault(const Constant('m4a'))();
  TextColumn get sampleRate => text().withDefault(const Constant('44.1 kHz'))();
  TextColumn get bitDepth => text().withDefault(const Constant('Offline'))();
  TextColumn get licenseInfo => text().nullable()();
  TextColumn get attributionUrl => text().nullable()();
  TextColumn get status => text()();
  TextColumn get localFilePath => text().nullable()();
  TextColumn get tempFilePath => text().nullable()();
  TextColumn get artworkPath => text().nullable()();
  TextColumn get artworkUrl => text().nullable()();
  IntColumn get bytesDownloaded => integer().withDefault(const Constant(0))();
  IntColumn get totalBytes => integer().nullable()();
  IntColumn get fileSizeBytes => integer().withDefault(const Constant(0))();
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get downloadedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {trackId};
}

/// Cached album-level artwork associations to avoid duplicate fetches and disk waste.
class AlbumArtworks extends Table {
  TextColumn get albumKey => text()(); // normalized artist + album
  TextColumn get album => text()();
  TextColumn get artist => text()();
  TextColumn get artworkPath => text()();
  TextColumn get source => text().withDefault(const Constant('online'))();
  DateTimeColumn get dateAdded => dateTime()();

  @override
  Set<Column> get primaryKey => {albumKey};
}
