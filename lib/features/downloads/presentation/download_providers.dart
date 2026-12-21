import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/services/artwork_cache_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/utils/platform_env.dart';
import '../../library/presentation/library_providers.dart';
import '../../metadata/presentation/metadata_providers.dart';
import '../../player/domain/ui_track.dart';
import '../../player/presentation/player_state.dart';
import '../../settings/presentation/settings_providers.dart';
import '../../streaming/presentation/streaming_providers.dart';
import '../data/adapters/audius_download_adapter.dart';
import '../data/adapters/internet_archive_download_adapter.dart';
import '../data/adapters/youtube_music_download_adapter.dart';
import '../data/download_engine.dart';
import '../data/download_repository.dart';
import '../data/download_storage_service.dart';
import '../domain/download_models.dart';
import '../domain/provider_download_adapter.dart';

/// App-private persistent storage service for downloaded audio files.
final downloadStorageServiceProvider = Provider<DownloadStorageService>((ref) {
  return DownloadStorageService();
});

/// Universal provider download adapter registry covering all registered providers.
final downloadAdapterRegistryProvider = Provider<DownloadAdapterRegistry>((
  ref,
) {
  final youtubeMusic = ref.watch(youtubeMusicProviderAdapterProvider);
  final audius = ref.watch(audiusProviderAdapterProvider);
  final archive = ref.watch(internetArchiveProviderAdapterProvider);
  final archiveHttpClient = http.Client();
  ref.onDispose(archiveHttpClient.close);

  return DownloadAdapterRegistry(
    adapters: [
      YouTubeMusicDownloadAdapter(provider: youtubeMusic),
      AudiusDownloadAdapter(provider: audius),
      InternetArchiveDownloadAdapter(
        provider: archive,
        httpClient: archiveHttpClient,
        qualityProvider: () => ref.read(settingsProvider).downloadQuality,
      ),
    ],
  );
});

/// Database-backed repository for download records and reconciliation.
final downloadRepositoryProvider = Provider<DownloadRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final storage = ref.watch(downloadStorageServiceProvider);
  return DownloadRepository(database: db, storageService: storage);
});

/// Singleton download engine managing transfers, integrity verification,
/// artwork caching, and offline lyrics persistence.
final downloadEngineProvider = Provider<DownloadEngine>((ref) {
  final adapters = ref.watch(downloadAdapterRegistryProvider);
  final repo = ref.watch(downloadRepositoryProvider);
  final storage = ref.watch(downloadStorageServiceProvider);
  final metadataRepo = ref.watch(metadataRepositoryProvider);

  final engine = DownloadEngine(
    adapterRegistry: adapters,
    repository: repo,
    storageService: storage,
    metadataRepository: metadataRepo,
    artworkCacheService: const ArtworkCacheService(),
    wifiOnlyCheck: () => ref.read(settingsProvider).wifiOnlyDownloads,
    isOnWifiCheck: () async {
      final result = await ref
          .read(connectivityProvider.notifier)
          .refresh(force: false);
      return result.isWifi;
    },
  );
  ref.onDispose(engine.dispose);
  return engine;
});

bool _recordsEquivalent(DownloadedTrackRecord a, DownloadedTrackRecord b) {
  return a.trackId == b.trackId &&
      a.status == b.status &&
      a.title == b.title &&
      a.artist == b.artist &&
      a.album == b.album &&
      a.audioFormat == b.audioFormat &&
      a.fileExtension == b.fileExtension &&
      a.localFilePath == b.localFilePath &&
      a.tempFilePath == b.tempFilePath &&
      a.artworkPath == b.artworkPath &&
      a.artworkUrl == b.artworkUrl &&
      a.bytesDownloaded == b.bytesDownloaded &&
      a.totalBytes == b.totalBytes &&
      a.fileSizeBytes == b.fileSizeBytes &&
      a.errorMessage == b.errorMessage &&
      a.downloadedAt == b.downloadedAt &&
      a.updatedAt == b.updatedAt;
}

List<DownloadedTrackRecord> _reuseListIfEquivalent(
  List<DownloadedTrackRecord> previous,
  List<DownloadedTrackRecord> next,
) {
  if (previous.length != next.length) {
    return List.unmodifiable(next);
  }
  for (var i = 0; i < next.length; i++) {
    if (!_recordsEquivalent(previous[i], next[i])) {
      return List.unmodifiable(next);
    }
  }
  return previous;
}

