import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../utils/platform_env.dart';

Future<File?> _resolveFile(
  String fileName, {
  required bool useDocumentsOnMobile,
}) async {
  if (isFlutterTest) return null;
  try {
    final dir = (useDocumentsOnMobile && !isDesktop)
        ? await getApplicationDocumentsDirectory()
        : await getApplicationSupportDirectory();
    return File(p.join(dir.path, fileName));
  } catch (_) {
    return null;
  }
}

/// Reads a JSON object from [fileName] on IO platforms, returning `null` if missing or corrupt.
Future<Map<String, dynamic>?> readJsonFile(
  String fileName, {
  bool useDocumentsOnMobile = false,
}) async {
  final file = await _resolveFile(
    fileName,
    useDocumentsOnMobile: useDocumentsOnMobile,
  );
  if (file == null) return null;
  try {
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
  } catch (_) {
    // Ignore corrupt JSON files.
  }
  return null;
}

/// Writes [data] as JSON to [fileName] on IO platforms.
Future<void> writeJsonFile(
  String fileName,
  Map<String, dynamic> data, {
  bool useDocumentsOnMobile = false,
}) async {
  final file = await _resolveFile(
    fileName,
    useDocumentsOnMobile: useDocumentsOnMobile,
  );
  if (file == null) return;
  try {
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(data), flush: true);
  } catch (_) {
    // Best-effort persistence.
  }
}
