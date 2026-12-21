import 'dart:io';
import 'package:drift/drift.dart';
import '../../../core/database/app_database.dart';
import '../domain/download_models.dart';
import 'download_storage_service.dart';

/// Database-backed repository managing persisted download records, integrity
/// verification, startup reconciliation, and safe file cleanup.
class DownloadRepository {
  DownloadRepository({required this.database, required this.storageService});

  final AppDatabase database;
  final DownloadStorageService storageService;

  Stream<List<DownloadedTrackRecord>> watchAllDownloads() {
    return database.watchAllDownloadedTracks().map(
      (rows) => rows.map(_mapRow).toList(growable: false),
    );
  }

  Future<List<DownloadedTrackRecord>> getAllDownloads() async {
    final rows = await database.getAllDownloadedTracks();
    return rows.map(_mapRow).toList(growable: false);
  }

  Future<DownloadedTrackRecord?> getDownload(String trackId) async {
    final row = await database.getDownloadedTrackById(trackId);
    return row == null ? null : _mapRow(row);
  }

  /// Returns a verified completed download whose audio file physically exists
  /// and is non-empty. If the backing file was externally deleted or corrupted
  /// to zero bytes, marks the record as `failed` cleanly and returns `null`.
  Future<DownloadedTrackRecord?> getVerifiedDownload(String trackId) async {
    final row = await database.getDownloadedTrackById(trackId);
    if (row == null) return null;
    if (DownloadStatus.fromDbValue(row.status) != DownloadStatus.completed) {
      return null;
    }

    final filePath = row.localFilePath;
    if (!storageService.verifyLocalFileExistsSync(filePath)) {
      await markFailed(
        trackId,
        'Audio file is missing from device storage. Tap retry to re-download.',
        clearLocalFilePath: true,
      );
      return null;
    }

    final artworkPath =
        (row.artworkPath != null &&
            row.artworkPath!.isNotEmpty &&
            File(row.artworkPath!).existsSync())
        ? row.artworkPath
        : null;

    final record = _mapRow(row);
    return artworkPath == record.artworkPath
        ? record
        : DownloadedTrackRecord(
            trackId: record.trackId,
            providerId: record.providerId,
            externalId: record.externalId,
            title: record.title,
            artist: record.artist,
            album: record.album,
            duration: record.duration,
            audioFormat: record.audioFormat,
            fileExtension: record.fileExtension,
            sampleRate: record.sampleRate,
            bitDepth: record.bitDepth,
            licenseInfo: record.licenseInfo,
            attributionUrl: record.attributionUrl,
            status: record.status,
            localFilePath: record.localFilePath,
            tempFilePath: record.tempFilePath,
            artworkPath: artworkPath,
            artworkUrl: record.artworkUrl,
            bytesDownloaded: record.bytesDownloaded,
            totalBytes: record.totalBytes,
            fileSizeBytes: record.fileSizeBytes,
            errorMessage: record.errorMessage,
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
            downloadedAt: record.downloadedAt,
          );
  }

  Future<void> upsertRecord(DownloadedTrackRecord record) async {
    await database.upsertDownloadedTrack(
      DownloadedTracksCompanion.insert(
        trackId: record.trackId,
        providerId: record.providerId,
        externalId: record.externalId,
        title: record.title,
        artist: record.artist,
        album: record.album,
        durationMs: record.duration.inMilliseconds,
        audioFormat: Value(record.audioFormat),
        fileExtension: Value(record.fileExtension),
        sampleRate: Value(record.sampleRate),
        bitDepth: Value(record.bitDepth),
        licenseInfo: Value(record.licenseInfo),
        attributionUrl: Value(record.attributionUrl),
        status: record.status.toDbValue(),
        localFilePath: Value(record.localFilePath),
        tempFilePath: Value(record.tempFilePath),
        artworkPath: Value(record.artworkPath),
        artworkUrl: Value(record.artworkUrl),
        bytesDownloaded: Value(record.bytesDownloaded),
        totalBytes: Value(record.totalBytes),
        fileSizeBytes: Value(record.fileSizeBytes),
        errorMessage: Value(record.errorMessage),
        createdAt: record.createdAt,
        updatedAt: record.updatedAt,
        downloadedAt: Value(record.downloadedAt),
      ),
    );
  }