/// Immutable reactive snapshot of all download records and storage stats.
@immutable
class DownloadsState {
  const DownloadsState({
    this.records = const [],
    this.recordsById = const {},
    this.completedRecords = const [],
    this.downloadingRecords = const [],
    this.queuedRecords = const [],
    this.failedRecords = const [],
    this.activeRecords = const [],
    this.stats = const DownloadsStats(),
    this.isInitialized = false,
  });

  final List<DownloadedTrackRecord> records;
  final Map<String, DownloadedTrackRecord> recordsById;
  final List<DownloadedTrackRecord> completedRecords;
  final List<DownloadedTrackRecord> downloadingRecords;
  final List<DownloadedTrackRecord> queuedRecords;
  final List<DownloadedTrackRecord> failedRecords;
  final List<DownloadedTrackRecord> activeRecords;
  final DownloadsStats stats;
  final bool isInitialized;

  DownloadedTrackRecord? recordFor(String trackId) => recordsById[trackId];

  DownloadStatus statusFor(String trackId) =>
      recordsById[trackId]?.status ?? DownloadStatus.notDownloaded;

  bool isDownloaded(String trackId) =>
      recordsById[trackId]?.status == DownloadStatus.completed;

  DownloadsState copyWith({
    List<DownloadedTrackRecord>? records,
    Map<String, DownloadedTrackRecord>? recordsById,
    List<DownloadedTrackRecord>? completedRecords,
    List<DownloadedTrackRecord>? downloadingRecords,
    List<DownloadedTrackRecord>? queuedRecords,
    List<DownloadedTrackRecord>? failedRecords,
    List<DownloadedTrackRecord>? activeRecords,
    DownloadsStats? stats,
    bool? isInitialized,
  }) {
    return DownloadsState(
      records: records ?? this.records,
      recordsById: recordsById ?? this.recordsById,
      completedRecords: completedRecords ?? this.completedRecords,
      downloadingRecords: downloadingRecords ?? this.downloadingRecords,
      queuedRecords: queuedRecords ?? this.queuedRecords,
      failedRecords: failedRecords ?? this.failedRecords,
      activeRecords: activeRecords ?? this.activeRecords,
      stats: stats ?? this.stats,
      isInitialized: isInitialized ?? this.isInitialized,
    );
  }
}

/// Central Riverpod notifier governing offline downloads state and actions.
class DownloadManagerNotifier extends Notifier<DownloadsState> {
  static const Duration _diskStatsThrottle = Duration(seconds: 2);

  DownloadRepository get _repo => ref.read(downloadRepositoryProvider);
  DownloadEngine get _engine => ref.read(downloadEngineProvider);
  DownloadAdapterRegistry get _adapters =>
      ref.read(downloadAdapterRegistryProvider);

  StreamSubscription<List<DownloadedTrackRecord>>? _subscription;
  bool _reconciled = false;
  DateTime? _lastDiskStatsScan;
  String _lastStructuralSignature = '';
  bool _diskStatsInFlight = false;
  bool _diskStatsPending = false;

  @override
  DownloadsState build() {
    final repo = ref.watch(downloadRepositoryProvider);
    _subscription?.cancel();
    _subscription = null;
    _lastDiskStatsScan = null;
    _lastStructuralSignature = '';
    _diskStatsInFlight = false;
    _diskStatsPending = false;

    if (!isFlutterTest) {
      _subscription = repo.watchAllDownloads().listen((records) {
        if (!ref.mounted) return;
        final needsDiskScan = _applyRecords(records);
        if (needsDiskScan) {
          unawaited(_refreshStats());
        }
      });
    } else {
      unawaited(_refreshFromRepo());
    }

    ref.onDispose(() {
      _subscription?.cancel();
      _subscription = null;
    });

    if (!_reconciled && !isFlutterTest) {
      _reconciled = true;
      unawaited(reconcile());
    }

    return const DownloadsState();
  }

  String _structuralSignature(List<DownloadedTrackRecord> records) {
    final parts =
        records
            .map(
              (r) =>
                  '${r.trackId}|${r.status.index}|${r.fileSizeBytes}|'
                  '${r.tempFilePath != null ? 1 : 0}|${r.localFilePath != null ? 1 : 0}',
            )
            .toList()
          ..sort();
    return parts.join(';');
  }

