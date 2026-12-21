import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../../core/utils/platform_env.dart';
import '../../../player/domain/media_source_ref.dart';
import '../../../player/domain/stream_url_resolver.dart';
import '../../../player/domain/ui_track.dart';
import '../../../settings/presentation/settings_providers.dart';
import '../../../streaming/data/providers/internet_archive_provider_adapter.dart';
import '../../domain/download_models.dart';
import '../../domain/provider_download_adapter.dart';

/// Download adapter for Internet Archive open-licensed / Public Domain items.
///
/// Queries the item metadata API directly when [httpClient] is provided (or in
/// production) to preserve original quality formats (FLAC > M4A > MP3 > OGG),
/// extract exact expected file sizes, and retain license attribution. Falls back
/// cleanly to [InternetArchiveProviderAdapter.resolveStreamUrl] if needed.
class InternetArchiveDownloadAdapter implements ProviderDownloadAdapter {
  InternetArchiveDownloadAdapter({
    required this._provider,
    http.Client? httpClient,
    DateTime Function()? clock,
    this._useDirectMetadata = true,
    this.qualityProvider,
  }) : _client = httpClient,
       _clock = clock ?? DateTime.now;

  final InternetArchiveProviderAdapter _provider;
  final http.Client? _client;
  final DateTime Function() _clock;
  final bool _useDirectMetadata;
  final DownloadQuality Function()? qualityProvider;

  static const Duration _timeout = Duration(seconds: 12);
  static const Map<String, String> _apiHeaders = {
    'User-Agent': 'SONORA-Audiophile-Player/1.0.0',
    'Accept': 'application/json',
  };
  static const Map<String, String> _downloadHeaders = {
    'User-Agent': 'SONORA-Audiophile-Player/1.0.0',
    'Accept': 'audio/*, */*;q=0.8',
  };
  static const Set<String> _allowedCollections = {
    'etree',
    'opensource_audio',
    'netlabels',
    'audio_music',
  };

  @override
  String get providerId => 'internet_archive';

  @override
  String get displayName => 'Archive.org';

  @override
  List<String> get supportedFormats => const ['FLAC', 'M4A', 'MP3', 'OGG'];

  @override
  DownloadEligibility checkEligibility(UiTrack track) {
    if (track.isLiveStream) {
      return const DownloadEligibility.unavailable(
        providerId: 'internet_archive',
        reason: 'Live streams cannot be downloaded.',
        supportedFormats: ['FLAC', 'M4A', 'MP3', 'OGG'],
      );
    }

    final ref = track.effectiveSourceRef;
    if (ref is! RemoteMediaSource ||
        ref.providerId != providerId ||
        ref.externalId.trim().isEmpty) {
      return const DownloadEligibility.unavailable(
        providerId: 'internet_archive',
        reason: 'Missing valid Internet Archive identifier.',
        supportedFormats: ['FLAC', 'M4A', 'MP3', 'OGG'],
      );
    }

    return DownloadEligibility.eligible(
      providerId: providerId,
      supportedFormats: supportedFormats,
      attributionUrl:
          track.attributionUrl ??
          '${_provider.baseUrl}/details/${Uri.encodeComponent(ref.externalId)}',
      licenseInfo: track.licenseInfo ?? 'Archive Open Audio',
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
        eligibility.reason ?? 'Internet Archive item is unavailable.',
        providerId: providerId,
        isUnavailable: true,
      );
    }

    final source = track.effectiveSourceRef as RemoteMediaSource;
    final id = source.externalId.trim();

