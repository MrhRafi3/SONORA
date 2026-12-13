import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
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
  }) : _client = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final http.Client _client;
  final String baseUrl;
  final String appName;
  final DateTime Function() _clock;

  static const Duration _timeout = Duration(seconds: 8);
  static const Map<String, String> _headers = {
    'User-Agent': 'SONORA-Audiophile-Player/1.0.0',
    'Accept': 'application/json',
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
    if (source.externalId.trim().isEmpty) {
      throw const StreamResolutionException('Audius track ID is empty.');
    }

    final streamUri = Uri.parse(
      '$baseUrl/tracks/${Uri.encodeComponent(source.externalId)}/stream',
    ).replace(queryParameters: {'app_name': appName});

    return ResolvedStream(
      uri: streamUri,
      headers: _headers,
      expiresAt: _clock().add(const Duration(minutes: 15)),
      isLiveStream: source.isLiveStream,
    );
  }

  Future<List<dynamic>> _getDataList(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: _headers)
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
    } on SocketException catch (_) {
      throw const CatalogProviderException(
        'audius',
        'No internet connection.',
        isNetworkError: true,
      );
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
    }
  }

  List<RemoteTrack> _parseTracks(List<dynamic> rawList) {
    final results = <RemoteTrack>[];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;

      // Respect creator API-streaming opt-outs and unlisted flags
      if (item['is_streamable'] == false) continue;
      if (item['is_unlisted'] == true) continue;
      final access = item['access'];
      if (access is Map && access['stream'] == false) continue;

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
