import '../../../core/services/json_store.dart';
import '../../../core/utils/platform_env.dart';
import '../../collection/domain/collection_models.dart';
import '../../player/domain/ui_track.dart';

/// Lightweight disk cache for the Home feed so cold starts render real
/// catalog metadata immediately without waiting for network requests.
class HomeFeedCacheService {
  const HomeFeedCacheService();

  static const _fileName = 'sonora_home_feed_cache.json';

  Future<
    ({
      String genre,
      List<UiTrack> trending,
      List<UiTrack> discover,
      List<UiTrack> newReleases,
    })?
  >
  load() async {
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

      return (
        genre: (decoded['genre'] as String?) ?? 'All',
        trending: parseList('trending'),
        discover: parseList('discover'),
        newReleases: parseList('newReleases'),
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
  }) async {
    if (isFlutterTest) return;
    try {
      final payload = {
        'genre': genre,
        'savedAt': DateTime.now().toIso8601String(),
        'trending': trending.map(uiTrackToJson).toList(),
        'discover': discover.map(uiTrackToJson).toList(),
        'newReleases': newReleases.map(uiTrackToJson).toList(),
      };
      await writeJsonFile(_fileName, payload, useDocumentsOnMobile: true);
    } catch (_) {
      // Cache writes are best-effort and must never block UI or playback.
    }
  }
}
