import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Picks and persists user-selected local images (profile avatars, playlist covers)
/// inside app support storage so they survive app restarts without external permissions.
class LocalImageService {
  const LocalImageService();

  static Future<String?> Function(String folder)? _testPickerOverride;

  @visibleForTesting
  static void setTestPickerOverride(
    Future<String?> Function(String folder)? override,
  ) {
    _testPickerOverride = override;
  }

  Future<String?> pickAndPersistImage({required String folder}) async {
    if (_testPickerOverride != null) {
      return _testPickerOverride!(folder);
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      final sourcePath = files.firstOrNull?.path;
      if (sourcePath == null || sourcePath.isEmpty) return null;

      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) return null;

      final dir = await getApplicationSupportDirectory();
      final targetDir = Directory(p.join(dir.path, 'sonora_media', folder));
      await targetDir.create(recursive: true);

      final ext = p.extension(sourcePath).isNotEmpty
          ? p.extension(sourcePath)
          : '.jpg';
      final fileName = '${folder}_${DateTime.now().microsecondsSinceEpoch}$ext';
      final targetPath = p.join(targetDir.path, fileName);
      await sourceFile.copy(targetPath);
      return targetPath;
    } catch (_) {
      return null;
    }
  }

  Future<void> deletePersistedImage(String? path) async {
    if (path == null || path.isEmpty) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}
