import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../domain/download_models.dart';
import '../domain/provider_download_adapter.dart';

/// Manages app-private persistent storage for offline audio downloads and
/// temporary `.part` files with strict path containment guarantees.
class DownloadStorageService {
  DownloadStorageService({this.customRootDir});

  /// Optional custom root directory for deterministic tests or sandboxing.
  final Directory? customRootDir;

  Future<Directory> getDownloadsRootDir() async {
    if (customRootDir != null) {
      if (!await customRootDir!.exists()) {
        await customRootDir!.create(recursive: true);
      }
      return customRootDir!;
    }
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(supportDir.path, 'downloads'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> getAudioDir() async {
    final root = await getDownloadsRootDir();
    final dir = Directory(p.join(root.path, 'audio'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> getTempDir() async {
    final root = await getDownloadsRootDir();
    final dir = Directory(p.join(root.path, 'tmp'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Sanitizes an audio file extension against the allowlist.
  String sanitizeExtension(String extension) {
    final cleaned = extension.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]'),
      '',
    );
    if (kAllowedAudioExtensions.contains(cleaned)) {
      return cleaned;
    }
    return 'm4a';
  }

  /// Produces a deterministic, traversal-safe base filename from [canonicalId].
  String safeBaseName(String canonicalId) {
    return sha1.convert(utf8.encode(canonicalId)).toString();
  }

  /// Returns the managed destination path for a completed audio file.
  Future<String> finalFilePathFor({
    required String canonicalId,
    required String extension,
  }) async {
    final dir = await getAudioDir();
    final safeExt = sanitizeExtension(extension);
    final fileName = '${safeBaseName(canonicalId)}.$safeExt';
    final fullPath = p.normalize(p.join(dir.path, fileName));
    if (!await isPathWithinDownloadsDir(fullPath)) {
      throw const DownloadException(
        'Computed download file path escaped app-private downloads directory.',
      );
    }
    return fullPath;
  }

  /// Returns the managed temporary `.part` path for an in-progress download.
  Future<String> tempPartPathFor({
    required String canonicalId,
    required String extension,
  }) async {
    final dir = await getTempDir();
    final safeExt = sanitizeExtension(extension);
    final fileName = '${safeBaseName(canonicalId)}.$safeExt.part';
    final fullPath = p.normalize(p.join(dir.path, fileName));
    if (!await isPathWithinDownloadsDir(fullPath)) {
      throw const DownloadException(
        'Computed temp file path escaped app-private downloads directory.',
      );
    }
    return fullPath;
  }

  /// Verifies that [candidatePath] resolves strictly inside the managed
  /// app-private downloads root directory (blocking `..` traversal & symlinks).
  Future<bool> isPathWithinDownloadsDir(String? candidatePath) async {
    if (candidatePath == null || candidatePath.trim().isEmpty) return false;
    final root = await getDownloadsRootDir();
    final normalizedRoot = p.normalize(p.absolute(root.path));
    final normalizedCandidate = p.normalize(p.absolute(candidatePath));

    if (normalizedCandidate == normalizedRoot) return false;
    return p.isWithin(normalizedRoot, normalizedCandidate);
  }

  /// Verifies an existing local audio file is present and non-empty.
  bool verifyLocalFileExistsSync(String? filePath) {
    if (filePath == null || filePath.trim().isEmpty) return false;
    final file = File(filePath);
    if (!file.existsSync()) return false;
    try {
      return file.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Verifies integrity of [partFile] and atomically promotes it to [finalPath].
  ///
  /// Throws [DownloadException] if the file is missing, empty, or does not
  /// match [expectedBytes] (when provided and > 0).
  Future<int> promotePartFile({
    required File partFile,
    required String finalPath,
    int? expectedBytes,
  }) async {
    if (!await isPathWithinDownloadsDir(partFile.path) ||
        !await isPathWithinDownloadsDir(finalPath)) {
      throw const DownloadException(
        'Refusing to promote file outside managed downloads storage.',
      );
    }

    if (!await partFile.exists()) {
      throw const DownloadException(
        'Temporary download file is missing before finalization.',
      );
    }

    final actualSize = await partFile.length();
    if (actualSize <= 0) {
      await _safeDelete(partFile);
      throw const DownloadException(
        'Downloaded audio file was empty and discarded.',
      );
    }

    if (expectedBytes != null && expectedBytes > 0) {
      if (actualSize != expectedBytes) {
        throw DownloadException(
          'Download integrity check failed: expected $expectedBytes bytes, got $actualSize bytes.',
        );
      }
    }

    final dest = File(finalPath);
    if (!await dest.parent.exists()) {
      await dest.parent.create(recursive: true);
    }
    if (await dest.exists()) {
      await dest.delete();
    }

    try {
      await partFile.rename(finalPath);
    } on FileSystemException {
      // Cross-device fallback: copy, verify length, then delete source.
      await partFile.copy(finalPath);
      final copiedSize = await dest.length();
      if (copiedSize != actualSize) {
        await _safeDelete(dest);
        throw const DownloadException(
          'Failed to finalize downloaded audio file cleanly.',
        );
      }
      await _safeDelete(partFile);
    }

    return actualSize;
  }

  /// Safely deletes a file ONLY if it resides within the managed downloads dir.
  /// Returns true if a file existed and was deleted.
  Future<bool> deleteManagedFile(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return false;
    if (!await isPathWithinDownloadsDir(filePath)) {
      return false;
    }
    final file = File(filePath);
    return _safeDelete(file);
  }

  Future<bool> _safeDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Deletes orphaned `.part` files not present in [activeTempPaths].
  Future<int> cleanupOrphanTempFiles(Set<String> activeTempPaths) async {
    final normalizedActive = {
      for (final path in activeTempPaths) p.normalize(p.absolute(path)),
    };
    final tmpDir = await getTempDir();
    var removed = 0;
    try {
      await for (final entity in tmpDir.list(
        recursive: false,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final normalized = p.normalize(p.absolute(entity.path));
        if (!normalizedActive.contains(normalized)) {
          if (await deleteManagedFile(entity.path)) {
            removed++;
          }
        }
      }
    } catch (_) {}
    return removed;
  }

  /// Deletes orphaned audio files not present in [validFinalPaths].
  Future<int> cleanupOrphanAudioFiles(Set<String> validFinalPaths) async {
    final normalizedValid = {
      for (final path in validFinalPaths) p.normalize(p.absolute(path)),
    };
    final audioDir = await getAudioDir();
    var removed = 0;
    try {
      await for (final entity in audioDir.list(
        recursive: false,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final normalized = p.normalize(p.absolute(entity.path));
        if (!normalizedValid.contains(normalized)) {
          if (await deleteManagedFile(entity.path)) {
            removed++;
          }
        }
      }
    } catch (_) {}
    return removed;
  }

  /// Calculates total bytes used in `downloads/audio/` and `downloads/tmp/`.
  Future<({int audioBytes, int tempBytes})> calculateStorageBytes() async {
    final audioBytes = await _dirSize(await getAudioDir());
    final tempBytes = await _dirSize(await getTempDir());
    return (audioBytes: audioBytes, tempBytes: tempBytes);
  }

  Future<int> _dirSize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    try {
      await for (final entity in dir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          total += await entity.length();
        }
      }
    } catch (_) {}
    return total;
  }
}
