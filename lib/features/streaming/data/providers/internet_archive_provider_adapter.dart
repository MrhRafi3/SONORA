import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../../core/utils/platform_env.dart';
import '../../../player/domain/media_source_ref.dart';
import '../../../player/domain/stream_url_resolver.dart';
import '../../domain/music_catalog_provider.dart';
import '../../domain/remote_track.dart';

/// Concrete [MusicCatalogProvider] and [StreamUrlResolver] for Internet Archive
/// audio collections, strictly filtered to open-licensed / Public Domain /
/// Live Music Archive (`etree`) content.
class InternetArchiveProviderAdapter
    implements MusicCatalogProvider, StreamUrlResolver {
  InternetArchiveProviderAdapter({
    http.Client? httpClient,
    this.baseUrl = 'https://archive.org',
    DateTime Function()? clock,
  }) : _client = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final http.Client _client;
  final String baseUrl;
  final DateTime Function() _clock;

  static const Duration _timeout = Duration(seconds: 12);
  static const Map<String, String> _apiHeaders = {
    'User-Agent': 'SONORA-Audiophile-Player/1.0.0',
    'Accept': 'application/json',
  };
  static const Map<String, String> _streamHeaders = {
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
    final sanitized = _sanitizeLucene(trimmed);
    if (sanitized.isEmpty) {
      return CatalogSearchPage(
        tracks: const [],
        page: safePage,
        hasMore: false,
      );
    }

    final luceneQuery =
        '($sanitized) AND mediatype:(audio) AND '
        '(collection:(etree) OR collection:(opensource_audio) OR '
        'licenseurl:(*creativecommons.org* OR *publicdomain*))';

    final uri = Uri.parse('$baseUrl/advancedsearch.php').replace(
      queryParameters: {
        'q': luceneQuery,
        'fl[]': ['identifier', 'title', 'creator', 'collection', 'licenseurl'],
        'rows': limit.toString(),
        'page': safePage.toString(),
        'output': 'json',
      },
    );

    final docs = await _fetchSearchDocs(uri);
    final tracks = <RemoteTrack>[];

    for (final doc in docs) {
      if (doc is! Map<String, dynamic>) continue;
      if (!_isPermittedDoc(doc)) continue;

      final id = doc['identifier']?.toString().trim() ?? '';
      final title = _firstString(doc['title']) ?? id;
      if (id.isEmpty || title.isEmpty) continue;

      final creator = _firstString(doc['creator']) ?? 'Internet Archive';
      final licenseUrl = _firstString(doc['licenseurl']);

      tracks.add(
        RemoteTrack(
          providerId: providerId,
          externalId: id,
          title: title,
          artist: creator,
          album: 'Internet Archive',
          duration: Duration.zero,
          artworkUrl: '$baseUrl/services/img/$id',
          audioFormat: 'ARCHIVE',
          sampleRate: '44.1 kHz',
          bitDepth: 'Stream',
          licenseInfo: _formatLicenseLabel(licenseUrl),
          attributionUrl: '$baseUrl/details/$id',
        ),
      );
    }

    return CatalogSearchPage(
      tracks: tracks,
      page: safePage,
      hasMore: docs.length >= limit,
    );
  }

  @override
  Future<List<RemoteTrack>> getTrendingTracks({int limit = 20}) async {
    final page = await searchTracks('collection:etree', limit: limit, page: 1);
    return page.tracks;
  }

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) async {
    final id = source.externalId.trim();
    if (id.isEmpty) {
      throw const StreamResolutionException(
        'Internet Archive identifier is empty.',
        providerId: 'internet_archive',
        stage: 'stream_resolve',
      );
    }

    final uri = Uri.parse('$baseUrl/metadata/${Uri.encodeComponent(id)}');
    try {
      final response = await _client
          .get(uri, headers: _apiHeaders)
          .timeout(_timeout);
      if (response.statusCode == 429) {
        throw const StreamResolutionException(
          'Internet Archive rate limit reached.',
          isNetworkError: true,
          providerId: 'internet_archive',
          statusCode: 429,
          stage: 'metadata_fetch',
        );
      }
      if (response.statusCode != 200) {
        throw StreamResolutionException(
          'Internet Archive metadata returned HTTP ${response.statusCode}.',
          isExpired: response.statusCode == 404 || response.statusCode == 410,
          providerId: 'internet_archive',
          statusCode: response.statusCode,
          stage: 'metadata_fetch',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const StreamResolutionException(
          'Invalid Internet Archive metadata payload.',
          providerId: 'internet_archive',
          stage: 'metadata_parse',
        );
      }

      final metadata = decoded['metadata'];
      if (metadata is Map<String, dynamic> && !_isPermittedDoc(metadata)) {
        throw const StreamResolutionException(
          'Item does not meet open-license or Public Domain filter.',
          providerId: 'internet_archive',
          stage: 'license_filter',
        );
      }

      final files = decoded['files'];
      if (files is! List) {
        throw const StreamResolutionException(
          'No audio files found for this Internet Archive item.',
          providerId: 'internet_archive',
          stage: 'file_select',
        );
      }

      final bestFile = _selectBestAudioFile(files);
      if (bestFile == null) {
        throw const StreamResolutionException(
          'No playable MP3, M4A, OGG, or FLAC stream available.',
          providerId: 'internet_archive',
          stage: 'file_select',
        );
      }

      final encodedFile = bestFile.name
          .split('/')
          .map(Uri.encodeComponent)
          .join('/');

      return ResolvedStream(
        uri: Uri.parse(
          '$baseUrl/download/${Uri.encodeComponent(id)}/$encodedFile',
        ),
        headers: _streamHeaders,
        expiresAt: _clock().add(const Duration(hours: 1)),
        contentType: bestFile.contentType,
        providerId: providerId,
      );
    } on TimeoutException catch (e) {
      throw StreamResolutionException(
        'Internet Archive request timed out.',
        cause: e,
        isNetworkError: true,
        providerId: providerId,
        stage: 'metadata_fetch',
      );
    } on FormatException catch (e) {
      throw StreamResolutionException(
        'Malformed metadata from Internet Archive.',
        cause: e,
        providerId: providerId,
        stage: 'metadata_parse',
      );
    } catch (e) {
      if (isNetworkException(e) || e is http.ClientException) {
        throw StreamResolutionException(
          'No internet connection.',
          cause: e,
          isNetworkError: true,
          providerId: providerId,
          stage: 'metadata_fetch',
        );
      }
      rethrow;
    }
  }

  Future<List<dynamic>> _fetchSearchDocs(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: _apiHeaders)
          .timeout(_timeout);
      if (response.statusCode == 429) {
        throw const CatalogProviderException(
          'internet_archive',
          'Internet Archive rate limit reached.',
          statusCode: 429,
        );
      }
      if (response.statusCode != 200) {
        throw CatalogProviderException(
          'internet_archive',
          'Internet Archive returned HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const CatalogProviderException(
          'internet_archive',
          'Unexpected response format from Internet Archive.',
        );
      }
      final resp = decoded['response'];
      if (resp is Map && resp['docs'] is List) {
        return resp['docs'] as List<dynamic>;
      }
      return const [];
    } on TimeoutException catch (_) {
      throw const CatalogProviderException(
        'internet_archive',
        'Internet Archive request timed out.',
        isNetworkError: true,
      );
    } on FormatException catch (_) {
      throw const CatalogProviderException(
        'internet_archive',
        'Malformed JSON response from Internet Archive.',
      );
    } catch (e) {
      if (isNetworkException(e) || e is http.ClientException) {
        throw const CatalogProviderException(
          'internet_archive',
          'No internet connection.',
          isNetworkError: true,
        );
      }
      rethrow;
    }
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

  static ({String name, String contentType})? _selectBestAudioFile(
    List<dynamic> files,
  ) {
    String? mp3;
    String? m4a;
    String? ogg;
    String? flac;

    for (final raw in files) {
      if (raw is! Map) continue;
      final isPrivate = raw['private'];
      if (isPrivate == true || isPrivate?.toString().toLowerCase() == 'true') {
        continue;
      }
      final rawSize = raw['size'];
      if (rawSize != null) {
        final parsedSize = int.tryParse(rawSize.toString());
        if (parsedSize != null && parsedSize <= 0) {
          continue;
        }
      }
      final name = raw['name']?.toString() ?? '';
      if (name.isEmpty) continue;
      final lower = name.toLowerCase();
      if (lower.endsWith('.mp3')) {
        mp3 ??= name;
      } else if (lower.endsWith('.m4a') || lower.endsWith('.aac')) {
        m4a ??= name;
      } else if (lower.endsWith('.ogg')) {
        ogg ??= name;
      } else if (lower.endsWith('.flac')) {
        flac ??= name;
      }
    }
    if (mp3 != null) return (name: mp3, contentType: 'audio/mpeg');
    if (m4a != null) return (name: m4a, contentType: 'audio/mp4');
    if (ogg != null) return (name: ogg, contentType: 'audio/ogg');
    if (flac != null) return (name: flac, contentType: 'audio/flac');
    return null;
  }

  static String _formatLicenseLabel(String? licenseUrl) {
    if (licenseUrl == null || licenseUrl.isEmpty) {
      return 'Archive Open Audio';
    }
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

  static String _sanitizeLucene(String input) {
    return input.replaceAll(RegExp(r'[+\-&|!(){}\[\]^"~*?:\\/]'), ' ').trim();
  }

  void close() => _client.close();
}
