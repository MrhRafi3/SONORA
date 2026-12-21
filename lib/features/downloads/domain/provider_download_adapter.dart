import '../../player/domain/media_source_ref.dart';
import '../../player/domain/stream_url_resolver.dart';
import '../../player/domain/ui_track.dart';
import 'download_models.dart';

/// Safe allowlist of downloadable audio file extensions.
const Set<String> kAllowedAudioExtensions = {
  'mp3',
  'm4a',
  'mp4',
  'aac',
  'flac',
  'ogg',
  'opus',
  'webm',
  'wav',
};

/// Derives a safe, whitelisted audio file extension from MIME [contentType]
/// and/or the resolved [uri] path.
String extensionFromContentType(
  String? contentType,
  Uri uri, {
  String fallback = 'm4a',
}) {
  final normalized = (contentType ?? '').split(';').first.trim().toLowerCase();
  final fromMime = switch (normalized) {
    'audio/mpeg' || 'audio/mp3' => 'mp3',
    'audio/mp4' || 'audio/m4a' || 'audio/x-m4a' => 'm4a',
    'audio/aac' || 'audio/aacp' => 'aac',
    'audio/flac' || 'audio/x-flac' => 'flac',
    'audio/ogg' || 'application/ogg' => 'ogg',
    'audio/opus' => 'opus',
    'audio/webm' || 'video/webm' => 'webm',
    'audio/wav' || 'audio/x-wav' || 'audio/wave' => 'wav',
    _ => null,
  };
  if (fromMime != null && kAllowedAudioExtensions.contains(fromMime)) {
    return fromMime;
  }

  final pathLower = uri.path.toLowerCase();
  final dotIdx = pathLower.lastIndexOf('.');
  if (dotIdx != -1 && dotIdx < pathLower.length - 1) {
    final ext = pathLower.substring(dotIdx + 1);
    if (kAllowedAudioExtensions.contains(ext)) {
      return ext;
    }
  }

  return kAllowedAudioExtensions.contains(fallback) ? fallback : 'm4a';
}

/// Converts a file extension (e.g. `'flac'`) into a display format label.
String formatLabelFromExtension(String extension) {
  return switch (extension.toLowerCase()) {
    'm4a' || 'mp4' => 'M4A',
    'mp3' => 'MP3',
    'flac' => 'FLAC',
    'ogg' => 'OGG',
    'opus' => 'OPUS',
    'webm' => 'WEBM',
    'aac' => 'AAC',
    'wav' => 'WAV',
    _ => extension.toUpperCase(),
  };
}

/// Contract implemented by each music provider to expose download eligibility
/// and legitimate downloadable audio endpoint resolution.
abstract class ProviderDownloadAdapter {
  /// Stable provider identifier matching [MusicCatalogProvider.providerId].
  String get providerId;

  /// Human-readable provider display name.
  String get displayName;

  /// Audio container/codec formats this provider may deliver.
  List<String> get supportedFormats;

  /// Evaluates whether [track] can be downloaded from this provider.
  DownloadEligibility checkEligibility(UiTrack track);

  /// Resolves a downloadable audio source for [track].
  ///
  /// Throws [DownloadException] if the track is unavailable, restricted,
  /// expired, or the network request fails.
  Future<ResolvedDownloadSource> resolveDownloadSource(
    UiTrack track, {
    bool forceRefresh = false,
  });
}

/// Registry routing download eligibility and resolution requests across all
/// registered [ProviderDownloadAdapter]s with strict per-provider fault isolation.
class DownloadAdapterRegistry {
  DownloadAdapterRegistry({
    Iterable<ProviderDownloadAdapter> adapters = const [],
  }) : _adapters = Map.unmodifiable({
         for (final adapter in adapters) adapter.providerId: adapter,
       });

  final Map<String, ProviderDownloadAdapter> _adapters;

  /// Returns all registered provider IDs.
  Iterable<String> get providerIds => _adapters.keys;

  /// Returns whether an adapter is registered for [providerId].
  bool hasAdapter(String providerId) => _adapters.containsKey(providerId);

  /// Evaluates download eligibility for [track] without throwing.
  DownloadEligibility checkEligibility(UiTrack track) {
    if (track.isLiveStream) {
      return DownloadEligibility.unavailable(
        providerId: track.providerId ?? 'unknown',
        reason: 'Live streams cannot be downloaded for offline playback.',
      );
    }

    if (!track.isRemote) {
      return const DownloadEligibility.unavailable(
        providerId: 'local',
        reason: 'Track is already stored locally on this device.',
      );
    }

    final ref = track.effectiveSourceRef;
    if (ref is! RemoteMediaSource) {
      return DownloadEligibility.unavailable(
        providerId: track.providerId ?? 'unknown',
        reason: 'Track has no remote download identity.',
      );
    }

    final adapter = _adapters[ref.providerId];
    if (adapter == null) {
      return DownloadEligibility.unavailable(
        providerId: ref.providerId,
        reason: 'Downloads are not supported for provider "${ref.providerId}".',
      );
    }

    try {
      return adapter.checkEligibility(track);
    } catch (e) {
      return DownloadEligibility.unavailable(
        providerId: ref.providerId,
        reason: 'Unable to check download availability: $e',
      );
    }
  }

  /// Resolves a downloadable source using the provider's adapter.
  ///
  /// Errors from one provider are normalized into [DownloadException] and never
  /// affect other providers.
  Future<ResolvedDownloadSource> resolve(
    UiTrack track, {
    bool forceRefresh = false,
  }) async {
    final eligibility = checkEligibility(track);
    if (!eligibility.isEligible) {
      throw DownloadException(
        eligibility.reason ?? 'Track is not available for download.',
        providerId: eligibility.providerId,
        isUnavailable: true,
      );
    }

    final adapter = _adapters[eligibility.providerId]!;
    try {
      return await adapter.resolveDownloadSource(
        track,
        forceRefresh: forceRefresh,
      );
    } on DownloadException {
      rethrow;
    } on StreamResolutionException catch (e) {
      throw DownloadException(
        e.message,
        providerId: e.providerId ?? adapter.providerId,
        statusCode: e.statusCode,
        isNetworkError: e.isNetworkError,
        isExpired: e.isExpired,
        isUnavailable:
            !e.isNetworkError &&
            !e.isExpired &&
            (e.statusCode == 404 || e.statusCode == 410),
        cause: e.cause ?? e,
      );
    } catch (e) {
      throw DownloadException(
        'Failed to resolve download source from ${adapter.displayName}: $e',
        providerId: adapter.providerId,
        cause: e,
      );
    }
  }
}
