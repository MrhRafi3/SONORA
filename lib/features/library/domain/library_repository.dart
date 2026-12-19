import 'entities.dart';

/// Clean Architecture repository contract for the SONORA offline music library.
abstract class MusicLibraryRepository {
  Stream<List<AudioTrack>> watchTracks({
    String sortBy = 'title',
    bool ascending = true,
  });

  Future<List<AudioTrack>> getTracks();

  Future<AudioTrack?> getTrackById(String id);

  Future<List<AudioTrack>> searchTracks(String query);

  Stream<List<AudioTrack>> watchFavorites();

  Future<void> toggleFavorite(String trackId, bool isFavorite);

  Future<List<AudioAlbum>> getAlbums();

  Future<List<AudioArtist>> getArtists();

  Stream<List<AudioPlaylist>> watchPlaylists();

  Future<AudioPlaylist> createPlaylist(String name);

  Future<void> deletePlaylist(String id);

  Future<void> addTrackToPlaylist(String playlistId, String trackId);

  Future<List<AudioTrack>> getTracksForPlaylist(String playlistId);

  Stream<List<AudioTrack>> watchTracksForPlaylist(String playlistId);

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId);

  Future<void> reorderPlaylistTracks(
    String playlistId,
    List<String> trackIdsInOrder,
  );

  Future<void> renamePlaylist(String playlistId, String newName);

  Stream<List<AudioTrack>> watchRecentlyAddedTracks({int limit = 20});

  Future<ScanSummary> scanAndroidMediaStore();

  Future<ScanSummary> importIosAudioFiles();

  Future<ScanSummary> scanDesktopFolder();

  Future<ScanSummary> importDesktopFiles();

  Future<ScanSummary> scanDesktopDirectoryPath(String directoryPath);

  Future<ScanSummary> importDesktopFilePaths(List<String> filePaths);

  Future<int> verifyDesktopTrackAvailability();

  /// Safely removes non-music entries (e.g. WhatsApp audio, ringtones) from
  /// the SQLite library index without deleting physical files.
  Future<int> purgeNonMusicEntries();

  Future<void> deleteTrack(String id);
}
