import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../../core/utils/platform_env.dart';
import '../../../player/domain/media_source_ref.dart';
import '../../../player/domain/stream_url_resolver.dart';
import '../../domain/music_catalog_provider.dart';
import '../../domain/remote_track.dart';

/// Concrete [MusicCatalogProvider] and [StreamUrlResolver] for the Audius
/// Open Music API (`https://api.audius.co/v1`).
class AudiusProviderAdapter implements MusicCatalogProvider, StreamUrlResolver {
  AudiusProviderAdapter({
    http.Client? httpClient,
    this.baseUrl = 'https://api.audius.co/v1',
    this.appName = 'SONORA',
    DateTime Function()? clock,
    bool? validateStream,
  }) : _client = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now,
       _validateStream =
           validateStream ?? (httpClient == null && !isFlutterTest);

  final http.Client _client;
  final String baseUrl;
  final String appName;
  final DateTime Function() _clock;
  final bool _validateStream;

  static const Duration _timeout = Duration(seconds: 10);
  static const int _maxRedirects = 5;
  static const Map<String, String> _apiHeaders = {
    'User-Agent': 'SONORA-Audiophile-Player/1.0.0',
    'Accept': 'application/json',
  };
  static const Map<String, String> _streamHeaders = {
    'User-Agent': 'SONORA-Audiophile-Player/1.0.0',
    'Accept': 'audio/*, */*;q=0.8',
  };

  @override
  String get providerId => 'audius';

  @override
  String get displayName => 'Audius';

  @override
  Future<CatalogSearchPage> searchTracks(
    String query, {
    int limit = 20,
    int page = 1,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return CatalogSearchPage(tracks: const [], page: page, hasMore: false);
    }

    final safePage = page < 1 ? 1 : page;
    final offset = (safePage - 1) * limit;
    final uri = Uri.parse('$baseUrl/tracks/search').replace(
      queryParameters: {
        'query': trimmed,
        'limit': limit.toString(),
        'offset': offset.toString(),
        'app_name': appName,
      },
    );

    final rawList = await _getDataList(uri);
    final tracks = _parseTracks(rawList);
    return CatalogSearchPage(
      tracks: tracks,
      page: safePage,
      hasMore: rawList.length >= limit,
    );
  }

