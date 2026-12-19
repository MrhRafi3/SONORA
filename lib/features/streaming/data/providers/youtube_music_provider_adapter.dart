// SONORA — YouTube Music / InnerTube Provider Adapter
// Adapted from Clash-Projects/LastWave-native (GPL-3.0):
//   - app/src/main/java/com/lastwave/app/data/music/InnerTubeMusicApi.kt
//   - app/src/main/java/com/lastwave/app/data/music/InnerTubeMusicModels.kt
// Upstream inspirations: MetrolistGroup/Metrolist, z-huang/InnerTune (GPL-3.0).
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../../core/utils/platform_env.dart';
import '../../../player/domain/media_source_ref.dart';
import '../../../player/domain/stream_url_resolver.dart';
import '../../domain/music_catalog_provider.dart';
import '../../domain/remote_track.dart';

class _InnerTubeClientProfile {
  const _InnerTubeClientProfile({
    required this.clientName,
    required this.clientVersion,
    required this.userAgent,
    required this.osName,
    required this.osVersion,
    this.deviceMake,
    this.deviceModel,
    this.platform,
    this.androidSdkVersion,
  });

  final String clientName;
  final String clientVersion;
  final String userAgent;
  final String osName;
  final String osVersion;
  final String? deviceMake;
  final String? deviceModel;
  final String? platform;
  final int? androidSdkVersion;

  Map<String, dynamic> toContextJson(String? visitorData) {
    return {
      'client': {
        'clientName': clientName,
        'clientVersion': clientVersion,
        'hl': 'en',
        'gl': 'US',
        'osName': osName,
        'osVersion': osVersion,
        if (deviceMake != null) 'deviceMake': deviceMake,
        if (deviceModel != null) 'deviceModel': deviceModel,
        if (platform != null) 'platform': platform,
        if (androidSdkVersion != null) 'androidSdkVersion': androidSdkVersion,
        if (visitorData != null && visitorData.isNotEmpty)
          'visitorData': visitorData,
      },
    };
  }
}

