import 'package:flutter/foundation.dart';
import '../../../core/services/json_store.dart';
import '../../../core/utils/platform_env.dart';

/// Lightweight persistent JSON store for the user's online music collection,
/// playlists, listening history, radio stations, recent searches, and local profile.
class OnlineCollectionService {
  const OnlineCollectionService();

  static const String _fileName = 'sonora_online_collection.json';

  static Map<String, dynamic>? _testStore;

  @visibleForTesting
  static void setTestData(Map<String, dynamic>? data) {
    _testStore = data != null ? Map<String, dynamic>.from(data) : null;
  }

  @visibleForTesting
  static void resetForTesting() {
    _testStore = null;
  }

  Future<Map<String, dynamic>> load() async {
    if (isFlutterTest) {
      return _testStore ?? const {};
    }
    return await readJsonFile(_fileName) ?? const {};
  }

  Future<void> save(Map<String, dynamic> data) async {
    if (isFlutterTest) {
      _testStore = Map<String, dynamic>.from(data);
      return;
    }
    await writeJsonFile(_fileName, data);
  }
}