  Future<void> updateProgress({
    required String trackId,
    required DownloadStatus status,
    required int bytesDownloaded,
    int? totalBytes,
    String? tempFilePath,
    String? fileExtension,
    String? audioFormat,
  }) {
    return database.updateDownloadedTrack(
      trackId,
      DownloadedTracksCompanion(
        status: Value(status.toDbValue()),
        bytesDownloaded: Value(bytesDownloaded),
        totalBytes: totalBytes != null
            ? Value(totalBytes)
            : const Value.absent(),
        tempFilePath: tempFilePath != null
            ? Value(tempFilePath)
            : const Value.absent(),
        fileExtension: fileExtension != null
            ? Value(fileExtension)
            : const Value.absent(),
        audioFormat: audioFormat != null
            ? Value(audioFormat)
            : const Value.absent(),
        errorMessage: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markCompleted({
    required String trackId,
    required String localFilePath,
    required int fileSizeBytes,
    required String fileExtension,
    required String audioFormat,
    String? artworkPath,
  }) {
    final now = DateTime.now();
    return database.updateDownloadedTrack(
      trackId,
      DownloadedTracksCompanion(
        status: Value(DownloadStatus.completed.toDbValue()),
        localFilePath: Value(localFilePath),
        tempFilePath: const Value(null),
        artworkPath: artworkPath != null
            ? Value(artworkPath)
            : const Value.absent(),
        fileExtension: Value(fileExtension),
        audioFormat: Value(audioFormat),
        bytesDownloaded: Value(fileSizeBytes),
        totalBytes: Value(fileSizeBytes),
        fileSizeBytes: Value(fileSizeBytes),
        errorMessage: const Value(null),
        updatedAt: Value(now),
        downloadedAt: Value(now),
      ),
    );
  }

  Future<void> markPaused({
    required String trackId,
    required int bytesDownloaded,
    int? totalBytes,
    String? tempFilePath,
  }) {
    return database.updateDownloadedTrack(
      trackId,
      DownloadedTracksCompanion(
        status: Value(DownloadStatus.paused.toDbValue()),
        bytesDownloaded: Value(bytesDownloaded),
        totalBytes: totalBytes != null
            ? Value(totalBytes)
            : const Value.absent(),
        tempFilePath: tempFilePath != null
            ? Value(tempFilePath)
            : const Value.absent(),
        errorMessage: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markFailed(
    String trackId,
    String errorMessage, {
    bool clearLocalFilePath = false,
  }) {
    return database.updateDownloadedTrack(
      trackId,
      DownloadedTracksCompanion(
        status: Value(DownloadStatus.failed.toDbValue()),
        errorMessage: Value(errorMessage),
        localFilePath: clearLocalFilePath
            ? const Value(null)
            : const Value.absent(),
        fileSizeBytes: clearLocalFilePath
            ? const Value(0)
            : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markCanceled(String trackId) {
    return database.updateDownloadedTrack(
      trackId,
      DownloadedTracksCompanion(
        status: Value(DownloadStatus.canceled.toDbValue()),
        tempFilePath: const Value(null),
        bytesDownloaded: const Value(0),
        errorMessage: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Deletes a single download record and its managed audio/temp files safely.
  Future<void> deleteDownload(String trackId) async {
    final row = await database.getDownloadedTrackById(trackId);
    if (row != null) {
      await storageService.deleteManagedFile(row.localFilePath);
      await storageService.deleteManagedFile(row.tempFilePath);
    }
    await database.deleteDownloadedTrack(trackId);
  }

  /// Deletes multiple download records and their managed files safely.
  Future<void> deleteDownloads(List<String> trackIds) async {
    if (trackIds.isEmpty) return;
    for (final id in trackIds) {
      final row = await database.getDownloadedTrackById(id);
      if (row != null) {
        await storageService.deleteManagedFile(row.localFilePath);
        await storageService.deleteManagedFile(row.tempFilePath);
      }
    }
    await database.deleteDownloadedTracks(trackIds);
  }

  /// Removes all completed downloads and their managed audio files.
  Future<int> clearCompletedDownloads() async {
    final all = await database.getAllDownloadedTracks();
    final completed = all
        .where(
          (row) =>
              DownloadStatus.fromDbValue(row.status) ==
              DownloadStatus.completed,
        )
        .toList();
    for (final row in completed) {
      await storageService.deleteManagedFile(row.localFilePath);
      await storageService.deleteManagedFile(row.tempFilePath);
    }
    return database.deleteCompletedDownloads();
  }

  /// Deletes unused `.part` temporary files not referenced by paused records.
  Future<int> clearOrphanTempFiles() async {
    final rows = await database.getAllDownloadedTracks();
    final keepTemp = <String>{};
    for (final row in rows) {
      final status = DownloadStatus.fromDbValue(row.status);
      if ((status == DownloadStatus.paused ||
              status == DownloadStatus.downloading) &&
          row.tempFilePath != null &&
          row.tempFilePath!.isNotEmpty) {
        keepTemp.add(row.tempFilePath!);
      }
    }
    return storageService.cleanupOrphanTempFiles(keepTemp);
  }

  /// Reconciles database records and filesystem contents after app restart.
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
    final rows = await database.getAllDownloadedTracks();
    var recoveredPaused = 0;
    var markedInterruptedFailed = 0;
    var markedMissingFiles = 0;

    final validTempPaths = <String>{};
    final validAudioPaths = <String>{};

    for (final row in rows) {
      if (activeInFlightIds.contains(row.trackId)) {
        if (row.tempFilePath != null) validTempPaths.add(row.tempFilePath!);
        if (row.localFilePath != null) validAudioPaths.add(row.localFilePath!);
        continue;
      }

      final status = DownloadStatus.fromDbValue(row.status);
      switch (status) {
        case DownloadStatus.queued:
        case DownloadStatus.downloading:
          if (row.tempFilePath != null &&
              storageService.verifyLocalFileExistsSync(row.tempFilePath)) {
            final bytes = File(row.tempFilePath!).lengthSync();
            await markPaused(
              trackId: row.trackId,
              bytesDownloaded: bytes,
              tempFilePath: row.tempFilePath,
            );
            validTempPaths.add(row.tempFilePath!);
            recoveredPaused++;
          } else {
            await markFailed(
              row.trackId,
              'Download interrupted before completion. Tap retry to restart.',
            );
            markedInterruptedFailed++;
          }
        case DownloadStatus.paused:
          if (row.tempFilePath != null &&
              storageService.verifyLocalFileExistsSync(row.tempFilePath)) {
            validTempPaths.add(row.tempFilePath!);
          }
        case DownloadStatus.completed:
          if (!storageService.verifyLocalFileExistsSync(row.localFilePath)) {
            await markFailed(
              row.trackId,
              'Audio file missing from storage. Tap retry to re-download.',
              clearLocalFilePath: true,
            );
            markedMissingFiles++;
          } else {
            validAudioPaths.add(row.localFilePath!);
          }
        case DownloadStatus.failed:
          if (row.tempFilePath != null &&
              storageService.verifyLocalFileExistsSync(row.tempFilePath)) {
            validTempPaths.add(row.tempFilePath!);
          }
        case DownloadStatus.canceled:
        case DownloadStatus.notDownloaded:
        case DownloadStatus.unavailable:
          break;
      }
    }

    final cleanedOrphanTemp = await storageService.cleanupOrphanTempFiles(
      validTempPaths,
    );
    final cleanedOrphanAudio = await storageService.cleanupOrphanAudioFiles(
      validAudioPaths,
    );

    return (
      recoveredPaused: recoveredPaused,
      markedInterruptedFailed: markedInterruptedFailed,
      markedMissingFiles: markedMissingFiles,
      cleanedOrphanTemp: cleanedOrphanTemp,
      cleanedOrphanAudio: cleanedOrphanAudio,
    );
  }

  /// Calculates storage usage statistics accurately from DB + filesystem.
  Future<DownloadsStats> computeStats() async {
    final rows = await database.getAllDownloadedTracks();
    final disk = await storageService.calculateStorageBytes();
    var completed = 0;
    var active = 0;
    var failed = 0;
    var paused = 0;
    for (final row in rows) {
      switch (DownloadStatus.fromDbValue(row.status)) {
        case DownloadStatus.completed:
          completed++;
        case DownloadStatus.queued:
        case DownloadStatus.downloading:
          active++;
        case DownloadStatus.failed:
          failed++;
        case DownloadStatus.paused:
          paused++;
        default:
          break;
      }
    }
    return DownloadsStats(
      completedCount: completed,
      activeCount: active,
      failedCount: failed,
      pausedCount: paused,
      totalBytes: disk.audioBytes,
      tempBytes: disk.tempBytes,
    );
  }

  DownloadedTrackRecord _mapRow(DownloadedTrack row) {
    return DownloadedTrackRecord(
      trackId: row.trackId,
      providerId: row.providerId,
      externalId: row.externalId,
      title: row.title,
      artist: row.artist,
      album: row.album,
      duration: Duration(milliseconds: row.durationMs),
      audioFormat: row.audioFormat,
      fileExtension: row.fileExtension,
      sampleRate: row.sampleRate,
      bitDepth: row.bitDepth,
      licenseInfo: row.licenseInfo,
      attributionUrl: row.attributionUrl,
      status: DownloadStatus.fromDbValue(row.status),
      localFilePath: row.localFilePath,
      tempFilePath: row.tempFilePath,
      artworkPath: row.artworkPath,
      artworkUrl: row.artworkUrl,
      bytesDownloaded: row.bytesDownloaded,
      totalBytes: row.totalBytes,
      fileSizeBytes: row.fileSizeBytes,
      errorMessage: row.errorMessage,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      downloadedAt: row.downloadedAt,
    );
  }
}
