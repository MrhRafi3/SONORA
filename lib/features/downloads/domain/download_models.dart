import 'package:material_ui/material_ui.dart';
import '../../player/domain/media_source_ref.dart';
import '../../player/domain/ui_track.dart';

/// Persistent lifecycle states for an offline audio download.
enum DownloadStatus {
  notDownloaded,
  queued,
  downloading,
  paused,
  completed,
  failed,
  canceled,
  unavailable;

  String toDbValue() => switch (this) {
    DownloadStatus.notDownloaded => 'not_downloaded',
    DownloadStatus.queued => 'queued',
    DownloadStatus.downloading => 'downloading',
    DownloadStatus.paused => 'paused',
    DownloadStatus.completed => 'completed',
    DownloadStatus.failed => 'failed',
    DownloadStatus.canceled => 'canceled',
    DownloadStatus.unavailable => 'unavailable',
  };

  static DownloadStatus fromDbValue(String? raw) => switch (raw) {
    'queued' => DownloadStatus.queued,
    'downloading' => DownloadStatus.downloading,
    'paused' => DownloadStatus.paused,
    'completed' => DownloadStatus.completed,
    'failed' => DownloadStatus.failed,
    'canceled' => DownloadStatus.canceled,
    'unavailable' => DownloadStatus.unavailable,
    _ => DownloadStatus.notDownloaded,
  };

  bool get isActive =>
      this == DownloadStatus.queued || this == DownloadStatus.downloading;
  bool get isCompleted => this == DownloadStatus.completed;
  bool get isFailed => this == DownloadStatus.failed;
  bool get isPaused => this == DownloadStatus.paused;
}

/// Browsing modes in the dedicated Downloads library.
enum DownloadsBrowseMode { songs, artists, albums }

/// Sorting options for downloaded songs.
enum DownloadsSortOrder { recentlyDownloaded, title, artist, downloadDate }

/// Provider eligibility report for downloading a specific [UiTrack].
@immutable
class DownloadEligibility {
  const DownloadEligibility({
    required this.isEligible,
    required this.providerId,
    this.supportedFormats = const [],
    this.reason,
    this.attributionUrl,
    this.licenseInfo,
  });

  const DownloadEligibility.eligible({
    required this.providerId,
    this.supportedFormats = const [],
    this.attributionUrl,
    this.licenseInfo,
  }) : isEligible = true,
       reason = null;

  const DownloadEligibility.unavailable({
    required this.providerId,
    required this.reason,
    this.supportedFormats = const [],
  }) : isEligible = false,
       attributionUrl = null,
       licenseInfo = null;

  final bool isEligible;
  final String providerId;
  final List<String> supportedFormats;
  final String? reason;
  final String? attributionUrl;
  final String? licenseInfo;
}

/// Resolved downloadable audio endpoint metadata. Never persisted to disk.
@immutable
class ResolvedDownloadSource {
  ResolvedDownloadSource({
    required this.uri,
    Map<String, String>? headers,
    this.expiresAt,
    this.contentType,
    required this.fileExtension,
    required this.audioFormat,
    this.expectedBytes,
    required this.providerId,
    this.licenseInfo,
    this.attributionUrl,
    this.supportsRange = true,
  }) : headers = headers != null ? Map.unmodifiable(headers) : null;

  final Uri uri;
  final Map<String, String>? headers;
  final DateTime? expiresAt;
  final String? contentType;
  final String fileExtension;
  final String audioFormat;
  final int? expectedBytes;
  final String providerId;
  final String? licenseInfo;
  final String? attributionUrl;
  final bool supportsRange;

  bool isExpired({
    DateTime? now,
    Duration safetyMargin = const Duration(seconds: 30),
  }) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    final effectiveNow = now ?? DateTime.now();
    return !effectiveNow.add(safetyMargin).isBefore(expiry);
  }
}

/// Typed exception thrown during download source resolution or transfer.
class DownloadException implements Exception {
  const DownloadException(
    this.message, {
    this.providerId,
    this.statusCode,
    this.isNetworkError = false,
    this.isExpired = false,
    this.isUnavailable = false,
    this.cause,
  });

  final String message;
  final String? providerId;
  final int? statusCode;
  final bool isNetworkError;
  final bool isExpired;
  final bool isUnavailable;
  final Object? cause;

  @override
  String toString() => message;
}