  bool _applyRecords(
    List<DownloadedTrackRecord> records, {
    DownloadsStats? diskStats,
  }) {
    final map = <String, DownloadedTrackRecord>{};
    final completed = <DownloadedTrackRecord>[];
    final downloading = <DownloadedTrackRecord>[];
    final queued = <DownloadedTrackRecord>[];
    final failed = <DownloadedTrackRecord>[];
    final active = <DownloadedTrackRecord>[];

    var activeCount = 0;
    var pausedCount = 0;

    for (final r in records) {
      map[r.trackId] = r;
      switch (r.status) {
        case DownloadStatus.completed:
          completed.add(r);
        case DownloadStatus.downloading:
          downloading.add(r);
          active.add(r);
          activeCount++;
        case DownloadStatus.paused:
          downloading.add(r);
          active.add(r);
          pausedCount++;
        case DownloadStatus.queued:
          queued.add(r);
          active.add(r);
          activeCount++;
        case DownloadStatus.failed:
          failed.add(r);
        case DownloadStatus.canceled:
        case DownloadStatus.notDownloaded:
        case DownloadStatus.unavailable:
          break;
      }
    }

    queued.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final prev = state;
    final nextStats =
        diskStats ??
        DownloadsStats(
          completedCount: completed.length,
          activeCount: activeCount,
          failedCount: failed.length,
          pausedCount: pausedCount,
          totalBytes: prev.stats.totalBytes,
          tempBytes: prev.stats.tempBytes,
        );

    final signature = _structuralSignature(records);
    final signatureChanged = signature != _lastStructuralSignature;
    _lastStructuralSignature = signature;

    state = DownloadsState(
      records: _reuseListIfEquivalent(prev.records, records),
      recordsById: Map.unmodifiable(map),
      completedRecords: _reuseListIfEquivalent(
        prev.completedRecords,
        completed,
      ),
      downloadingRecords: _reuseListIfEquivalent(
        prev.downloadingRecords,
        downloading,
      ),
      queuedRecords: _reuseListIfEquivalent(prev.queuedRecords, queued),
      failedRecords: _reuseListIfEquivalent(prev.failedRecords, failed),
      activeRecords: _reuseListIfEquivalent(prev.activeRecords, active),
      stats: nextStats,
      isInitialized: true,
    );

    if (diskStats != null) return false;
    final lastScan = _lastDiskStatsScan;
    return signatureChanged ||
        lastScan == null ||
        DateTime.now().difference(lastScan) >= _diskStatsThrottle;
  }

  Future<void> _refreshFromRepo() async {
    try {
      final records = await _repo.getAllDownloads();
      final stats = await _repo.computeStats();
      _lastDiskStatsScan = DateTime.now();
      if (!ref.mounted) return;
      _applyRecords(records, diskStats: stats);
    } catch (_) {}
  }

  Future<void> _refreshStats({bool force = false}) async {
    if (_diskStatsInFlight) {
      if (force) {
        _diskStatsPending = true;
      }
      return;
    }
    _diskStatsInFlight = true;
    try {
      final stats = await _repo.computeStats();
      _lastDiskStatsScan = DateTime.now();
      if (!ref.mounted) return;
      final current = state.stats;
      final changed =
          stats.completedCount != current.completedCount ||
          stats.activeCount != current.activeCount ||
          stats.failedCount != current.failedCount ||
          stats.pausedCount != current.pausedCount ||
          stats.totalBytes != current.totalBytes ||
          stats.tempBytes != current.tempBytes;
      if (changed) {
        state = state.copyWith(stats: stats);
      }
    } catch (_) {
    } finally {
      _diskStatsInFlight = false;
      if (_diskStatsPending && ref.mounted) {
        _diskStatsPending = false;
        unawaited(_refreshStats(force: true));
      }
    }
  }

  DownloadEligibility checkEligibility(UiTrack track) =>
      _adapters.checkEligibility(track);

