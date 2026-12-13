import 'package:flutter/foundation.dart';
import 'remote_track.dart';

/// Paginated search result from an online [MusicCatalogProvider].
@immutable
class CatalogSearchPage {
  const CatalogSearchPage({
    required this.tracks,
    required this.page,
    required this.hasMore,
  });

  final List<RemoteTrack> tracks;
  final int page;
  final bool hasMore;
}

/// Exception thrown when an online catalog provider query fails.
class CatalogProviderException implements Exception {
  const CatalogProviderException(
    this.providerId,
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  final String providerId;
  final String message;
  final int? statusCode;
  final bool isNetworkError;

  @override
  String toString() => '[$providerId] $message';
}

/// Abstract contract for online open-catalog music providers.
abstract class MusicCatalogProvider {
  /// Stable provider identifier (e.g., `'audius'`, `'internet_archive'`).
  String get providerId;

  /// Human-readable provider badge label.
  String get displayName;

  /// Searches remote tracks matching [query] with 1-based [page] pagination.
  Future<CatalogSearchPage> searchTracks(
    String query, {
    int limit = 20,
    int page = 1,
  });

  /// Returns curated/trending tracks for discovery.
  Future<List<RemoteTrack>> getTrendingTracks({int limit = 20});
}