/// Immutable domain model representing a downloaded (or in-progress) track.
@immutable
class DownloadedTrackRecord {
  const DownloadedTrackRecord({
    required this.trackId,
    required this.providerId,
    required this.externalId,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.audioFormat,
    required this.fileExtension,
    this.sampleRate = '44.1 kHz',
    this.bitDepth = 'Offline',
    this.licenseInfo,
    this.attributionUrl,
    required this.status,
    this.localFilePath,
    this.tempFilePath,
    this.artworkPath,
    this.artworkUrl,
    this.bytesDownloaded = 0,
    this.totalBytes,
    this.fileSizeBytes = 0,
    this.errorMessage,
    required this.createdAt,
    required this.updatedAt,
    this.downloadedAt,
  });

  final String trackId;
  final String providerId;
  final String externalId;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String audioFormat;
  final String fileExtension;
  final String sampleRate;
  final String bitDepth;
  final String? licenseInfo;
  final String? attributionUrl;
  final DownloadStatus status;
  final String? localFilePath;
  final String? tempFilePath;
  final String? artworkPath;
  final String? artworkUrl;
  final int bytesDownloaded;
  final int? totalBytes;
  final int fileSizeBytes;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? downloadedAt;

  bool get isComplete =>
      status == DownloadStatus.completed &&
      localFilePath != null &&
      localFilePath!.isNotEmpty;

  bool get isActive => status.isActive;

  double? get progress {
    if (isComplete) return 1.0;
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (bytesDownloaded / total).clamp(0.0, 1.0);
  }

  int get effectiveBytes => fileSizeBytes > 0 ? fileSizeBytes : bytesDownloaded;

  String get formattedFileSize => formatStorageBytes(effectiveBytes);

  String get formattedProgressSize {
    final downloaded = formatStorageBytes(bytesDownloaded);
    final total = totalBytes;
    if (total != null && total > 0) {
      return '$downloaded / ${formatStorageBytes(total)}';
    }
    return downloaded;
  }

  /// Projects this record into a [UiTrack] preserving canonical identity,
  /// provider attribution, and preferring local file & artwork paths.
  UiTrack toUiTrack() {
    return UiTrack(
      id: trackId,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      audioFormat: audioFormat,
      sampleRate: sampleRate,
      bitDepth: bitDepth,
      filePath: isComplete ? localFilePath : null,
      sourceUri: null,
      artworkPath: artworkPath,
      artworkUrl: artworkUrl,
      providerId: providerId,
      externalId: externalId,
      licenseInfo: licenseInfo,
      attributionUrl: attributionUrl,
      sourceRef: RemoteMediaSource(
        providerId: providerId,
        externalId: externalId,
      ),
    );
  }

  DownloadedTrackRecord copyWith({
    DownloadStatus? status,
    String? localFilePath,
    String? tempFilePath,
    String? artworkPath,
    String? artworkUrl,
    String? audioFormat,
    String? fileExtension,
    int? bytesDownloaded,
    int? totalBytes,
    int? fileSizeBytes,
    String? errorMessage,
    DateTime? updatedAt,
    DateTime? downloadedAt,
    bool clearError = false,
  }) {
    return DownloadedTrackRecord(
      trackId: trackId,
      providerId: providerId,
      externalId: externalId,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      audioFormat: audioFormat ?? this.audioFormat,
      fileExtension: fileExtension ?? this.fileExtension,
      sampleRate: sampleRate,
      bitDepth: bitDepth,
      licenseInfo: licenseInfo,
      attributionUrl: attributionUrl,
      status: status ?? this.status,
      localFilePath: localFilePath ?? this.localFilePath,
      tempFilePath: tempFilePath ?? this.tempFilePath,
      artworkPath: artworkPath ?? this.artworkPath,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      bytesDownloaded: bytesDownloaded ?? this.bytesDownloaded,
      totalBytes: totalBytes ?? this.totalBytes,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      downloadedAt: downloadedAt ?? this.downloadedAt,
    );
  }
}

/// Summary statistics for offline downloads storage.
@immutable
class DownloadsStats {
  const DownloadsStats({
    this.completedCount = 0,
    this.activeCount = 0,
    this.failedCount = 0,
    this.pausedCount = 0,
    this.totalBytes = 0,
    this.tempBytes = 0,
  });

  final int completedCount;
  final int activeCount;
  final int failedCount;
  final int pausedCount;
  final int totalBytes;
  final int tempBytes;

  String get formattedStorageSize => formatStorageBytes(totalBytes);
  String get formattedTempSize => formatStorageBytes(tempBytes);
}

/// Formats raw byte count into human-readable KB / MB / GB string.
String formatStorageBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
