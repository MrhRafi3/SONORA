/// Semantic version representation supporting tags like `v1.0.2`, `1.0.2+3`,
/// and prereleases like `1.0.2-beta.1`.
class SemanticVersion implements Comparable<SemanticVersion> {
  const SemanticVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease = const <String>[],
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;

  bool get isPreRelease => preRelease.isNotEmpty;

  /// Parses a semantic version string, returning `null` if invalid.
  static SemanticVersion? tryParse(String raw) {
    var normalized = raw.trim();
    if (normalized.isEmpty) return null;
    if (normalized.startsWith('v') || normalized.startsWith('V')) {
      normalized = normalized.substring(1);
    }
    final plusIndex = normalized.indexOf('+');
    if (plusIndex != -1) {
      normalized = normalized.substring(0, plusIndex);
    }

    var preReleaseParts = const <String>[];
    final dashIndex = normalized.indexOf('-');
    if (dashIndex != -1) {
      final preRaw = normalized.substring(dashIndex + 1).trim();
      if (preRaw.isEmpty) return null;
      preReleaseParts = preRaw
          .split('.')
          .where((part) => part.isNotEmpty)
          .toList(growable: false);
      normalized = normalized.substring(0, dashIndex);
    }

    final segments = normalized.split('.');
    if (segments.length < 2 || segments.length > 3) return null;

    final major = int.tryParse(segments[0]);
    final minor = int.tryParse(segments[1]);
    final patch = segments.length == 3 ? int.tryParse(segments[2]) : 0;
    if (major == null || minor == null || patch == null) return null;
    if (major < 0 || minor < 0 || patch < 0) return null;

    return SemanticVersion(
      major: major,
      minor: minor,
      patch: patch,
      preRelease: preReleaseParts,
    );
  }

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    if (preRelease.isEmpty && other.preRelease.isEmpty) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;

    final minLen = preRelease.length < other.preRelease.length
        ? preRelease.length
        : other.preRelease.length;
    for (var i = 0; i < minLen; i++) {
      final a = preRelease[i];
      final b = other.preRelease[i];
      final aNum = int.tryParse(a);
      final bNum = int.tryParse(b);
      if (aNum != null && bNum != null) {
        final cmp = aNum.compareTo(bNum);
        if (cmp != 0) return cmp;
      } else if (aNum != null) {
        return -1;
      } else if (bNum != null) {
        return 1;
      } else {
        final cmp = a.compareTo(b);
        if (cmp != 0) return cmp;
      }
    }
    return preRelease.length.compareTo(other.preRelease.length);
  }

  bool operator >(SemanticVersion other) => compareTo(other) > 0;
  bool operator <(SemanticVersion other) => compareTo(other) < 0;
  bool operator >=(SemanticVersion other) => compareTo(other) >= 0;
  bool operator <=(SemanticVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SemanticVersion && compareTo(other) == 0;
  }

  @override
  int get hashCode =>
      Object.hash(major, minor, patch, Object.hashAll(preRelease));

  @override
  String toString() {
    final base = '$major.$minor.$patch';
    return preRelease.isEmpty ? base : '$base-${preRelease.join('.')}';
  }
}

/// Asset attached to a GitHub Release.
class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  final String name;
  final String downloadUrl;
  final int sizeBytes;
}

/// Parsed metadata for a published stable GitHub Release.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.releaseNotes,
    required this.htmlUrl,
    required this.isDraft,
    required this.isPrerelease,
    required this.publishedAt,
    required this.assets,
    required this.selectedApk,
    required this.selectedAbiLabel,
    required this.checksumAsset,
  });

  final String tagName;
  final SemanticVersion version;
  final String title;
  final String releaseNotes;
  final String htmlUrl;
  final bool isDraft;
  final bool isPrerelease;
  final DateTime? publishedAt;
  final List<ReleaseAsset> assets;
  final ReleaseAsset? selectedApk;
  final String selectedAbiLabel;
  final ReleaseAsset? checksumAsset;
}

