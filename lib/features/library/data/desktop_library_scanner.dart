import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../../../core/constants/app_constants.dart';
import '../../../core/services/artwork_cache_service.dart';
import '../../../core/services/audio_metadata_service.dart';
import 'android_media_scanner.dart';
import 'music_file_filter.dart';

/// Discovers and imports local audio files on desktop platforms (macOS/Windows/Linux)
/// using `file_picker`, `AudioMetadataService`, and `MusicFileFilter`.
class DesktopLibraryScanner {
  DesktopLibraryScanner({
    this.metadataService = const AudioMetadataService(),
    this.artworkCacheService = const ArtworkCacheService(),
    MusicFileFilter? fileFilter,
  }) : fileFilter = fileFilter ?? MusicFileFilter();

  static const String platformSourceId = 'desktop_filesystem';

  final AudioMetadataService metadataService;
  final ArtworkCacheService artworkCacheService;
  final MusicFileFilter fileFilter;

  /// Prompts the user to pick a music folder on desktop.
  Future<String?> pickFolder() {
    return FilePicker.getDirectoryPath(dialogTitle: 'Select Music Folder');
  }

  /// Prompts the user to pick one or more audio files on desktop.
  Future<List<String>> pickAudioFiles() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Import Audio Files',
      type: FileType.custom,
      allowedExtensions: AppConstants.supportedAudioExtensions,
    );
    return files
        .map((f) => f.path)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
  }

  /// Recursively scans [rootPath] for valid music files without throwing on
  /// inaccessible subdirectories.
  Future<List<ExtractedScanItem>> scanDirectory(String rootPath) async {
    if (rootPath.trim().isEmpty) return const <ExtractedScanItem>[];
    final rootDir = Directory(rootPath);
    if (!await rootDir.exists()) return const <ExtractedScanItem>[];

    final candidatePaths = <String>[];
    final pendingDirs = <Directory>[rootDir];
    final visitedDirs = <String>{};

    while (pendingDirs.isNotEmpty) {
      final current = pendingDirs.removeLast();
      final canonicalDir = p.normalize(current.path).toLowerCase();
      if (!visitedDirs.add(canonicalDir)) continue;

      try {
        await for (final entity in current.list(followLinks: false)) {
          if (entity is Directory) {
            final name = p.basename(entity.path);
            if (!name.startsWith('.')) {
              pendingDirs.add(entity);
            }
          } else if (entity is File) {
            if (fileFilter.isMusicFile(entity.path, checkNoMedia: true)) {
              candidatePaths.add(entity.path);
            }
          }
        }
      } on FileSystemException {
        // Skip unreadable/permission-denied subdirectories safely.
      }
    }

    if (candidatePaths.isEmpty) return const <ExtractedScanItem>[];
    return _extractItemsForPaths(candidatePaths);
  }

  /// Scans an explicit list of user-selected file paths.
  Future<List<ExtractedScanItem>> scanFilePaths(List<String> paths) async {
    final validPaths = <String>[];
    final seen = <String>{};
    for (final rawPath in paths) {
      if (rawPath.trim().isEmpty) continue;
      final normalized = p.normalize(rawPath);
      if (!seen.add(normalized.toLowerCase())) continue;
      final file = File(normalized);
      try {
        if (!await file.exists()) continue;
      } on FileSystemException {
        continue;
      }
      if (fileFilter.isMusicFile(normalized, checkNoMedia: false)) {
        validPaths.add(normalized);
      }
    }
    if (validPaths.isEmpty) return const <ExtractedScanItem>[];
    return _extractItemsForPaths(validPaths);
  }

  Future<List<ExtractedScanItem>> _extractItemsForPaths(
    List<String> candidatePaths,
  ) async {
    final items = <ExtractedScanItem>[];
    final writtenArtKeys = <String, String>{};
    const chunkSize = 25;

    for (var start = 0; start < candidatePaths.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, candidatePaths.length);
      final chunk = candidatePaths.sublist(start, end);

      final parsedBatch = await Isolate.run(
        () => _extractDesktopMetadataBatch(chunk),
      );

      for (var i = 0; i < chunk.length; i++) {
        final filePath = chunk[i];
        final meta = parsedBatch[i];
        if (meta == null) continue;

        String? artworkPath;
        if (meta.artworkBytes != null && meta.artworkBytes!.isNotEmpty) {
          final artKey = '${meta.album ?? meta.title}_${meta.artist}';
          if (writtenArtKeys.containsKey(artKey)) {
            artworkPath = writtenArtKeys[artKey];
          } else {
            artworkPath = await artworkCacheService.saveArtworkBytes(
              artKey,
              meta.artworkBytes,
              prune: false,
            );
            if (artworkPath != null) {
              writtenArtKeys[artKey] = artworkPath;
            }
          }
        }

        final canonical = p.normalize(filePath).replaceAll('\\', '/');
        final trackId =
            'desktop_${sha1.convert(utf8.encode(canonical)).toString()}';

        items.add(
          ExtractedScanItem(
            id: trackId,
            sourceUri: Uri.file(filePath).toString(),
            filePath: filePath,
            title: meta.title,
            artist: meta.artist,
            album: meta.album,
            albumArtist: meta.albumArtist,
            duration: Duration(milliseconds: meta.durationMs),
            fileExtension: meta.fileExtension,
            fileSizeBytes: meta.fileSizeBytes,
            bitrateKbps: meta.bitrateKbps,
            sampleRateHz: meta.sampleRateHz,
            bitDepth: meta.bitDepth,
            trackNumber: meta.trackNumber,
            discNumber: meta.discNumber,
            year: meta.year,
            genre: meta.genre,
            artworkPath: artworkPath,
            platformSource: platformSourceId,
          ),
        );
      }
    }

    if (writtenArtKeys.isNotEmpty) {
      await artworkCacheService.pruneDiskCache();
    }

    return items;
  }
}

