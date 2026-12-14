import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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

  Future<File?> _file() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final dir = await getApplicationSupportDirectory();
      return File(p.join(dir.path, _fileName));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> load() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return _testStore ?? const {};
    }
    final file = await _file();
    if (file == null) return const {};
    try {
      if (!await file.exists()) return const {};
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // Fall back safely on corrupt storage.
    }
    return const {};
  }

  Future<void> save(Map<String, dynamic> data) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _testStore = Map<String, dynamic>.from(data);
      return;
    }
    final file = await _file();
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // Best-effort persistence.
    }
  }
}