  Future<void> downloadTrack(UiTrack track, {bool forceRefresh = false}) async {
    await _engine.enqueueDownload(track, forceRefresh: forceRefresh);
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> pauseDownload(String trackId) async {
    await _engine.pauseDownload(trackId);
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> resumeDownload(String trackId) async {
    await _engine.resumeDownload(trackId);
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> retryDownload(String trackId) async {
    await _engine.retryDownload(trackId);
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> cancelDownload(String trackId) async {
    await _engine.cancelDownload(trackId);
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> _stopIfCurrentlyPlaying(Set<String> trackIds) async {
    if (trackIds.isEmpty) return;
    try {
      final activeTrack = ref.read(playerProvider).track;
      if (activeTrack != null && trackIds.contains(activeTrack.canonicalId)) {
        await ref.read(playerProvider.notifier).clearQueue();
      }
    } catch (_) {}
  }

  Future<int> downloadTracks(List<UiTrack> tracks) async {
    final count = await _engine.enqueueTracks(tracks);
    if (isFlutterTest) await _refreshFromRepo();
    return count;
  }

  Future<void> pauseAllDownloads() async {
    await _engine.pauseAll();
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> resumeAllDownloads() async {
    await _engine.resumeAll();
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> clearPendingQueue() async {
    await _engine.clearPendingQueue();
    if (isFlutterTest) await _refreshFromRepo();
  }

  void promoteQueuedTrack(String trackId) {
    if (_engine.promoteQueuedTrack(trackId)) {
      final promoted = state.recordsById[trackId];
      if (promoted != null) {
        final others = state.records.where((r) => r.trackId != trackId);
        final updatedRecord = promoted.copyWith(updatedAt: DateTime.now());
        final updated = [updatedRecord, ...others];
        final otherQueued = state.queuedRecords.where(
          (r) => r.trackId != trackId,
        );
        state = state.copyWith(
          records: List.unmodifiable(updated),
          recordsById: Map.unmodifiable({
            ...state.recordsById,
            trackId: updatedRecord,
          }),
          queuedRecords: List.unmodifiable([updatedRecord, ...otherQueued]),
        );
      }
    }
  }

  Future<void> retryAllFailedDownloads() async {
    await _engine.retryAllFailed();
    if (isFlutterTest) await _refreshFromRepo();
  }

  Future<void> removeDownloadsForTracks(List<UiTrack> tracks) async {
    final ids = tracks.map((t) => t.canonicalId).toSet().toList();
    await deleteDownloads(ids);
  }

  Future<void> deleteDownload(String trackId) async {
    await _stopIfCurrentlyPlaying({trackId});
    await _engine.cancelDownload(trackId);
    await _repo.deleteDownload(trackId);
    if (isFlutterTest) {
      await _refreshFromRepo();
    } else {
      await _refreshStats(force: true);
    }
  }

  Future<void> deleteDownloads(List<String> trackIds) async {
    if (trackIds.isEmpty) return;
    await _stopIfCurrentlyPlaying(trackIds.toSet());
    for (final id in trackIds) {
      await _engine.cancelDownload(id);
    }
    await _repo.deleteDownloads(trackIds);
    if (isFlutterTest) {
      await _refreshFromRepo();
    } else {
      await _refreshStats(force: true);
    }
  }

  Future<int> clearCompletedDownloads() async {
    final completedIds = state.completedRecords.map((r) => r.trackId).toSet();
    await _stopIfCurrentlyPlaying(completedIds);
    final removed = await _repo.clearCompletedDownloads();
    if (isFlutterTest) {
      await _refreshFromRepo();
    } else {
      await _refreshStats(force: true);
    }
    return removed;
  }

  Future<int> clearTempFiles() async {
    final removed = await _repo.clearOrphanTempFiles();
    await _refreshStats(force: true);
    return removed;
  }

  Future<void> reconcile() async {
    try {
      await _repo.reconcileOnStartup(activeInFlightIds: _engine.activeTrackIds);
      if (isFlutterTest) {
        await _refreshFromRepo();
      } else {
        await _refreshStats(force: true);
      }
    } catch (e) {
      debugPrint('[DownloadManagerNotifier] reconcile error: $e');
    }
  }
}

final downloadsProvider =
    NotifierProvider<DownloadManagerNotifier, DownloadsState>(
      DownloadManagerNotifier.new,
    );

/// Scoped selector returning the [DownloadedTrackRecord] for a single track ID.
final trackDownloadRecordProvider =
    Provider.family<DownloadedTrackRecord?, String>((ref, trackId) {
      return ref.watch(downloadsProvider.select((s) => s.recordsById[trackId]));
    });

/// Scoped selector returning the [DownloadStatus] for a single track ID.
final trackDownloadStatusProvider = Provider.family<DownloadStatus, String>((
  ref,
  trackId,
) {
  return ref.watch(
    downloadsProvider.select(
      (s) => s.recordsById[trackId]?.status ?? DownloadStatus.notDownloaded,
    ),
  );
});

/// Scoped selector for completed downloaded records.
final completedDownloadsProvider = Provider<List<DownloadedTrackRecord>>((ref) {
  return ref.watch(downloadsProvider.select((s) => s.completedRecords));
});

/// Scoped selector for download storage summary statistics.
final downloadsStatsProvider = Provider<DownloadsStats>((ref) {
  return ref.watch(downloadsProvider.select((s) => s.stats));
});