class _DesktopMetaResult {
  const _DesktopMetaResult({
    required this.title,
    this.artist,
    this.album,
    this.albumArtist,
    required this.durationMs,
    required this.fileExtension,
    required this.fileSizeBytes,
    this.bitrateKbps,
    this.sampleRateHz,
    this.bitDepth,
    this.trackNumber,
    this.discNumber,
    this.year,
    this.genre,
    this.artworkBytes,
  });

  final String title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final int durationMs;
  final String fileExtension;
  final int fileSizeBytes;
  final int? bitrateKbps;
  final int? sampleRateHz;
  final int? bitDepth;
  final int? trackNumber;
  final int? discNumber;
  final int? year;
  final String? genre;
  final Uint8List? artworkBytes;
}

Future<List<_DesktopMetaResult?>> _extractDesktopMetadataBatch(
  List<String> filePaths,
) async {
  const service = AudioMetadataService();
  final results = <_DesktopMetaResult?>[];
  for (final path in filePaths) {
    final file = File(path);
    try {
      if (!file.existsSync()) {
        results.add(null);
        continue;
      }
      final meta = await service.extractMetadata(file, extractArtwork: true);
      results.add(
        _DesktopMetaResult(
          title: meta.title,
          artist: meta.artist,
          album: meta.album,
          albumArtist: meta.albumArtist,
          durationMs: meta.duration.inMilliseconds,
          fileExtension: meta.fileExtension,
          fileSizeBytes: meta.fileSizeBytes,
          bitrateKbps: meta.bitrateKbps,
          sampleRateHz: meta.sampleRateHz,
          bitDepth: meta.bitDepth,
          trackNumber: meta.trackNumber,
          discNumber: meta.discNumber,
          year: meta.year,
          genre: meta.genre,
          artworkBytes: meta.artworkBytes,
        ),
      );
    } catch (_) {
      results.add(null);
    }
  }
  return results;
}
