import '../../../core/services/json_store.dart';
import '../../../core/utils/platform_env.dart';
import '../../collection/domain/collection_models.dart';
import '../../player/domain/ui_track.dart';

/// Cached snapshot returned by [HomeFeedCacheService.load].
///
/// Stale entries are intentionally preserved so offline sessions and failed
/// refreshes never replace valid cached recommendations with empty screens.
class HomeFeedCacheSnapshot {
  const HomeFeedCacheSnapshot({
    required this.genre,
    required this.trending,
    required this.discover,
    required this.newReleases,
    this.personalized = const [],
    this.savedAt,
    this.personalizedSavedAt,
  });

  final String genre;
  final List<UiTrack> trending;
  final List<UiTrack> discover;
  final List<UiTrack> newReleases;
  final List<UiTrack> personalized;
  final DateTime? savedAt;
  final DateTime? personalizedSavedAt;

  static const Duration publicTtl = Duration(hours: 6);
  static const Duration personalizedTtl = Duration(hours: 3);

  bool isPublicStale(DateTime now) =>
      savedAt == null || now.difference(savedAt!) >= publicTtl;

  bool isPersonalizedStale(DateTime now) =>
      personalizedSavedAt == null ||
      now.difference(personalizedSavedAt!) >= personalizedTtl;
}

/// Lightweight disk cache for the Home feed so cold starts render real
/// catalog metadata immediately without waiting for network requests.
class HomeFeedCacheService {
  const HomeFeedCacheService();

  static const _fileName = 'sonora_home_feed_cache.json';

  Future<HomeFeedCacheSnapshot?> load() async {
    if (isFlutterTest) return null;
    try {
      final decoded = await readJsonFile(_fileName, useDocumentsOnMobile: true);
      if (decoded == null) return null;

      List<UiTrack> parseList(String key) {
        final rawList = decoded[key] as List<dynamic>? ?? const [];
        return rawList
            .whereType<Map<String, dynamic>>()
            .map(uiTrackFromJson)
            .toList(growable: false);
      }

      return HomeFeedCacheSnapshot(
        genre: (decoded['genre'] as String?) ?? 'All',
        trending: parseList('trending'),
        discover: parseList('discover'),
        newReleases: parseList('newReleases'),
        personalized: parseList('personalized'),
        savedAt: DateTime.tryParse((decoded['savedAt'] as String?) ?? ''),
        personalizedSavedAt: DateTime.tryParse(
          (decoded['personalizedSavedAt'] as String?) ?? '',
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save({
    required String genre,
    required List<UiTrack> trending,
    required List<UiTrack> discover,
    required List<UiTrack> newReleases,
    List<UiTrack> personalized = const [],
  }) async {
    if (isFlutterTest) return;
    try {
      final nowIso = DateTime.now().toIso8601String();
      final payload = {
        'genre': genre,
        'savedAt': nowIso,
        'personalizedSavedAt': personalized.isNotEmpty ? nowIso : null,
        'trending': trending.map(uiTrackToJson).toList(),
        'discover': discover.map(uiTrackToJson).toList(),
        'newReleases': newReleases.map(uiTrackToJson).toList(),
        'personalized': personalized.map(uiTrackToJson).toList(),
      };
      await writeJsonFile(_fileName, payload, useDocumentsOnMobile: true);
    } catch (_) {
      // Cache writes are best-effort and must never block UI or playback.
    }
  }

  /// Clears only derived personalized tracks while preserving public cached
  /// catalog shelves so Home remains populated immediately after a reset.
  Future<void> clearPersonalized() async {
    if (isFlutterTest) return;
    try {
      final decoded = await readJsonFile(_fileName, useDocumentsOnMobile: true);
      if (decoded == null) return;
      final updated = Map<String, dynamic>.from(decoded)
        ..['personalized'] = const <dynamic>[]
        ..['personalizedSavedAt'] = null;
      await writeJsonFile(_fileName, updated, useDocumentsOnMobile: true);
    } catch (_) {}
  }
}
