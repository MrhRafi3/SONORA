import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../domain/music_catalog_provider.dart';
import '../../domain/remote_track.dart';
import '../providers/youtube_music_provider_adapter.dart';

/// Aggregated search response across one or more online [MusicCatalogProvider]s.
@immutable
class UnifiedSearchResult {
  const UnifiedSearchResult({
    required this.tracks,
    required this.hasMore,
    this.providerErrors = const {},
  });

  final List<RemoteTrack> tracks;
  final bool hasMore;
  final Map<String, String> providerErrors;

  bool get hasErrors => providerErrors.isNotEmpty;
}

class _CachedSearchEntry {
  const _CachedSearchEntry({required this.result, required this.expiresAt});

  final UnifiedSearchResult result;
  final DateTime expiresAt;
}

/// Aggregates online catalog providers with bounded in-memory TTL caching,
/// in-flight request deduplication, and track deduplication.
class UnifiedCatalogRepository {
  UnifiedCatalogRepository({
    required List<MusicCatalogProvider> providers,
    DateTime Function()? clock,
    this.cacheTtl = const Duration(minutes: 5),
    this.maxCacheEntries = 50,
    this.providerTimeout = const Duration(seconds: 6),
  }) : _providers = List.unmodifiable(providers),
       _clock = clock ?? DateTime.now;

  final List<MusicCatalogProvider> _providers;
  final DateTime Function() _clock;
  final Duration cacheTtl;
  final int maxCacheEntries;
  final Duration providerTimeout;

  final Map<String, _CachedSearchEntry> _cache = {};
  final Map<String, Future<UnifiedSearchResult>> _inFlight = {};

  /// Searches all enabled providers (or a single [providerId]) in parallel.
  ///
  /// When [onPartialResult] is provided, progressive results are emitted as
  /// each provider completes so faster providers render immediately.
  Future<UnifiedSearchResult> searchTracks(
    String query, {
    int limit = 20,
    int page = 1,
    String? providerId,
    void Function(UnifiedSearchResult partial)? onPartialResult,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return Future.value(
        const UnifiedSearchResult(tracks: [], hasMore: false),
      );
    }

    final cacheKey =
        '${trimmed.toLowerCase()}::p$page::l$limit::${providerId ?? 'all'}';
    final cached = _cache[cacheKey];
    if (cached != null && _clock().isBefore(cached.expiresAt)) {
      return Future.value(cached.result);
    }

    final pending = _inFlight[cacheKey];
    if (pending != null) {
      return pending;
    }

    final future = _executeSearch(
      query: trimmed,
      limit: limit,
      page: page,
      providerId: providerId,
      cacheKey: cacheKey,
      onPartialResult: onPartialResult,
    );
    _inFlight[cacheKey] = future;
    return future;
  }

  Future<UnifiedSearchResult> _executeSearch({
    required String query,
    required int limit,
    required int page,
    required String? providerId,
    required String cacheKey,
    void Function(UnifiedSearchResult partial)? onPartialResult,
  }) async {
    try {
      final targets = providerId == null
          ? _providers
          : _providers.where((p) => p.providerId == providerId).toList();

      if (targets.isEmpty) {
        return const UnifiedSearchResult(tracks: [], hasMore: false);
      }

      final providerErrors = <String, String>{};
      final seenCanonical = <String>{};
      final seenTitleArtist = <String>{};
      final combined = <RemoteTrack>[];
      var anyHasMore = false;

      UnifiedSearchResult buildSnapshot() {
        final ranked = YouTubeMusicProviderAdapter.rankOriginalTracks(
          combined,
          query,
        );
        return UnifiedSearchResult(
          tracks: List.unmodifiable(ranked),
          hasMore: anyHasMore,
          providerErrors: Map.unmodifiable(providerErrors),
        );
      }

      await Future.wait(
        targets.map((provider) async {
          try {
            final resultPage = await provider
                .searchTracks(query, limit: limit, page: page)
                .timeout(providerTimeout);
            if (resultPage.hasMore) anyHasMore = true;

            var added = false;
            for (final track in resultPage.tracks) {
              if (!seenCanonical.add(track.canonicalId)) continue;
              final dedupeKey =
                  '${track.title.toLowerCase().trim()}::${track.artist.toLowerCase().trim()}';
              if (!seenTitleArtist.add(dedupeKey)) continue;
              combined.add(track);
              added = true;
            }
            if (added && onPartialResult != null) {
              onPartialResult(buildSnapshot());
            }
          } catch (e) {
            providerErrors[provider.providerId] = e.toString();
          }
        }),
      );

      final result = buildSnapshot();

      // Only cache clean or partially successful responses
      if (providerErrors.length < targets.length) {
        _storeCache(cacheKey, result);
      }

      return result;
    } finally {
      _inFlight.remove(cacheKey);
    }
  }

  void _storeCache(String key, UnifiedSearchResult result) {
    if (_cache.length >= maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = _CachedSearchEntry(
      result: result,
      expiresAt: _clock().add(cacheTtl),
    );
  }

  void clearCache() => _cache.clear();
}
