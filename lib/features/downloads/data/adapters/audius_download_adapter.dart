import '../../../player/domain/media_source_ref.dart';
import '../../../player/domain/stream_url_resolver.dart';
import '../../../player/domain/ui_track.dart';
import '../../../streaming/data/providers/audius_provider_adapter.dart';
import '../../domain/download_models.dart';
import '../../domain/provider_download_adapter.dart';

/// Download adapter for Audius Open Music API tracks.
///
/// Reuses [AudiusProviderAdapter] for redirect following, content-type
/// validation, and expiring signed URL refresh.
class AudiusDownloadAdapter implements ProviderDownloadAdapter {
  AudiusDownloadAdapter({required this._provider});

  final AudiusProviderAdapter _provider;

  @override
  String get providerId => 'audius';

  @override
  String get displayName => 'Audius';

  @override
  List<String> get supportedFormats => const ['MP3', 'FLAC', 'M4A', 'OGG'];

  @override
  DownloadEligibility checkEligibility(UiTrack track) {
    if (track.isLiveStream) {
      return const DownloadEligibility.unavailable(
        providerId: 'audius',
        reason: 'Live streams cannot be downloaded.',
        supportedFormats: ['MP3', 'FLAC', 'M4A', 'OGG'],
      );
    }

    final ref = track.effectiveSourceRef;
    if (ref is! RemoteMediaSource ||
        ref.providerId != providerId ||
        ref.externalId.trim().isEmpty) {
      return const DownloadEligibility.unavailable(
        providerId: 'audius',
        reason: 'Missing valid Audius track identifier.',
        supportedFormats: ['MP3', 'FLAC', 'M4A', 'OGG'],
      );
    }

    return DownloadEligibility.eligible(
      providerId: providerId,
      supportedFormats: supportedFormats,
      attributionUrl: track.attributionUrl,
      licenseInfo: track.licenseInfo ?? 'Audius Open Catalog',
    );
  }

  @override
  Future<ResolvedDownloadSource> resolveDownloadSource(
    UiTrack track, {
    bool forceRefresh = false,
  }) async {
    final eligibility = checkEligibility(track);
    if (!eligibility.isEligible) {
      throw DownloadException(
        eligibility.reason ?? 'Audius track is unavailable for download.',
        providerId: providerId,
        isUnavailable: true,
      );
    }

    final source = track.effectiveSourceRef as RemoteMediaSource;
    try {
      final resolved = await _provider.resolveStreamUrl(
        source,
        forceRefresh: forceRefresh,
      );

      final ext = extensionFromContentType(
        resolved.contentType,
        resolved.uri,
        fallback: 'mp3',
      );
      final formatLabel = formatLabelFromExtension(ext);

      return ResolvedDownloadSource(
        uri: resolved.uri,
        headers: resolved.headers,
        expiresAt: resolved.expiresAt,
        contentType: resolved.contentType,
        fileExtension: ext,
        audioFormat: formatLabel,
        providerId: providerId,
        licenseInfo: eligibility.licenseInfo,
        attributionUrl: eligibility.attributionUrl,
        supportsRange: true,
      );
    } on StreamResolutionException catch (e) {
      throw DownloadException(
        e.message,
        providerId: providerId,
        statusCode: e.statusCode,
        isNetworkError: e.isNetworkError,
        isExpired: e.isExpired,
        isUnavailable:
            !e.isNetworkError &&
            !e.isExpired &&
            (e.statusCode == 404 || e.statusCode == 410),
        cause: e.cause ?? e,
      );
    }
  }
}