  @override
  Future<List<RemoteTrack>> getTrendingTracks({int limit = 20}) async {
    final uri = Uri.parse('$baseUrl/tracks/trending').replace(
      queryParameters: {'limit': limit.toString(), 'app_name': appName},
    );
    final rawList = await _getDataList(uri);
    return _parseTracks(rawList);
  }

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) async {
    final trackId = source.externalId.trim();
    if (trackId.isEmpty) {
      throw const StreamResolutionException(
        'Audius track ID is empty.',
        providerId: 'audius',
        stage: 'stream_resolve',
      );
    }

    final initialUri = Uri.parse(
      '$baseUrl/tracks/${Uri.encodeComponent(trackId)}/stream',
    ).replace(queryParameters: {'app_name': appName});

    if (!_validateStream) {
      return ResolvedStream(
        uri: initialUri,
        headers: _streamHeaders,
        expiresAt: _clock().add(const Duration(minutes: 4)),
        isLiveStream: source.isLiveStream,
        providerId: providerId,
      );
    }

    return _resolveAndValidateStream(initialUri, source: source);
  }

  Future<ResolvedStream> _resolveAndValidateStream(
    Uri initialUri, {
    required RemoteMediaSource source,
  }) async {
    var currentUri = initialUri;
    try {
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        final req = http.Request('GET', currentUri)
          ..followRedirects = false
          ..headers.addAll(_streamHeaders)
          ..headers['Range'] = 'bytes=0-1';

        final streamed = await _client.send(req).timeout(_timeout);
        final status = streamed.statusCode;
        // Drain response stream promptly so sockets are not leaked.
        await streamed.stream.drain<void>();

        if (_isRedirectStatus(status)) {
          final location = streamed.headers['location']?.trim();
          if (location == null || location.isEmpty) {
            throw StreamResolutionException(
              'Audius stream redirect missing Location header (HTTP $status).',
              providerId: providerId,
              statusCode: status,
              stage: 'stream_redirect',
            );
          }
          final nextUri = currentUri.resolve(location);
          if (nextUri.scheme != 'https' && nextUri.scheme != 'http') {
            throw StreamResolutionException(
              'Unsupported redirect scheme "${nextUri.scheme}" from Audius.',
              providerId: providerId,
              statusCode: status,
              stage: 'stream_redirect',
            );
          }
          currentUri = nextUri;
          continue;
        }

        if (status == 429) {
          throw const StreamResolutionException(
            'Audius stream rate limit reached. Please try again shortly.',
            providerId: 'audius',
            statusCode: 429,
            isNetworkError: true,
            stage: 'stream_resolve',
          );
        }

        if (status == 401 || status == 403 || status == 404 || status == 410) {
          throw StreamResolutionException(
            'Audius stream unavailable or expired (HTTP $status).',
            providerId: providerId,
            statusCode: status,
            isExpired: true,
            stage: 'stream_resolve',
          );
        }

        if (status != 200 && status != 206) {
          throw StreamResolutionException(
            'Audius stream returned unexpected HTTP $status.',
            providerId: providerId,
            statusCode: status,
            isNetworkError: status >= 500,
            stage: 'stream_resolve',
          );
        }

        final rawContentType = streamed.headers['content-type'] ?? '';
        final normalizedContentType = rawContentType
            .split(';')
            .first
            .trim()
            .toLowerCase();
        if (normalizedContentType.isNotEmpty &&
            !_isValidAudioContentType(normalizedContentType)) {
          throw StreamResolutionException(
            'Audius returned non-audio content type "$normalizedContentType".',
            providerId: providerId,
            statusCode: status,
            stage: 'stream_validate',
          );
        }

        final expiresAt = _computeExpiresAt(currentUri);
        debugPrint(
          'Audius resolveStreamUrl [stage=stream_resolve] '
          'status=$status contentType=$normalizedContentType '
          'uri=${redactUriForLogging(currentUri)}',
        );

        return ResolvedStream(
          uri: currentUri,
          headers: _streamHeaders,
          expiresAt: expiresAt,
          isLiveStream: source.isLiveStream,
          contentType: normalizedContentType.isNotEmpty
              ? normalizedContentType
              : null,
          providerId: providerId,
        );
      }

      throw const StreamResolutionException(
        'Too many redirects while resolving Audius stream.',
        providerId: 'audius',
        stage: 'stream_redirect',
      );
    } on StreamResolutionException {
      rethrow;
    } on TimeoutException catch (e) {
      throw StreamResolutionException(
        'Audius stream request timed out.',
        cause: e,
        isNetworkError: true,
        providerId: providerId,
        stage: 'stream_resolve',
      );
    } on http.ClientException catch (e) {
      throw StreamResolutionException(
        'Audius stream connection failed.',
        cause: e,
        isNetworkError: true,
        providerId: providerId,
        stage: 'stream_resolve',
      );
    } catch (e) {
      if (isNetworkException(e)) {
        throw StreamResolutionException(
          'No internet connection.',
          cause: e,
          isNetworkError: true,
          providerId: providerId,
          stage: 'stream_resolve',
        );
      }
      rethrow;
    }
  }

  static bool _isRedirectStatus(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  static bool _isValidAudioContentType(String contentType) {
    if (contentType.startsWith('audio/')) return true;
    if (contentType == 'application/octet-stream') return true;
    if (contentType == 'application/ogg') return true;
    return false;
  }

  DateTime _computeExpiresAt(Uri resolvedUri) {
    final rawExpires = resolvedUri.queryParameters['X-Amz-Expires'];
    final parsedSeconds = rawExpires != null ? int.tryParse(rawExpires) : null;
    if (parsedSeconds != null && parsedSeconds > 0) {
      final safeSeconds = math.max(30, math.min(parsedSeconds - 30, 240));
      return _clock().add(Duration(seconds: safeSeconds));
    }
    return _clock().add(const Duration(minutes: 4));
  }

  Future<List<dynamic>> _getDataList(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: _apiHeaders)
          .timeout(_timeout);
      if (response.statusCode == 429) {
        throw const CatalogProviderException(
          'audius',
          'Audius rate limit reached. Please try again shortly.',
          statusCode: 429,
        );
      }
      if (response.statusCode != 200) {
        throw CatalogProviderException(
          'audius',
          'Audius returned HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const CatalogProviderException(
          'audius',
          'Unexpected response format from Audius.',
        );
      }
      final data = decoded['data'];
      if (data is List) return data;
      return const [];
    } on TimeoutException catch (_) {
      throw const CatalogProviderException(
        'audius',
        'Audius request timed out.',
        isNetworkError: true,
      );
    } on FormatException catch (_) {
      throw const CatalogProviderException(
        'audius',
        'Malformed JSON response from Audius.',
      );
    } catch (e) {
      if (isNetworkException(e) || e is http.ClientException) {
        throw const CatalogProviderException(
          'audius',
          'No internet connection.',
          isNetworkError: true,
        );
      }
      rethrow;
    }
  }

  List<RemoteTrack> _parseTracks(List<dynamic> rawList) {
    final results = <RemoteTrack>[];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;

      // Respect creator API-streaming opt-outs, unlisted flags, and gated conditions
      if (item['is_streamable'] == false) continue;
      if (item['is_unlisted'] == true) continue;
      final access = item['access'];
      if (access is Map && access['stream'] == false) continue;
      if (item['stream_conditions'] != null &&
          (access is! Map || access['stream'] != true)) {
        continue;
      }

      final id = item['id']?.toString().trim() ?? '';
      final title = item['title']?.toString().trim() ?? '';
      if (id.isEmpty || title.isEmpty) continue;

      final user = item['user'];
      final artist =
          (user is Map ? user['name']?.toString().trim() : null) ?? '';
      final durationSec = (item['duration'] as num?)?.toInt() ?? 0;
      final genre = item['genre']?.toString().trim() ?? '';
      final permalink = item['permalink']?.toString().trim();
      final licenseRaw = item['license']?.toString().trim();

      results.add(
        RemoteTrack(
          providerId: providerId,
          externalId: id,
          title: title,
          artist: artist.isNotEmpty ? artist : 'Audius Artist',
          album: genre.isNotEmpty ? genre : 'Audius',
          duration: Duration(seconds: durationSec < 0 ? 0 : durationSec),
          artworkUrl: _extractHttpsArtwork(item['artwork']),
          audioFormat: 'MP3',
          sampleRate: '44.1 kHz',
          bitDepth: '320 kbps',
          licenseInfo: (licenseRaw != null && licenseRaw.isNotEmpty)
              ? licenseRaw
              : 'Audius OML',
          attributionUrl: (permalink != null && permalink.isNotEmpty)
              ? (permalink.startsWith('https://')
                    ? permalink
                    : 'https://audius.co$permalink')
              : null,
        ),
      );
    }
    return results;
  }

  static String? _extractHttpsArtwork(dynamic rawArtwork) {
    if (rawArtwork is! Map) return null;
    for (final key in ['480x480', '150x150', '1000x1000']) {
      final candidate = rawArtwork[key]?.toString().trim();
      if (candidate != null && candidate.isNotEmpty) {
        final uri = Uri.tryParse(candidate);
        if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
          return candidate;
        }
      }
    }
    return null;
  }

  void close() => _client.close();
}