    if (_useDirectMetadata && _client != null) {
      return _resolveFromMetadataApi(id, eligibility, _client);
    }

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
      return ResolvedDownloadSource(
        uri: resolved.uri,
        headers: resolved.headers,
        expiresAt: resolved.expiresAt,
        contentType: resolved.contentType,
        fileExtension: ext,
        audioFormat: formatLabelFromExtension(ext),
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

  Future<ResolvedDownloadSource> _resolveFromMetadataApi(
    String id,
    DownloadEligibility eligibility,
    http.Client client,
  ) async {
    final uri = Uri.parse(
      '${_provider.baseUrl}/metadata/${Uri.encodeComponent(id)}',
    );
    try {
      final response = await client
          .get(uri, headers: _apiHeaders)
          .timeout(_timeout);

      if (response.statusCode == 429) {
        throw const DownloadException(
          'Internet Archive rate limit reached.',
          providerId: 'internet_archive',
          statusCode: 429,
          isNetworkError: true,
        );
      }
      if (response.statusCode != 200) {
        throw DownloadException(
          'Internet Archive metadata returned HTTP ${response.statusCode}.',
          providerId: providerId,
          statusCode: response.statusCode,
          isExpired: response.statusCode == 404 || response.statusCode == 410,
          isUnavailable: response.statusCode == 404,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const DownloadException(
          'Invalid Internet Archive metadata payload.',
          providerId: 'internet_archive',
        );
      }

      final metadata = decoded['metadata'];
      if (metadata is Map<String, dynamic> && !_isPermittedDoc(metadata)) {
        throw const DownloadException(
          'Item does not meet open-license or Public Domain filter.',
          providerId: 'internet_archive',
          isUnavailable: true,
        );
      }

      final files = decoded['files'];
      if (files is! List) {
        throw const DownloadException(
          'No downloadable audio files found for this Internet Archive item.',
          providerId: 'internet_archive',
          isUnavailable: true,
        );
      }

      final best = _selectBestDownloadFile(
        files,
        quality: qualityProvider?.call() ?? DownloadQuality.best,
      );
      if (best == null) {
        throw const DownloadException(
          'No downloadable FLAC, M4A, MP3, or OGG file available.',
          providerId: 'internet_archive',
          isUnavailable: true,
        );
      }

      final encodedFile = best.name
          .split('/')
          .map(Uri.encodeComponent)
          .join('/');

      final licenseUrl = metadata is Map<String, dynamic>
          ? _firstString(metadata['licenseurl'])
          : null;

      return ResolvedDownloadSource(
        uri: Uri.parse(
          '${_provider.baseUrl}/download/${Uri.encodeComponent(id)}/$encodedFile',
        ),
        headers: _downloadHeaders,
        expiresAt: _clock().add(const Duration(hours: 1)),
        contentType: best.contentType,
        fileExtension: best.extension,
        audioFormat: formatLabelFromExtension(best.extension),
        expectedBytes: best.sizeBytes,
        providerId: providerId,
        licenseInfo: _formatLicenseLabel(licenseUrl) ?? eligibility.licenseInfo,
        attributionUrl: eligibility.attributionUrl,
        supportsRange: true,
      );
    } on DownloadException {
      rethrow;
    } on TimeoutException catch (e) {
      throw DownloadException(
        'Internet Archive metadata request timed out.',
        providerId: providerId,
        isNetworkError: true,
        cause: e,
      );
    } on FormatException catch (e) {
      throw DownloadException(
        'Malformed metadata from Internet Archive.',
        providerId: providerId,
        cause: e,
      );
    } catch (e) {
      if (isNetworkException(e) || e is http.ClientException) {
        throw DownloadException(
          'No internet connection.',
          providerId: providerId,
          isNetworkError: true,
          cause: e,
        );
      }
      rethrow;
    }
  }

  static ({String name, String extension, String contentType, int? sizeBytes})?
  _selectBestDownloadFile(
    List<dynamic> files, {
    DownloadQuality quality = DownloadQuality.best,
  }) {
    ({String name, String extension, String contentType, int? sizeBytes})? flac;
    ({String name, String extension, String contentType, int? sizeBytes})? m4a;
    ({String name, String extension, String contentType, int? sizeBytes})? mp3;
    ({String name, String extension, String contentType, int? sizeBytes})? ogg;

    for (final raw in files) {
      if (raw is! Map) continue;
      final isPrivate = raw['private'];
      if (isPrivate == true || isPrivate?.toString().toLowerCase() == 'true') {
        continue;
      }
      int? sizeBytes;
      final rawSize = raw['size'];
      if (rawSize != null) {
        final parsed = int.tryParse(rawSize.toString());
        if (parsed != null && parsed <= 0) continue;
        sizeBytes = parsed;
      }
      final name = raw['name']?.toString() ?? '';
      if (name.isEmpty) continue;
      final lower = name.toLowerCase();

      if (lower.endsWith('.flac')) {
        flac ??= (
          name: name,
          extension: 'flac',
          contentType: 'audio/flac',
          sizeBytes: sizeBytes,
        );
      } else if (lower.endsWith('.m4a') || lower.endsWith('.aac')) {
        m4a ??= (
          name: name,
          extension: lower.endsWith('.aac') ? 'aac' : 'm4a',
          contentType: lower.endsWith('.aac') ? 'audio/aac' : 'audio/mp4',
          sizeBytes: sizeBytes,
        );
      } else if (lower.endsWith('.mp3')) {
        mp3 ??= (
          name: name,
          extension: 'mp3',
          contentType: 'audio/mpeg',
          sizeBytes: sizeBytes,
        );
      } else if (lower.endsWith('.ogg')) {
        ogg ??= (
          name: name,
          extension: 'ogg',
          contentType: 'audio/ogg',
          sizeBytes: sizeBytes,
        );
      }
    }

    return quality == DownloadQuality.standard
        ? (mp3 ?? m4a ?? ogg ?? flac)
        : (flac ?? m4a ?? mp3 ?? ogg);
  }

  static bool _isPermittedDoc(Map<String, dynamic> doc) {
    final licenseRaw = _firstString(doc['licenseurl'])?.trim() ?? '';
    if (licenseRaw.isNotEmpty) {
      final parsed = Uri.tryParse(licenseRaw);
      final host = parsed?.host.toLowerCase() ?? '';
      final path = parsed?.path.toLowerCase() ?? '';
      if (parsed != null &&
          (parsed.scheme == 'https' || parsed.scheme == 'http') &&
          (host.endsWith('creativecommons.org') ||
              path.contains('publicdomain'))) {
        return true;
      }
    }

    final rawCol = doc['collection'];
    final collections = <String>[];
    if (rawCol is String) {
      collections.add(rawCol.toLowerCase());
    } else if (rawCol is List) {
      for (final c in rawCol) {
        collections.add(c.toString().toLowerCase());
      }
    }
    return collections.any(_allowedCollections.contains);
  }

  static String? _formatLicenseLabel(String? licenseUrl) {
    if (licenseUrl == null || licenseUrl.isEmpty) return null;
    final lower = licenseUrl.toLowerCase();
    if (lower.contains('publicdomain')) return 'Public Domain';
    if (lower.contains('creativecommons.org')) return 'Creative Commons';
    return 'Archive Open Audio';
  }

  static String? _firstString(dynamic value) {
    if (value is String) return value.trim();
    if (value is List && value.isNotEmpty) {
      return value.first.toString().trim();
    }
    return null;
  }
}
