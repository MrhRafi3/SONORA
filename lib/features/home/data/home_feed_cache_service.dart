import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/utils/platform_env.dart';
import '../../collection/domain/collection_models.dart';
import '../../player/domain/ui_track.dart';

/// Lightweight disk cache for the Home feed so cold starts render real
/// catalog metadata immediately without waiting for network requests.
class HomeFeedCacheService {
  const HomeFeedCacheService();

  static const _fileName = 'sonora_home_feed_cache.json';

  Future<File> _cacheFile() async {
    final dir = isDesktop
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, _fileName));
  }

  Future<
    ({
      String genre,
      List<UiTrack> trending,
      List<UiTrack> discover,
      List<UiTrack> newReleases,
    })?
  >
  load() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return null;
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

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
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final file = await _cacheFile();
      final payload = {
        'genre': genre,
        'savedAt': DateTime.now().toIso8601String(),
        'trending': trending.map(uiTrackToJson).toList(),
        'discover': discover.map(uiTrackToJson).toList(),
        'newReleases': newReleases.map(uiTrackToJson).toList(),
      };
      await file.writeAsString(jsonEncode(payload), flush: false);
    } catch (_) {
      // Cache writes are best-effort and must never block UI or playback.
    }
  }
}
