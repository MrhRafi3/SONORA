import '../../../player/domain/media_source_ref.dart';
import '../../../player/domain/stream_url_resolver.dart';
import '../../../player/domain/ui_track.dart';
import '../../../streaming/data/providers/youtube_music_provider_adapter.dart';
import '../../domain/download_models.dart';
import '../../domain/provider_download_adapter.dart';

/// Download adapter for YouTube Music / InnerTube tracks.
///
/// Reuses [YouTubeMusicProviderAdapter] for legitimate direct audio stream
/// extraction without transcoding or bypassing DRM/restrictions.
class YouTubeMusicDownloadAdapter implements ProviderDownloadAdapter {
  YouTubeMusicDownloadAdapter({required this._provider});

  final YouTubeMusicProviderAdapter _provider;

  @override
  String get providerId => 'youtube_music';

  @override
  String get displayName => 'YouTube Music';

  @override
  List<String> get supportedFormats => const ['M4A', 'WEBM', 'OPUS'];

  @override
  DownloadEligibility checkEligibility(UiTrack track) {
    if (track.isLiveStream) {
      return const DownloadEligibility.unavailable(
        providerId: 'youtube_music',
        reason: 'Live YouTube streams cannot be downloaded.',
        supportedFormats: ['M4A', 'WEBM', 'OPUS'],
      );
    }

    final ref = track.effectiveSourceRef;
    if (ref is! RemoteMediaSource ||
        ref.providerId != providerId ||
        ref.externalId.trim().isEmpty) {
      return const DownloadEligibility.unavailable(
        providerId: 'youtube_music',
        reason: 'Missing valid YouTube Music track identifier.',
        supportedFormats: ['M4A', 'WEBM', 'OPUS'],
      );
    }

    return DownloadEligibility.eligible(
      providerId: providerId,
      supportedFormats: supportedFormats,
      attributionUrl:
          track.attributionUrl ??
          'https://music.youtube.com/watch?v=${Uri.encodeComponent(ref.externalId)}',
      licenseInfo: track.licenseInfo,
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
        eligibility.reason ?? 'Track is unavailable for download.',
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

      if (resolved.isLiveStream) {
        throw const DownloadException(
          'Live YouTube streams cannot be downloaded.',
          providerId: 'youtube_music',
          isUnavailable: true,
        );
      }

      final ext = extensionFromContentType(
        resolved.contentType,
        resolved.uri,
        fallback: 'm4a',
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
        licenseInfo: track.licenseInfo,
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
            (e.statusCode == 403 || e.statusCode == 404 || e.statusCode == 410),
        cause: e.cause ?? e,
      );
    }
  }
}
