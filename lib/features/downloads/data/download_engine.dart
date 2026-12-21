import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/services/artwork_cache_service.dart';
import '../../../core/utils/platform_env.dart';
import '../../metadata/data/repositories/metadata_repository.dart';
import '../../player/domain/stream_url_resolver.dart';
import '../../player/domain/ui_track.dart';
import '../domain/download_models.dart';
import '../domain/provider_download_adapter.dart';
import 'download_repository.dart';
import 'download_storage_service.dart';

class _DownloadControlToken {
  bool pauseRequested = false;
  bool cancelRequested = false;

  bool get isStopped => pauseRequested || cancelRequested;
}

class _QueuedDownloadTask {
  _QueuedDownloadTask({required this.track, this.forceRefresh = false});

  final UiTrack track;
  final bool forceRefresh;
}

/// Callback invoked whenever a track finishes or changes offline status.
typedef DownloadStatusCallback =
    void Function(String trackId, DownloadStatus status);

/// Production-grade streaming HTTP download engine supporting:
/// - Universal provider adapter resolution & expiring URL refresh
/// - HTTP `Range` pause/resume with clean `200 OK` / `416` restart fallback
/// - Redirect following with scheme validation
/// - Duplicate download prevention & bounded concurrency
/// - Atomic `.part` -> final audio file promotion with integrity verification
/// - Local artwork caching & offline LRCLIB synchronized lyrics persistence
class DownloadEngine {
  DownloadEngine({
    required this.adapterRegistry,
    required this.repository,
    required this.storageService,
    required this.metadataRepository,
    required this.artworkCacheService,
    http.Client? httpClient,
    this.maxConcurrentDownloads = 2,
    this.progressThrottle = const Duration(milliseconds: 200),
    this.progressMinByteDelta = 64 * 1024,
    this.wifiOnlyCheck,
    this.isOnWifiCheck,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  final DownloadAdapterRegistry adapterRegistry;
  final DownloadRepository repository;
  final DownloadStorageService storageService;
  final MetadataRepository metadataRepository;
  final ArtworkCacheService artworkCacheService;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final int maxConcurrentDownloads;
  final Duration progressThrottle;
  final int progressMinByteDelta;
  final bool Function()? wifiOnlyCheck;
  final Future<bool> Function()? isOnWifiCheck;

  static const int _maxRedirects = 5;
  static const Duration _requestTimeout = Duration(seconds: 25);

  final Map<String, _DownloadControlToken> _activeTokens = {};
  final Map<String, Future<void>> _activeFutures = {};
  final Queue<_QueuedDownloadTask> _pendingQueue = Queue();
  final Set<String> _queuedIds = {};
  bool _disposed = false;

  /// IDs currently executing an active download transfer.
  Set<String> get activeTrackIds => Set.unmodifiable(_activeTokens.keys);

  /// Pending queued track IDs in FIFO execution order.
  List<String> get queuedTrackIds =>
      _pendingQueue.map((t) => t.track.canonicalId).toList(growable: false);

  /// Whether [trackId] is currently queued or downloading.
  bool isInFlight(String trackId) =>
      _activeTokens.containsKey(trackId) || _queuedIds.contains(trackId);

  /// Enqueues [track] for offline download.
  ///
  /// Returns immediately without duplicating if the track is already verified
  /// completed or actively queued/downloading.
  Future<void> enqueueDownload(
    UiTrack track, {
    bool forceRefresh = false,
  }) async {
    if (_disposed) return;
    final trackId = track.canonicalId;

    // Duplicate prevention: already queued or downloading.
    if (isInFlight(trackId)) {
      return;
    }

    // Duplicate prevention: already verified complete on disk.
    final verified = await repository.getVerifiedDownload(trackId);
    if (verified != null) {
      return;
    }

    final eligibility = adapterRegistry.checkEligibility(track);
    if (!eligibility.isEligible) {
      final now = DateTime.now();
      await repository.upsertRecord(
        DownloadedTrackRecord(
          trackId: trackId,
          providerId: eligibility.providerId,
          externalId: track.externalId ?? track.id,
          title: track.title,
          artist: track.artist,
          album: track.album,
          duration: track.duration,
          audioFormat: track.audioFormat,
          fileExtension: 'm4a',
          sampleRate: track.sampleRate,
          bitDepth: track.bitDepth,
          licenseInfo: eligibility.licenseInfo ?? track.licenseInfo,
          attributionUrl: eligibility.attributionUrl ?? track.attributionUrl,
          status: DownloadStatus.unavailable,
          artworkUrl: track.artworkUrl,
          errorMessage: eligibility.reason ?? 'Download unavailable.',
          createdAt: now,
          updatedAt: now,
        ),
      );
      return;
    }

    if (wifiOnlyCheck?.call() == true && isOnWifiCheck != null) {
      final onWifi = await isOnWifiCheck!();
      if (!onWifi) {
        final existing = await repository.getDownload(trackId);
        final now = DateTime.now();
        await repository.upsertRecord(
          DownloadedTrackRecord(
            trackId: trackId,
            providerId: eligibility.providerId,
            externalId: track.externalId ?? track.id,
            title: track.title,
            artist: track.artist,
            album: track.album,
            duration: track.duration,
            audioFormat: existing?.audioFormat ?? track.audioFormat,
            fileExtension: existing?.fileExtension ?? 'm4a',
            sampleRate: track.sampleRate,
            bitDepth: track.bitDepth,
            licenseInfo: eligibility.licenseInfo ?? track.licenseInfo,
            attributionUrl: eligibility.attributionUrl ?? track.attributionUrl,
            status: DownloadStatus.paused,
            tempFilePath: existing?.tempFilePath,
            artworkPath: existing?.artworkPath ?? track.artworkPath,
            artworkUrl: track.artworkUrl,
            bytesDownloaded: existing?.bytesDownloaded ?? 0,
            totalBytes: existing?.totalBytes,
            errorMessage:
                'Waiting for Wi-Fi. Disable "Wi-Fi only downloads" in Storage Settings to use mobile data.',
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
          ),
        );
        return;
      }
    }

    final existing = await repository.getDownload(trackId);
    final now = DateTime.now();
    await repository.upsertRecord(
      DownloadedTrackRecord(
        trackId: trackId,
        providerId: eligibility.providerId,
        externalId: track.externalId ?? track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
        audioFormat: existing?.audioFormat ?? track.audioFormat,
        fileExtension: existing?.fileExtension ?? 'm4a',
        sampleRate: track.sampleRate,
        bitDepth: track.bitDepth,
        licenseInfo: eligibility.licenseInfo ?? track.licenseInfo,
        attributionUrl: eligibility.attributionUrl ?? track.attributionUrl,
        status: DownloadStatus.queued,
        tempFilePath: existing?.tempFilePath,
        artworkPath: existing?.artworkPath ?? track.artworkPath,
        artworkUrl: track.artworkUrl,
        bytesDownloaded: existing?.bytesDownloaded ?? 0,
        totalBytes: existing?.totalBytes,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      ),
    );

    _queuedIds.add(trackId);
    _pendingQueue.add(
      _QueuedDownloadTask(track: track, forceRefresh: forceRefresh),
    );
    _pumpQueue();
  }

  /// Waits for all currently queued and active downloads to settle.
  Future<void> waitForIdle() async {
    while (_activeFutures.isNotEmpty || _pendingQueue.isNotEmpty) {
      final futures = List<Future<void>>.from(_activeFutures.values);
      if (futures.isEmpty) {
        _pumpQueue();
        continue;
      }
      await Future.wait(futures);
    }
  }

  /// Enqueues multiple tracks through the single unified download queue,
  /// deduplicating by canonical ID and skipping already completed/in-flight tracks.
  Future<int> enqueueTracks(List<UiTrack> tracks) async {
    final seen = <String>{};
    var enqueued = 0;
    for (final track in tracks) {
      final id = track.canonicalId;
      if (!seen.add(id)) continue;
      if (isInFlight(id)) continue;
      final verified = await repository.getVerifiedDownload(id);
      if (verified != null) continue;
      await enqueueDownload(track);
      if (isInFlight(id)) {
        enqueued++;
      }
    }
    return enqueued;
  }

  /// Removes all pending queued tasks without interrupting active downloads.
  Future<void> clearPendingQueue() async {
    final ids = _pendingQueue
        .map((t) => t.track.canonicalId)
        .toList(growable: false);
    _pendingQueue.clear();
    _queuedIds.clear();
    for (final id in ids) {
      final existing = await repository.getDownload(id);
      if (existing != null) {
        await storageService.deleteManagedFile(existing.tempFilePath);
        await repository.markCanceled(id);
      }
    }
  }

  /// Moves a pending queued track to the front of the unified download queue.
  bool promoteQueuedTrack(String trackId) {
    if (!_queuedIds.contains(trackId)) return false;
    _QueuedDownloadTask? target;
    final remaining = <_QueuedDownloadTask>[];
    for (final task in _pendingQueue) {
      if (target == null && task.track.canonicalId == trackId) {
        target = task;
      } else {
        remaining.add(task);
      }
    }
    if (target == null) return false;
    _pendingQueue
      ..clear()
      ..add(target)
      ..addAll(remaining);
    return true;
  }

  /// Pauses all currently queued and active downloads while preserving `.part` files.
  Future<void> pauseAll() async {
    final ids = <String>{..._queuedIds, ..._activeTokens.keys};
    for (final id in ids) {
      await pauseDownload(id);
    }
  }

  /// Resumes all paused downloads through the unified queue.
  Future<void> resumeAll() async {
    final records = await repository.getAllDownloads();
    for (final record in records) {
      if (record.status == DownloadStatus.paused) {
        await resumeDownload(record.trackId);
      }
    }
  }

  /// Retries all failed downloads through the unified queue.
  Future<void> retryAllFailed() async {
    final records = await repository.getAllDownloads();
    for (final record in records) {
      if (record.status == DownloadStatus.failed) {
        await retryDownload(record.trackId);
      }
    }
  }

  /// Requests pause on an active or queued download while preserving `.part`.
  Future<void> pauseDownload(String trackId) async {
    final token = _activeTokens[trackId];
    if (token != null) {
      token.pauseRequested = true;
      return;
    }

    final removed = _removeFromQueue(trackId);
    if (removed) {
      final existing = await repository.getDownload(trackId);
      await repository.markPaused(
        trackId: trackId,
        bytesDownloaded: existing?.bytesDownloaded ?? 0,
        totalBytes: existing?.totalBytes,
        tempFilePath: existing?.tempFilePath,
      );
    }
  }

  /// Resumes a paused or failed download (attempting HTTP Range when `.part` exists).
  Future<void> resumeDownload(String trackId) async {
    final record = await repository.getDownload(trackId);
    if (record == null) return;
    await enqueueDownload(record.toUiTrack(), forceRefresh: true);
  }

  /// Retries a failed or interrupted download with a freshly resolved URL.
  Future<void> retryDownload(String trackId) async {
    final record = await repository.getDownload(trackId);
    if (record == null) return;
    await enqueueDownload(record.toUiTrack(), forceRefresh: true);
  }

  /// Cancels an active or queued download and removes its temporary `.part` file.
  Future<void> cancelDownload(String trackId) async {
    final token = _activeTokens[trackId];
    if (token != null) {
      token.cancelRequested = true;
      final activeFuture = _activeFutures[trackId];
      if (activeFuture != null) {
        await activeFuture;
      }
      return;
    }

    _removeFromQueue(trackId);
    final existing = await repository.getDownload(trackId);
    if (existing != null) {
      await storageService.deleteManagedFile(existing.tempFilePath);
      await repository.markCanceled(trackId);
    }
  }

  bool _removeFromQueue(String trackId) {
    if (!_queuedIds.remove(trackId)) return false;
    _pendingQueue.removeWhere((task) => task.track.canonicalId == trackId);
    return true;
  }

  void _pumpQueue() {
    if (_disposed) return;
    while (_activeTokens.length < maxConcurrentDownloads &&
        _pendingQueue.isNotEmpty) {
      final task = _pendingQueue.removeFirst();
      final trackId = task.track.canonicalId;
      _queuedIds.remove(trackId);

      if (_activeTokens.containsKey(trackId)) continue;

      final token = _DownloadControlToken();
      _activeTokens[trackId] = token;
      final future = _runDownload(task, token).whenComplete(() {
        _activeTokens.remove(trackId);
        _activeFutures.remove(trackId);
        _pumpQueue();
      });
      _activeFutures[trackId] = future;
    }
  }

  Future<void> _runDownload(
    _QueuedDownloadTask task,
    _DownloadControlToken token,
  ) async {
    final track = task.track;
    final trackId = track.canonicalId;
    var didRefreshForExpiry = task.forceRefresh;

    try {
      while (true) {
        if (token.cancelRequested) {
          await _handleCanceled(trackId, null);
          return;
        }
        if (token.pauseRequested) {
          await repository.markPaused(trackId: trackId, bytesDownloaded: 0);
          return;
        }

        final source = await adapterRegistry.resolve(
          track,
          forceRefresh: didRefreshForExpiry,
        );

        final ext = storageService.sanitizeExtension(source.fileExtension);
        final formatLabel = formatLabelFromExtension(ext);
        final tempPath = await storageService.tempPartPathFor(
          canonicalId: trackId,
          extension: ext,
        );
        final finalPath = await storageService.finalFilePathFor(
          canonicalId: trackId,
          extension: ext,
        );
        final partFile = File(tempPath);

        final existingBytes = await partFile.exists()
            ? await partFile.length()
            : 0;

        await repository.updateProgress(
          trackId: trackId,
          status: DownloadStatus.downloading,
          bytesDownloaded: existingBytes,
          totalBytes: source.expectedBytes,
          tempFilePath: tempPath,
          fileExtension: ext,
          audioFormat: formatLabel,
        );

        try {
          final transferResult = await _executeHttpTransfer(
            trackId: trackId,
            source: source,
            partFile: partFile,
            token: token,
          );

          if (transferResult.canceled) {
            await _handleCanceled(trackId, tempPath);
            return;
          }
          if (transferResult.paused) {
            await repository.markPaused(
              trackId: trackId,
              bytesDownloaded: transferResult.bytesWritten,
              totalBytes: transferResult.totalBytes,
              tempFilePath: tempPath,
            );
            return;
          }

          // Verify file integrity and atomically promote `.part` -> final audio file.
          final expectedBytes =
              source.expectedBytes ?? transferResult.totalBytes;
          final finalSize = await storageService.promotePartFile(
            partFile: partFile,
            finalPath: finalPath,
            expectedBytes: expectedBytes,
          );

          // Cache artwork locally for offline player/backdrop/lyrics parity.
          final localArtworkPath = await _cacheArtworkBestEffort(track);

          // Fetch & cache offline synchronized lyrics using existing LRCLIB integration.
          await _cacheLyricsBestEffort(track);

          await repository.markCompleted(
            trackId: trackId,
            localFilePath: finalPath,
            fileSizeBytes: finalSize,
            fileExtension: ext,
            audioFormat: formatLabel,
            artworkPath: localArtworkPath,
          );
          return;
        } on DownloadException catch (e) {
          if (e.isExpired && !didRefreshForExpiry && !token.isStopped) {
            didRefreshForExpiry = true;
            continue;
          }
          rethrow;
        }
      }
    } on DownloadException catch (e) {
      if (token.cancelRequested) {
        await _handleCanceled(trackId, null);
        return;
      }
      if (token.pauseRequested) {
        final existing = await repository.getDownload(trackId);
        await repository.markPaused(
          trackId: trackId,
          bytesDownloaded: existing?.bytesDownloaded ?? 0,
          totalBytes: existing?.totalBytes,
          tempFilePath: existing?.tempFilePath,
        );
        return;
      }
      debugPrint(
        '[DownloadEngine] Download failed for $trackId '
        '[provider=${e.providerId ?? track.providerId}]: ${e.message}',
      );
      await repository.markFailed(trackId, e.message);
    } catch (e) {
      if (token.cancelRequested) {
        await _handleCanceled(trackId, null);
        return;
      }
      final friendly = isNetworkException(e) || e is TimeoutException
          ? 'Network interrupted during download. Tap retry to resume.'
          : 'Download failed: $e';
      debugPrint('[DownloadEngine] Unexpected failure for $trackId: $e');
      await repository.markFailed(trackId, friendly);
    }
  }

  Future<({bool paused, bool canceled, int bytesWritten, int? totalBytes})>
  _executeHttpTransfer({
    required String trackId,
    required ResolvedDownloadSource source,
    required File partFile,
    required _DownloadControlToken token,
  }) async {
    var currentUri = source.uri;
    var resumeOffset = await partFile.exists() ? await partFile.length() : 0;
    var retriedWithoutRange = false;

    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final headers = <String, String>{
        if (source.headers != null) ...source.headers!,
      };
      if (resumeOffset > 0 && source.supportsRange && !retriedWithoutRange) {
        headers['Range'] = 'bytes=$resumeOffset-';
      }

      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers.addAll(headers);

      final http.StreamedResponse response;
      try {
        response = await _httpClient.send(request).timeout(_requestTimeout);
      } on TimeoutException catch (e) {
        throw DownloadException(
          'Download request timed out. Tap retry to resume.',
          providerId: source.providerId,
          isNetworkError: true,
          cause: e,
        );
      } on http.ClientException catch (e) {
        throw DownloadException(
          'Connection error during download. Tap retry to resume.',
          providerId: source.providerId,
          isNetworkError: true,
          cause: e,
        );
      }

      final status = response.statusCode;
      if (_isRedirectStatus(status)) {
        await response.stream.drain<void>();
        final location = response.headers['location']?.trim();
        if (location == null || location.isEmpty) {
          throw DownloadException(
            'Download redirect missing Location header (HTTP $status).',
            providerId: source.providerId,
            statusCode: status,
          );
        }
        final nextUri = currentUri.resolve(location);
        if (nextUri.scheme != 'https' && nextUri.scheme != 'http') {
          throw DownloadException(
            'Unsupported redirect scheme "${nextUri.scheme}".',
            providerId: source.providerId,
            statusCode: status,
          );
        }
        currentUri = nextUri;
        continue;
      }

      if (status == 416 && resumeOffset > 0 && !retriedWithoutRange) {
        // Stored partial file length exceeds server resource; restart cleanly.
        await response.stream.drain<void>();
        await storageService.deleteManagedFile(partFile.path);
        resumeOffset = 0;
        retriedWithoutRange = true;
        hop--;
        continue;
      }

      if (status == 401 || status == 403 || status == 410) {
        await response.stream.drain<void>();
        throw DownloadException(
          'Download URL expired or forbidden (HTTP $status).',
          providerId: source.providerId,
          statusCode: status,
          isExpired: true,
        );
      }

      if (status == 404) {
        await response.stream.drain<void>();
        throw DownloadException(
          'Audio file not found on provider (HTTP 404).',
          providerId: source.providerId,
          statusCode: 404,
          isUnavailable: true,
        );
      }

      if (status != 200 && status != 206) {
        await response.stream.drain<void>();
        throw DownloadException(
          'Download failed with HTTP $status.',
          providerId: source.providerId,
          statusCode: status,
          isNetworkError: status == 429 || status >= 500,
        );
      }

      // Reject HTML/JSON error payloads disguised as 200 OK.
      final contentType = (response.headers['content-type'] ?? '')
          .split(';')
          .first
          .trim()
          .toLowerCase();
      if (contentType.startsWith('text/html') ||
          contentType == 'application/json') {
        await response.stream.drain<void>();
        throw DownloadException(
          'Provider returned "$contentType" instead of audio.',
          providerId: source.providerId,
          statusCode: status,
          isUnavailable: true,
        );
      }

      final isPartial = status == 206 && resumeOffset > 0;
      if (!isPartial && resumeOffset > 0) {
        // Server ignored Range header and returned full 200 OK body -> restart cleanly.
        resumeOffset = 0;
      }

      final totalBytes = _extractTotalBytes(
        status: status,
        headers: response.headers,
        resumeOffset: isPartial ? resumeOffset : 0,
        fallbackExpected: source.expectedBytes,
      );

      if (!await partFile.parent.exists()) {
        await partFile.parent.create(recursive: true);
      }

      final sink = partFile.openWrite(
        mode: isPartial ? FileMode.append : FileMode.writeOnly,
      );
      var bytesWritten = isPartial ? resumeOffset : 0;
      var lastReportedBytes = bytesWritten;
      var lastReportAt = DateTime.now();

      try {
        await for (final chunk in response.stream) {
          if (token.cancelRequested) {
            await sink.flush();
            await sink.close();
            return (
              paused: false,
              canceled: true,
              bytesWritten: bytesWritten,
              totalBytes: totalBytes,
            );
          }
          if (token.pauseRequested) {
            await sink.flush();
            await sink.close();
            return (
              paused: true,
              canceled: false,
              bytesWritten: bytesWritten,
              totalBytes: totalBytes,
            );
          }

          sink.add(chunk);
          bytesWritten += chunk.length;

          final now = DateTime.now();
          if (bytesWritten - lastReportedBytes >= progressMinByteDelta ||
              now.difference(lastReportAt) >= progressThrottle) {
            lastReportedBytes = bytesWritten;
            lastReportAt = now;
            await repository.updateProgress(
              trackId: trackId,
              status: DownloadStatus.downloading,
              bytesDownloaded: bytesWritten,
              totalBytes: totalBytes,
              tempFilePath: partFile.path,
            );
          }
        }
        await sink.flush();
      } on FileSystemException catch (e) {
        throw DownloadException(
          'Storage error while saving audio file: ${e.message}',
          providerId: source.providerId,
          cause: e,
        );
      } on TimeoutException catch (e) {
        throw DownloadException(
          'Download timed out while receiving audio. Tap retry to resume.',
          providerId: source.providerId,
          isNetworkError: true,
          cause: e,
        );
      } on http.ClientException catch (e) {
        throw DownloadException(
          'Network interrupted while receiving audio. Tap retry to resume.',
          providerId: source.providerId,
          isNetworkError: true,
          cause: e,
        );
      } finally {
        await sink.close();
      }

      if (token.cancelRequested) {
        return (
          paused: false,
          canceled: true,
          bytesWritten: bytesWritten,
          totalBytes: totalBytes,
        );
      }
      if (token.pauseRequested) {
        return (
          paused: true,
          canceled: false,
          bytesWritten: bytesWritten,
          totalBytes: totalBytes,
        );
      }

      return (
        paused: false,
        canceled: false,
        bytesWritten: bytesWritten,
        totalBytes: totalBytes,
      );
    }

    throw DownloadException(
      'Too many redirects from ${source.providerId}.',
      providerId: source.providerId,
    );
  }

  int? _extractTotalBytes({
    required int status,
    required Map<String, String> headers,
    required int resumeOffset,
    int? fallbackExpected,
  }) {
    if (status == 206) {
      final contentRange = headers['content-range'];
      if (contentRange != null) {
        final slashIdx = contentRange.lastIndexOf('/');
        if (slashIdx != -1) {
          final totalStr = contentRange.substring(slashIdx + 1).trim();
          final parsed = int.tryParse(totalStr);
          if (parsed != null && parsed > 0) return parsed;
        }
      }
    }
    final contentLength = headers['content-length'];
    if (contentLength != null) {
      final parsed = int.tryParse(contentLength.trim());
      if (parsed != null && parsed > 0) {
        return status == 206 ? resumeOffset + parsed : parsed;
      }
    }
    return fallbackExpected;
  }

  Future<void> _handleCanceled(String trackId, String? tempPath) async {
    if (tempPath != null) {
      await storageService.deleteManagedFile(tempPath);
    } else {
      final existing = await repository.getDownload(trackId);
      await storageService.deleteManagedFile(existing?.tempFilePath);
    }
    await repository.markCanceled(trackId);
  }

  Future<String?> _cacheArtworkBestEffort(UiTrack track) async {
    if (track.artworkPath != null &&
        track.artworkPath!.isNotEmpty &&
        File(track.artworkPath!).existsSync()) {
      return track.artworkPath;
    }

    final urlRaw = track.artworkUrl?.trim();
    if (urlRaw == null || urlRaw.isEmpty) return null;
    final parsed = Uri.tryParse(urlRaw);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      return null;
    }

    final cacheKey = 'download_art_${track.canonicalId}';
    try {
      final cached = await artworkCacheService.getCachedArtworkPath(cacheKey);
      if (cached != null) return cached;

      final response = await _httpClient
          .get(parsed)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        return await artworkCacheService.saveArtworkBytes(
          cacheKey,
          response.bodyBytes,
          prune: false,
        );
      }
    } catch (e) {
      debugPrint(
        '[DownloadEngine] Artwork cache skipped for '
        '${redactUriForLogging(parsed)}: $e',
      );
    }
    return null;
  }

  Future<void> _cacheLyricsBestEffort(UiTrack track) async {
    try {
      await metadataRepository.fetchAndCacheLyricsForOffline(
        trackId: track.canonicalId,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
      );
    } catch (e) {
      debugPrint(
        '[DownloadEngine] Offline lyrics fetch skipped for ${track.canonicalId}: $e',
      );
    }
  }

  static bool _isRedirectStatus(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  void dispose() {
    _disposed = true;
    for (final token in _activeTokens.values) {
      token.pauseRequested = true;
    }
    _pendingQueue.clear();
    _queuedIds.clear();
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}