/// Concrete [MusicCatalogProvider] and [StreamUrlResolver] for YouTube Music
/// via InnerTube (`WEB_REMIX` for song discovery, `VISIONOS` / `ANDROID_KIDS`
/// for direct audio stream extraction), adapted from LastWave Native.
class YouTubeMusicProviderAdapter
    implements MusicCatalogProvider, StreamUrlResolver {
  YouTubeMusicProviderAdapter({
    http.Client? httpClient,
    this.baseUrl = 'https://music.youtube.com/youtubei/v1',
    DateTime Function()? clock,
    bool? validateStream,
    bool? preferOpus,
  }) : _client = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now,
       _validateStream =
           validateStream ?? (httpClient == null && !isFlutterTest),
       _preferOpus = preferOpus ?? isAndroid;

  final http.Client _client;
  final String baseUrl;
  final DateTime Function() _clock;
  final bool _validateStream;
  final bool _preferOpus;

  static const Duration _timeout = Duration(seconds: 12);
  static const String _songsFilterParams = 'EgWKAQIIAWoKEAkQBRAKEAMQBA==';
  static const String _webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String _webRemixVersion = '1.20250101.01.00';

  static const List<_InnerTubeClientProfile> _playerClients = [
    _InnerTubeClientProfile(
      clientName: 'VISIONOS',
      clientVersion: '0.1',
      userAgent:
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 '
          '(KHTML, like Gecko) Version/17.5 Safari/605.1.15',
      osName: 'VISION_OS',
      osVersion: '1.3',
      deviceMake: 'Apple',
      deviceModel: 'RealityDevice14,1',
      platform: 'MOBILE',
    ),
    _InnerTubeClientProfile(
      clientName: 'VISIONOS',
      clientVersion: '1.02',
      userAgent:
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
          '(KHTML, like Gecko) Version/26.0 Safari/605.1.15',
      osName: 'visionOS',
      osVersion: '26.5.23O471',
      deviceMake: 'Apple',
      deviceModel: 'RealityDevice17,1',
    ),
    _InnerTubeClientProfile(
      clientName: 'ANDROID_KIDS',
      clientVersion: '7.36.1',
      userAgent:
          'com.google.android.apps.youtube.kids/7.36.1 (Linux; U; Android 11) gzip',
      osName: 'Android',
      osVersion: '11',
      androidSdkVersion: 30,
    ),
  ];

  static final RegExp _alternateVersionPattern = RegExp(
    r'\b(remix|remixed|cover|nightcore|sped\s*up|slowed|reverb|fan\s*edit|'
    r'mashup|karaoke|instrumental\s*cover|8d\s*audio|bootleg|flip|edit)\b',
    caseSensitive: false,
  );

  String? _visitorData;

  @override
  String get providerId => 'youtube_music';

  @override
  String get displayName => 'YT Music';

  /// Scores a [RemoteTrack] for original studio recording priority against [query].
  /// Higher scores indicate official/original studio tracks matching the query;
  /// remixes, covers, nightcore, sped-up, slowed, and fan edits are demoted.
  static int scoreOriginalTrack(RemoteTrack track, String query) {
    final q = query.trim().toLowerCase();
    final titleLower = track.title.toLowerCase();
    final artistLower = track.artist.toLowerCase();
    var score = 0;

    if (track.providerId == 'youtube_music') {
      score += 40;
    } else if (track.providerId == 'internet_archive') {
      score += 10;
    }

    if (q.isNotEmpty) {
      if (artistLower == q) {
        score += 120;
      } else if (artistLower.contains(q)) {
        score += 80;
      }
      if (titleLower == q) {
        score += 90;
      } else if (titleLower.contains(q)) {
        score += 40;
      }
      final tokens = q
          .split(RegExp(r'\s+'))
          .where((t) => t.length >= 2)
          .toList();
      if (tokens.isNotEmpty) {
        final matchedTokens = tokens
            .where((t) => artistLower.contains(t) || titleLower.contains(t))
            .length;
        score += (matchedTokens * 15);
      }
    }

    if (track.duration.inSeconds >= 60) {
      score += 15;
    }
    if (track.album.isNotEmpty &&
        track.album.toLowerCase() != 'single' &&
        track.album.toLowerCase() != 'audius') {
      score += 10;
    }

    if (_alternateVersionPattern.hasMatch(titleLower)) {
      score -= 100;
    }
    if (artistLower.contains('remix') || artistLower.contains('nightcore')) {
      score -= 60;
    }

    return score;
  }

  /// Ranks [tracks] so original studio recordings matching [query] appear first,
  /// while preserving alternate versions further down the list.
  static List<RemoteTrack> rankOriginalTracks(
    List<RemoteTrack> tracks,
    String query,
  ) {
    if (tracks.length <= 1 || query.trim().isEmpty) return tracks;
    final indexed = tracks.asMap().entries.toList();
    indexed.sort((a, b) {
      final scoreCmp = scoreOriginalTrack(
        b.value,
        query,
      ).compareTo(scoreOriginalTrack(a.value, query));
      if (scoreCmp != 0) return scoreCmp;
      return a.key.compareTo(b.key);
    });
    return [for (final entry in indexed) entry.value];
  }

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

    var parsed = await _postSearch(trimmed, params: _songsFilterParams);
    if (parsed.isEmpty) {
      parsed = await _postSearch(trimmed, params: null);
    }

    final ranked = rankOriginalTracks(parsed, trimmed);
    final safePage = page < 1 ? 1 : page;
    final start = (safePage - 1) * limit;
    if (start >= ranked.length) {
      return CatalogSearchPage(
        tracks: const [],
        page: safePage,
        hasMore: false,
      );
    }
    final end = (start + limit) > ranked.length
        ? ranked.length
        : (start + limit);
    return CatalogSearchPage(
      tracks: ranked.sublist(start, end),
      page: safePage,
      hasMore: end < ranked.length,
    );
  }

  @override
  Future<List<RemoteTrack>> getTrendingTracks({int limit = 20}) async {
    final page = await searchTracks('top hits', limit: limit, page: 1);
    return page.tracks;
  }

  @override
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) async {
    final videoId = source.externalId.trim();
    if (videoId.isEmpty) {
      throw const StreamResolutionException(
        'YouTube Music video ID is empty.',
        providerId: 'youtube_music',
        stage: 'stream_resolve',
      );
    }

    if (forceRefresh) {
      _visitorData = null;
    }

    final visitorData = await _ensureVisitorData();
    StreamResolutionException? lastError;

    for (final profile in _playerClients) {
      try {
        final stream = await _resolveWithProfile(
          videoId: videoId,
          profile: profile,
          visitorData: visitorData,
          isLiveStream: source.isLiveStream,
        );
        if (stream != null) {
          return stream;
        }
      } on StreamResolutionException catch (e) {
        lastError = e;
        if (e.isNetworkError && e.statusCode == null) {
          rethrow;
        }
      }
    }

    throw lastError ??
        StreamResolutionException(
          'No playable audio stream available for "$videoId".',
          providerId: providerId,
          stage: 'stream_resolve',
        );
  }

  Future<List<RemoteTrack>> _postSearch(
    String query, {
    required String? params,
  }) async {
    final uri = Uri.parse('$baseUrl/search?prettyPrint=false');
    final body = <String, dynamic>{
      'context': {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': _webRemixVersion,
          'hl': 'en',
          'gl': 'US',
        },
      },
      'query': query,
      'params': ?params,
    };

    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': _webUserAgent,
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);

      if (response.statusCode == 429) {
        throw const CatalogProviderException(
          'youtube_music',
          'YouTube Music rate limit reached. Please try again shortly.',
          statusCode: 429,
        );
      }
      if (response.statusCode != 200) {
        throw CatalogProviderException(
          'youtube_music',
          'YouTube Music search returned HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const [];
      }
      return _extractTracksFromSearch(decoded);
    } on TimeoutException catch (_) {
      throw const CatalogProviderException(
        'youtube_music',
        'YouTube Music search timed out.',
        isNetworkError: true,
      );
    } on FormatException catch (_) {
      throw const CatalogProviderException(
        'youtube_music',
        'Malformed JSON response from YouTube Music.',
      );
    } catch (e) {
      if (isNetworkException(e) || e is http.ClientException) {
        throw const CatalogProviderException(
          'youtube_music',
          'No internet connection.',
          isNetworkError: true,
        );
      }
      rethrow;
    }
  }

  Future<String?> _ensureVisitorData() async {
    if (_visitorData != null && _visitorData!.isNotEmpty) {
      return _visitorData;
    }
    try {
      final uri = Uri.parse('$baseUrl/visitor_id?prettyPrint=false');
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': _webUserAgent,
              'Origin': 'https://music.youtube.com',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _webRemixVersion,
                  'hl': 'en',
                  'gl': 'US',
                },
              },
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final respCtx = decoded['responseContext'];
          if (respCtx is Map) {
            final vd = respCtx['visitorData']?.toString().trim();
            if (vd != null && vd.isNotEmpty) {
              _visitorData = vd;
              return vd;
            }
          }
        }
      }
    } catch (_) {
      // Proceed without cached visitorData if bootstrap is unavailable.
    }
    return null;
  }

  Future<ResolvedStream?> _resolveWithProfile({
    required String videoId,
    required _InnerTubeClientProfile profile,
    required String? visitorData,
    required bool isLiveStream,
  }) async {
    final uri = Uri.parse('$baseUrl/player?prettyPrint=false');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'User-Agent': profile.userAgent,
      'Origin': 'https://music.youtube.com',
      'Referer': 'https://music.youtube.com/',
      if (visitorData != null && visitorData.isNotEmpty)
        'X-Goog-Visitor-Id': visitorData,
    };

    try {
      final response = await _client
          .post(
            uri,
            headers: headers,
            body: jsonEncode({
              'videoId': videoId,
              'context': profile.toContextJson(visitorData),
              'contentCheckOk': true,
              'racyCheckOk': true,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 429) {
        throw const StreamResolutionException(
          'YouTube Music rate limit reached.',
          providerId: 'youtube_music',
          statusCode: 429,
          isNetworkError: true,
          stage: 'stream_resolve',
        );
      }
      if (response.statusCode != 200) {
        throw StreamResolutionException(
          'YouTube Music player returned HTTP ${response.statusCode}.',
          providerId: providerId,
          statusCode: response.statusCode,
          isExpired: response.statusCode == 401 || response.statusCode == 403,
          stage: 'stream_resolve',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;

      final playability = decoded['playabilityStatus'];
      if (playability is Map) {
        final status = playability['status']?.toString().toUpperCase() ?? '';
        if (status != 'OK') {
          final reason =
              playability['reason']?.toString().trim() ??
              'Track is unavailable ($status).';
          throw StreamResolutionException(
            reason,
            providerId: providerId,
            isExpired: status == 'LOGIN_REQUIRED',
            stage: 'player_status',
          );
        }
      }

      final streamingData = decoded['streamingData'];
      if (streamingData is! Map) return null;
      final adaptiveFormats = streamingData['adaptiveFormats'];
      if (adaptiveFormats is! List) return null;

      final selected = _selectBestAudioFormat(adaptiveFormats);
      if (selected == null) return null;

      final streamHeaders = <String, String>{
        'User-Agent': profile.userAgent,
        'Accept': 'audio/*, */*;q=0.8',
      };

      if (_validateStream) {
        await _probeStreamUri(selected.uri, headers: streamHeaders);
      }

      final expiresAt = _computeExpiresAt(selected.uri);
      debugPrint(
        'YouTubeMusic resolveStreamUrl [stage=stream_resolve] '
        'client=${profile.clientName}/${profile.clientVersion} '
        'mime=${selected.contentType} '
        'uri=${redactUriForLogging(selected.uri)}',
      );

      return ResolvedStream(
        uri: selected.uri,
        headers: streamHeaders,
        expiresAt: expiresAt,
        isLiveStream: isLiveStream,
        contentType: selected.contentType,
        providerId: providerId,
      );
    } on StreamResolutionException {
      rethrow;
    } on TimeoutException catch (e) {
      throw StreamResolutionException(
        'YouTube Music stream request timed out.',
        cause: e,
        isNetworkError: true,
        providerId: providerId,
        stage: 'stream_resolve',
      );
    } on FormatException catch (e) {
      throw StreamResolutionException(
        'Malformed player payload from YouTube Music.',
        cause: e,
        providerId: providerId,
        stage: 'stream_resolve',
      );
    } catch (e) {
      if (isNetworkException(e) || e is http.ClientException) {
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

  ({Uri uri, String contentType})? _selectBestAudioFormat(
    List<dynamic> formats,
  ) {
    final candidates =
        <({Uri uri, String contentType, int bitrate, bool isOpus})>[];

    for (final raw in formats) {
      if (raw is! Map) continue;
      final rawUrl = raw['url']?.toString().trim() ?? '';
      if (rawUrl.isEmpty ||
          !rawUrl.startsWith('https://') ||
          rawUrl.startsWith('sabr:')) {
        continue;
      }
      final uri = Uri.tryParse(rawUrl);
      if (uri == null || uri.host.isEmpty) continue;

      final rawMime = raw['mimeType']?.toString() ?? '';
      final mime = rawMime.split(';').first.trim().toLowerCase();
      if (!mime.startsWith('audio/')) continue;
      if (mime != 'audio/webm' &&
          mime != 'audio/mp4' &&
          mime != 'audio/m4a' &&
          mime != 'audio/mpeg') {
        continue;
      }
      if (rawMime.toLowerCase().contains('vorbis')) continue;

      final audioQuality = raw['audioQuality']?.toString() ?? '';
      if (audioQuality.contains('DRC')) continue;

      final bitrate = (raw['bitrate'] as num?)?.toInt() ?? 0;
      candidates.add((
        uri: uri,
        contentType: mime,
        bitrate: bitrate,
        isOpus: mime == 'audio/webm',
      ));
    }

    if (candidates.isEmpty) return null;

    candidates.sort((a, b) {
      final aPref = (_preferOpus ? a.isOpus : !a.isOpus) ? 1 : 0;
      final bPref = (_preferOpus ? b.isOpus : !b.isOpus) ? 1 : 0;
      if (aPref != bPref) return bPref.compareTo(aPref);
      return b.bitrate.compareTo(a.bitrate);
    });

    final best = candidates.first;
    return (uri: best.uri, contentType: best.contentType);
  }

  Future<void> _probeStreamUri(
    Uri uri, {
    required Map<String, String> headers,
  }) async {
    final req = http.Request('GET', uri)
      ..followRedirects = true
      ..headers.addAll(headers)
      ..headers['Range'] = 'bytes=0-1';

    final streamed = await _client.send(req).timeout(_timeout);
    await streamed.stream.drain<void>();

    final status = streamed.statusCode;
    if (status == 401 || status == 403 || status == 404 || status == 410) {
      throw StreamResolutionException(
        'YouTube Music stream rejected probe (HTTP $status).',
        providerId: providerId,
        statusCode: status,
        isExpired: true,
        stage: 'stream_probe',
      );
    }
    if (status != 200 && status != 206) {
      throw StreamResolutionException(
        'YouTube Music stream probe returned HTTP $status.',
        providerId: providerId,
        statusCode: status,
        isNetworkError: status == 429 || status >= 500,
        stage: 'stream_probe',
      );
    }
  }

  DateTime _computeExpiresAt(Uri uri) {
    final rawExpire = uri.queryParameters['expire'];
    final epochSec = rawExpire != null ? int.tryParse(rawExpire) : null;
    if (epochSec != null && epochSec > 0) {
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        epochSec * 1000,
        isUtc: true,
      ).toLocal();
      final buffered = expiry.subtract(const Duration(minutes: 5));
      if (buffered.isAfter(_clock())) {
        return buffered;
      }
    }
    return _clock().add(const Duration(minutes: 15));
  }

  List<RemoteTrack> _extractTracksFromSearch(Map<String, dynamic> root) {
    final tracks = <RemoteTrack>[];
    final seenIds = <String>{};

    void walk(dynamic node) {
      if (node is Map) {
        final renderer = node['musicResponsiveListItemRenderer'];
        if (renderer is Map) {
          final track = _parseSongRenderer(renderer);
          if (track != null && seenIds.add(track.externalId)) {
            tracks.add(track);
          }
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final item in node) {
          walk(item);
        }
      }
    }

    walk(root);
    return tracks;
  }

  RemoteTrack? _parseSongRenderer(Map<dynamic, dynamic> renderer) {
    final playlistData = renderer['playlistItemData'];
    var videoId = playlistData is Map
        ? playlistData['videoId']?.toString().trim()
        : null;
    if (videoId == null || videoId.isEmpty) {
      final overlay = renderer['overlay'];
      if (overlay is Map) {
        final nav =
            overlay['musicItemThumbnailOverlayRenderer']?['content']?['musicPlayButtonRenderer']?['playNavigationEndpoint']?['watchEndpoint'];
        if (nav is Map) {
          videoId = nav['videoId']?.toString().trim();
        }
      }
    }
    if (videoId == null || videoId.isEmpty) return null;

    final flexColumns = renderer['flexColumns'];
    if (flexColumns is! List || flexColumns.isEmpty) return null;

    final title = _extractColumnText(flexColumns[0]);
    if (title.isEmpty) return null;

    final subtitleRuns = flexColumns.length > 1
        ? _extractColumnRuns(flexColumns[1])
        : const <String>[];

    // Split subtitle runs by '•' bullet separator: [Artist, Album, Duration]
    final segments = _splitBulletSegments(subtitleRuns);
    String artist = 'YouTube Music';
    String album = 'Single';
    var duration = Duration.zero;

    if (segments.isNotEmpty) {
      final last = segments.last;
      final parsedDur = _parseDuration(last);
      if (parsedDur != null) {
        duration = parsedDur;
        if (segments.length >= 3) {
          artist = segments[segments.length - 3];
          album = segments[segments.length - 2];
        } else if (segments.length == 2) {
          artist = segments[0];
        }
      } else {
        artist = segments[0];
        if (segments.length >= 2) {
          album = segments[1];
        }
      }
    }

    final artworkUrl = _extractHighResArtwork(renderer['thumbnail']);

    return RemoteTrack(
      providerId: providerId,
      externalId: videoId,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      artworkUrl: artworkUrl,
      audioFormat: _preferOpus ? 'OPUS' : 'AAC',
      sampleRate: '48 kHz',
      bitDepth: 'Stream',
      licenseInfo: 'YouTube Music',
      attributionUrl: 'https://music.youtube.com/watch?v=$videoId',
    );
  }

  static String _extractColumnText(dynamic column) {
    return _extractColumnRuns(column).join();
  }

  static List<String> _extractColumnRuns(dynamic column) {
    if (column is! Map) return const [];
    final runs =
        column['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'];
    if (runs is! List) return const [];
    return [
      for (final run in runs)
        if (run is Map && run['text'] != null) run['text'].toString(),
    ];
  }

  static List<String> _splitBulletSegments(List<String> runs) {
    final joined = runs.join().trim();
    if (joined.isEmpty) return const [];
    return joined
        .split('•')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  static Duration? _parseDuration(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    final nums = parts.map(int.tryParse).toList();
    if (nums.any((n) => n == null)) return null;
    if (nums.length == 2) {
      return Duration(minutes: nums[0]!, seconds: nums[1]!);
    }
    return Duration(hours: nums[0]!, minutes: nums[1]!, seconds: nums[2]!);
  }

  static String? _extractHighResArtwork(dynamic thumbnail) {
    if (thumbnail is! Map) return null;
    final thumbs =
        thumbnail['musicThumbnailRenderer']?['thumbnail']?['thumbnails'];
    if (thumbs is! List || thumbs.isEmpty) return null;
    final last = thumbs.last;
    if (last is! Map) return null;
    var url = last['url']?.toString().trim();
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('//')) {
      url = 'https:$url';
    }
    if (!url.startsWith('https://')) return null;
    // Upgrade Google usercontent thumbnail size to crisp 544x544 square art
    return url.replaceAll(RegExp(r'=w\d+-h\d+[^&?]*'), '=w544-h544-l90-rj');
  }

  void close() => _client.close();
}