/// Current stage of the in-app update lifecycle.
enum UpdateStage {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  awaitingPermission,
  installing,
  error,
}

/// Typed update error codes for user-friendly messaging and testing.
enum UpdateErrorKind {
  offline,
  timeout,
  rateLimited,
  serverError,
  noCompatibleApk,
  checksumMissing,
  checksumMismatch,
  downloadCancelled,
  downloadFailed,
  installPermissionDenied,
  installFailed,
}

class UpdateException implements Exception {
  const UpdateException(this.kind, this.message);

  final UpdateErrorKind kind;
  final String message;

  @override
  String toString() => 'UpdateException($kind): $message';
}

/// Immutable state for [UpdateNotifier].
class UpdateState {
  const UpdateState({
    this.stage = UpdateStage.idle,
    this.installedVersion = '1.0.3',
    this.installedBuildNumber = 4,
    this.supportedAbis = const <String>[],
    this.availableRelease,
    this.dismissedVersion,
    this.lastCheckedAt,
    this.downloadReceivedBytes = 0,
    this.downloadTotalBytes = 0,
    this.downloadedApkPath,
    this.statusMessage,
    this.errorMessage,
    this.installerLaunched = false,
  });

  final UpdateStage stage;
  final String installedVersion;
  final int installedBuildNumber;
  final List<String> supportedAbis;
  final AppReleaseInfo? availableRelease;
  final String? dismissedVersion;
  final DateTime? lastCheckedAt;
  final int downloadReceivedBytes;
  final int downloadTotalBytes;
  final String? downloadedApkPath;
  final String? statusMessage;
  final String? errorMessage;
  final bool installerLaunched;

  double? get downloadProgress {
    if (downloadTotalBytes <= 0) return null;
    return (downloadReceivedBytes / downloadTotalBytes).clamp(0.0, 1.0);
  }

  bool get isBusy =>
      stage == UpdateStage.checking ||
      stage == UpdateStage.downloading ||
      stage == UpdateStage.verifying;

  /// True when an update is available and has not been dismissed with "Later".
  bool get shouldPromptDialog =>
      stage == UpdateStage.available &&
      availableRelease != null &&
      availableRelease!.tagName != dismissedVersion;

  static const _sentinel = Object();

  UpdateState copyWith({
    UpdateStage? stage,
    String? installedVersion,
    int? installedBuildNumber,
    List<String>? supportedAbis,
    Object? availableRelease = _sentinel,
    Object? dismissedVersion = _sentinel,
    Object? lastCheckedAt = _sentinel,
    int? downloadReceivedBytes,
    int? downloadTotalBytes,
    Object? downloadedApkPath = _sentinel,
    Object? statusMessage = _sentinel,
    Object? errorMessage = _sentinel,
    bool? installerLaunched,
  }) {
    return UpdateState(
      stage: stage ?? this.stage,
      installedVersion: installedVersion ?? this.installedVersion,
      installedBuildNumber: installedBuildNumber ?? this.installedBuildNumber,
      supportedAbis: supportedAbis ?? this.supportedAbis,
      availableRelease: identical(availableRelease, _sentinel)
          ? this.availableRelease
          : availableRelease as AppReleaseInfo?,
      dismissedVersion: identical(dismissedVersion, _sentinel)
          ? this.dismissedVersion
          : dismissedVersion as String?,
      lastCheckedAt: identical(lastCheckedAt, _sentinel)
          ? this.lastCheckedAt
          : lastCheckedAt as DateTime?,
      downloadReceivedBytes:
          downloadReceivedBytes ?? this.downloadReceivedBytes,
      downloadTotalBytes: downloadTotalBytes ?? this.downloadTotalBytes,
      downloadedApkPath: identical(downloadedApkPath, _sentinel)
          ? this.downloadedApkPath
          : downloadedApkPath as String?,
      statusMessage: identical(statusMessage, _sentinel)
          ? this.statusMessage
          : statusMessage as String?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      installerLaunched: installerLaunched ?? this.installerLaunched,
    );
  }
}
