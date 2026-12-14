import 'dart:async';
import 'package:flutter/foundation.dart';
import 'media_source_ref.dart';

/// Returns a redacted representation of [uri] with query parameters and
/// fragment stripped so signed URLs or tokens are never logged.
String redactUriForLogging(Uri uri) {
  if (!uri.hasScheme) return uri.path;
  final portPart = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme}://${uri.host}$portPart${uri.path}';
}

/// Ephemeral resolved stream URL and request headers for a remote track.
///
/// Never persisted to disk or SQLite; held in memory only until [expiresAt].
@immutable
class ResolvedStream {
  ResolvedStream({
    required this.uri,
    Map<String, String>? headers,
    this.expiresAt,
    this.isLiveStream = false,
    this.contentType,
    this.providerId,
  }) : headers = headers != null ? Map.unmodifiable(headers) : null;

  final Uri uri;
  final Map<String, String>? headers;
  final DateTime? expiresAt;
  final bool isLiveStream;
  final String? contentType;
  final String? providerId;

  /// Returns true if this stream URL has expired or falls within [safetyMargin]
  /// of [expiresAt].
  bool isExpired({
    DateTime? now,
    Duration safetyMargin = const Duration(seconds: 30),
  }) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    final effectiveNow = now ?? DateTime.now();
    return !effectiveNow.add(safetyMargin).isBefore(expiry);
  }
}

/// Typed exception for remote stream URL resolution failures.
class StreamResolutionException implements Exception {
  const StreamResolutionException(
    this.message, {
    this.cause,
    this.isNetworkError = false,
    this.isExpired = false,
    this.providerId,
    this.statusCode,
    this.stage,
  });

  final String message;
  final Object? cause;
  final bool isNetworkError;
  final bool isExpired;
  final String? providerId;
  final int? statusCode;
  final String? stage;

  @override
  String toString() => message;
}

/// Provider-specific contract for resolving a [RemoteMediaSource] into a
/// playable [ResolvedStream] just before playback.
abstract class StreamUrlResolver {
  /// Stable provider identifier (e.g., `'audius'`, `'internet_archive'`).
  String get providerId;

  /// Resolves [source] to a playable stream URI and optional HTTP headers.
  Future<ResolvedStream> resolveStreamUrl(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  });
}

/// Coordinates just-in-time stream URL resolution, in-memory TTL caching,
/// and concurrent request deduplication across providers.
class StreamResolverRegistry {
  StreamResolverRegistry({
    Iterable<StreamUrlResolver> resolvers = const [],
    DateTime Function()? clock,
  }) : _resolvers = Map.unmodifiable({
         for (final resolver in resolvers) resolver.providerId: resolver,
       }),
       _clock = clock ?? DateTime.now;

  final Map<String, StreamUrlResolver> _resolvers;
  final DateTime Function() _clock;
  final Map<String, ResolvedStream> _cache = {};
  final Map<String, Future<ResolvedStream>> _inFlight = {};
  final Map<String, Future<ResolvedStream>> _inFlightRefresh = {};

  /// Whether a resolver is registered for [providerId].
  bool hasResolver(String providerId) => _resolvers.containsKey(providerId);

  /// Resolves [source] using its registered provider, deduplicating concurrent
  /// requests and refreshing expired in-memory entries automatically.
  Future<ResolvedStream> resolve(
    RemoteMediaSource source, {
    bool forceRefresh = false,
  }) {
    final resolver = _resolvers[source.providerId];
    if (resolver == null) {
      return Future.error(
        StreamResolutionException(
          'No stream resolver registered for provider "${source.providerId}".',
        ),
      );
    }

    final key = source.canonicalId;

    if (!forceRefresh) {
      final cached = _cache[key];
      if (cached != null && !cached.isExpired(now: _clock())) {
        return Future.value(cached);
      }
      final pending = _inFlight[key];
      if (pending != null) {
        return pending;
      }
      final future = _executeResolve(
        resolver: resolver,
        source: source,
        key: key,
        forceRefresh: false,
        inFlightMap: _inFlight,
      );
      _inFlight[key] = future;
      return future;
    }

    _cache.remove(key);
    final pendingRefresh = _inFlightRefresh[key];
    if (pendingRefresh != null) {
      return pendingRefresh;
    }
    final future = _executeResolve(
      resolver: resolver,
      source: source,
      key: key,
      forceRefresh: true,
      inFlightMap: _inFlightRefresh,
    );
    _inFlightRefresh[key] = future;
    return future;
  }

  Future<ResolvedStream> _executeResolve({
    required StreamUrlResolver resolver,
    required RemoteMediaSource source,
    required String key,
    required bool forceRefresh,
    required Map<String, Future<ResolvedStream>> inFlightMap,
  }) async {
    try {
      final resolved = await resolver.resolveStreamUrl(
        source,
        forceRefresh: forceRefresh,
      );
      if (!resolved.isExpired(now: _clock())) {
        _cache[key] = resolved;
      }
      return resolved;
    } finally {
      inFlightMap.remove(key);
    }
  }

  /// Evicts any cached stream URL for [source].
  void invalidate(RemoteMediaSource source) {
    _cache.remove(source.canonicalId);
  }

  /// Clears all in-memory resolved stream URLs.
  void clearCache() {
    _cache.clear();
  }
}
