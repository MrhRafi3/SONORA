import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/platform_env.dart';
import '../domain/update_models.dart';

/// Cooperative cancellation token for in-flight APK downloads.
class UpdateCancelToken {
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

/// Selected APK asset and human-readable ABI label.
class SelectedApkAsset {
  const SelectedApkAsset({required this.asset, required this.abiLabel});

  final ReleaseAsset asset;
  final String abiLabel;
}

/// Service responsible for checking GitHub Releases, selecting the smallest
/// compatible Android APK for the device's ABI, downloading with progress,
/// and verifying SHA-256 against the release's `SHA256SUMS` asset.
class GitHubUpdateService {
  GitHubUpdateService({
    http.Client? httpClient,
    this.owner = AppConstants.githubOwner,
    this.repo = AppConstants.githubRepo,
    String? userAgent,
  }) : _httpClient = httpClient ?? http.Client(),
       _userAgent =
           userAgent ??
           'SONORA-$platformUserAgentName/${AppConstants.appVersion}';

  final http.Client _httpClient;
  final String owner;
  final String repo;
  final String _userAgent;

  static const Duration requestTimeout = Duration(seconds: 12);
  static const Duration downloadTimeout = Duration(minutes: 5);
  static const List<String> _knownSpecificAbis = <String>[
    'arm64-v8a',
    'armeabi-v7a',
    'x86_64',
    'x86',
  ];

  Uri get releasesApiUri => Uri.https(
    'api.github.com',
    '/repos/$owner/$repo/releases',
    {'per_page': '10'},
  );

  /// Fetches the highest-versioned published stable release (ignoring drafts
  /// and prereleases) and, when [allowApkSelection] is true, picks the smallest
  /// compatible APK for [supportedAbis].
  Future<AppReleaseInfo?> fetchLatestStableRelease({
    required List<String> supportedAbis,
    bool allowApkSelection = true,
  }) async {
    http.Response response;
    try {
      response = await _httpClient
          .get(
            releasesApiUri,
            headers: <String, String>{
              'Accept': 'application/vnd.github+json',
              'User-Agent': _userAgent,
            },
          )
          .timeout(requestTimeout);
    } on SocketException {
      throw const UpdateException(
        UpdateErrorKind.offline,
        'No internet connection. Connect to the internet to check for updates.',
      );
    } on http.ClientException {
      throw const UpdateException(
        UpdateErrorKind.offline,
        'Network request failed. Check your connection and try again.',
      );
    } on TimeoutException {
      throw const UpdateException(
        UpdateErrorKind.timeout,
        'GitHub took too long to respond. Please try again later.',
      );
    }

    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const UpdateException(
        UpdateErrorKind.rateLimited,
        'GitHub API rate limit reached. Please try again later.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw UpdateException(
        UpdateErrorKind.serverError,
        'Unable to reach GitHub Releases (HTTP ${response.statusCode}).',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const UpdateException(
        UpdateErrorKind.serverError,
        'Received an invalid response from GitHub Releases.',
      );
    }

    if (decoded is! List) return null;

    AppReleaseInfo? bestRelease;
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      final parsed = _parseRelease(
        item,
        supportedAbis: supportedAbis,
        allowApkSelection: allowApkSelection,
      );
      if (parsed == null) continue;
      if (parsed.isDraft ||
          parsed.isPrerelease ||
          parsed.version.isPreRelease) {
        continue;
      }
      if (bestRelease == null || parsed.version > bestRelease.version) {
        bestRelease = parsed;
      }
    }
    return bestRelease;
  }

  AppReleaseInfo? _parseRelease(
    Map<String, dynamic> json, {
    required List<String> supportedAbis,
    required bool allowApkSelection,
  }) {
    final isDraft = json['draft'] == true;
    final isPrerelease = json['prerelease'] == true;
    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    final version = SemanticVersion.tryParse(tagName);
    if (version == null) return null;

    final rawAssets = json['assets'];
    final assets = <ReleaseAsset>[];
    if (rawAssets is List) {
      for (final rawAsset in rawAssets) {
        if (rawAsset is! Map<String, dynamic>) continue;
        final name = (rawAsset['name'] as String?)?.trim() ?? '';
        final url = (rawAsset['browser_download_url'] as String?)?.trim() ?? '';
        final size = (rawAsset['size'] as num?)?.toInt() ?? 0;
        if (name.isEmpty || !url.startsWith('https://')) continue;
        assets.add(ReleaseAsset(name: name, downloadUrl: url, sizeBytes: size));
      }
    }

    final selected = allowApkSelection
        ? selectCompatibleApk(assets: assets, supportedAbis: supportedAbis)
        : null;
    final checksumAsset = findChecksumAsset(assets);

    final rawPublishedAt = json['published_at'] as String?;
    final publishedAt = rawPublishedAt != null
        ? DateTime.tryParse(rawPublishedAt)
        : null;

    return AppReleaseInfo(
      tagName: tagName,
      version: version,
      title: ((json['name'] as String?)?.trim().isNotEmpty ?? false)
          ? (json['name'] as String).trim()
          : tagName,
      releaseNotes: ((json['body'] as String?) ?? '').trim(),
      htmlUrl:
          (json['html_url'] as String?)?.trim() ??
          '${AppConstants.githubRepoUrl}/releases/tag/$tagName',
      isDraft: isDraft,
      isPrerelease: isPrerelease,
      publishedAt: publishedAt,
      assets: List.unmodifiable(assets),
      selectedApk: selected?.asset,
      selectedAbiLabel: allowApkSelection
          ? (selected?.abiLabel ?? 'Unsupported ABI')
          : 'GitHub Release',
      checksumAsset: checksumAsset,
    );
  }

  /// Finds the `SHA256SUMS` (or `SONORA-SHA256SUMS.txt`) checksum asset.
  static ReleaseAsset? findChecksumAsset(List<ReleaseAsset> assets) {
    for (final asset in assets) {
      final lower = asset.name.toLowerCase();
      if (lower == 'sha256sums' || lower == 'sha256sums.txt') {
        return asset;
      }
    }
    for (final asset in assets) {
      final lower = asset.name.toLowerCase();
      if (lower.contains('sha256sums')) {
        return asset;
      }
    }
    return null;
  }

  /// Selects the smallest compatible APK for [supportedAbis].
  ///
  /// Priority:
  /// 1. Exact ABI-specific APK matching the device's highest-priority ABI
  ///    (`arm64-v8a`, `armeabi-v7a`, `x86_64`).
  /// 2. Universal APK (`app-release.apk` or an `.apk` without any ABI tag)
  ///    when no ABI-specific APK matches or when [supportedAbis] is unknown.
  /// Never returns an APK built for an incompatible ABI.
  static SelectedApkAsset? selectCompatibleApk({
    required List<ReleaseAsset> assets,
    required List<String> supportedAbis,
  }) {
    final apkAssets = assets
        .where((asset) => asset.name.toLowerCase().endsWith('.apk'))
        .toList(growable: false);
    if (apkAssets.isEmpty) return null;

    final normalizedAbis = supportedAbis
        .map((abi) => abi.trim().toLowerCase())
        .where((abi) => abi.isNotEmpty)
        .toList(growable: false);
    if (normalizedAbis.isEmpty) return null;

    // 1. Prefer ABI-specific APK in the device's ABI preference order.
    for (final abi in normalizedAbis) {
      final matches = apkAssets
          .where((asset) => asset.name.toLowerCase().contains(abi))
          .toList(growable: false);
      if (matches.isNotEmpty) {
        matches.sort(_compareBySizeThenName);
        return SelectedApkAsset(asset: matches.first, abiLabel: abi);
      }
    }

    // 2. Fall back to Universal APK (never an APK tagged with another ABI).
    final universalCandidates = apkAssets
        .where((asset) {
          final lower = asset.name.toLowerCase();
          final hasSpecificAbi = _knownSpecificAbis.any(lower.contains);
          if (hasSpecificAbi) return false;
          return lower == 'app-release.apk' ||
              lower.contains('universal') ||
              !hasSpecificAbi;
        })
        .toList(growable: false);

    if (universalCandidates.isNotEmpty) {
      universalCandidates.sort((a, b) {
        final aExact = a.name.toLowerCase() == 'app-release.apk' ? 0 : 1;
        final bExact = b.name.toLowerCase() == 'app-release.apk' ? 0 : 1;
        if (aExact != bExact) return aExact.compareTo(bExact);
        return _compareBySizeThenName(a, b);
      });
      return SelectedApkAsset(
        asset: universalCandidates.first,
        abiLabel: 'Universal',
      );
    }

    return null;
  }

  static int _compareBySizeThenName(ReleaseAsset a, ReleaseAsset b) {
    if (a.sizeBytes > 0 && b.sizeBytes > 0 && a.sizeBytes != b.sizeBytes) {
      return a.sizeBytes.compareTo(b.sizeBytes);
    }
    return a.name.compareTo(b.name);
  }

  /// Parses standard `sha256sum` output (`<hex>  <filename>` or `<hex> *<filename>`).
  static Map<String, String> parseSha256Sums(String content) {
    final result = <String, String>{};
    final linePattern = RegExp(r'^([0-9a-fA-F]{64})\s+[* ]?(.+?)\s*$');
    for (final rawLine in LineSplitter.split(content)) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final match = linePattern.firstMatch(line);
      if (match == null) continue;
      final hex = match.group(1)!.toLowerCase();
      final rawName = match.group(2)!.trim();
      final baseName = p.basename(rawName);
      if (baseName.isNotEmpty) {
        result[baseName] = hex;
      }
    }
    return result;
  }

  /// Computes streaming SHA-256 of [file] and verifies it matches [expectedHex].
  static Future<bool> verifyFileSha256(File file, String expectedHex) async {
    if (!await file.exists()) return false;
    final normalizedExpected = expectedHex.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(normalizedExpected)) {
      return false;
    }

    final output = _DigestSink();
    final input = sha256.startChunkedConversion(output);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    final actualHex = output.value.toString().toLowerCase();
    return actualHex == normalizedExpected;
  }

  /// Downloads [apkAsset] into [targetDir], verifies its SHA-256 against
  /// [checksumAsset], and cleans up any incomplete/corrupt files on failure.
  Future<File> downloadAndVerifyApk({
    required ReleaseAsset apkAsset,
    required ReleaseAsset? checksumAsset,
    required Directory targetDir,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required UpdateCancelToken cancelToken,
  }) async {
    if (checksumAsset == null) {
      throw const UpdateException(
        UpdateErrorKind.checksumMissing,
        'Release checksum file (SHA256SUMS) is missing. Aborting for safety.',
      );
    }

    // 1. Fetch and parse SHA256SUMS before downloading the larger APK.
    final sumsMap = await _fetchSha256Sums(checksumAsset);
    final expectedSha256 = sumsMap[apkAsset.name];
    if (expectedSha256 == null) {
      throw UpdateException(
        UpdateErrorKind.checksumMissing,
        'Checksum for ${apkAsset.name} was not found in ${checksumAsset.name}.',
      );
    }

    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final safeName = p.basename(apkAsset.name);
    final partFile = File(p.join(targetDir.path, '$safeName.part'));
    final finalFile = File(p.join(targetDir.path, safeName));

    if (await partFile.exists()) {
      await partFile.delete();
    }

    // 2. Stream APK download to `.part` file.
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(apkAsset.downloadUrl))
        ..headers['User-Agent'] = _userAgent;
      final streamed = await _httpClient.send(request).timeout(requestTimeout);

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        throw UpdateException(
          UpdateErrorKind.downloadFailed,
          'Download failed (HTTP ${streamed.statusCode}).',
        );
      }

      final totalBytes = (streamed.contentLength ?? -1) > 0
          ? streamed.contentLength!
          : apkAsset.sizeBytes;
      var receivedBytes = 0;
      sink = partFile.openWrite();

      await for (final chunk in streamed.stream.timeout(downloadTimeout)) {
        if (cancelToken.isCancelled) {
          throw const UpdateException(
            UpdateErrorKind.downloadCancelled,
            'Download cancelled.',
          );
        }
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress(receivedBytes, totalBytes);
      }

      await sink.flush();
      await sink.close();
      sink = null;
    } on UpdateException {
      await _safeCloseAndDelete(sink, partFile);
      rethrow;
    } on SocketException {
      await _safeCloseAndDelete(sink, partFile);
      throw const UpdateException(
        UpdateErrorKind.offline,
        'Download interrupted because the internet connection was lost.',
      );
    } on TimeoutException {
      await _safeCloseAndDelete(sink, partFile);
      throw const UpdateException(
        UpdateErrorKind.timeout,
        'Download timed out. Please try again.',
      );
    } catch (_) {
      await _safeCloseAndDelete(sink, partFile);
      throw const UpdateException(
        UpdateErrorKind.downloadFailed,
        'Could not download the update package.',
      );
    }

    if (cancelToken.isCancelled) {
      await _safeDelete(partFile);
      throw const UpdateException(
        UpdateErrorKind.downloadCancelled,
        'Download cancelled.',
      );
    }

    // 3. Verify SHA-256 checksum strictly before promoting `.part` to `.apk`.
    final checksumValid = await verifyFileSha256(partFile, expectedSha256);
    if (!checksumValid) {
      await _safeDelete(partFile);
      throw const UpdateException(
        UpdateErrorKind.checksumMismatch,
        'SHA-256 verification failed. The downloaded APK was removed for safety.',
      );
    }

    // Remove older cached APKs before renaming the verified download.
    await _cleanOldApks(targetDir, keepName: '$safeName.part');
    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    return partFile.rename(finalFile.path);
  }

  Future<Map<String, String>> _fetchSha256Sums(
    ReleaseAsset checksumAsset,
  ) async {
    http.Response response;
    try {
      response = await _httpClient
          .get(
            Uri.parse(checksumAsset.downloadUrl),
            headers: <String, String>{'User-Agent': _userAgent},
          )
          .timeout(requestTimeout);
    } on SocketException {
      throw const UpdateException(
        UpdateErrorKind.offline,
        'No internet connection to verify release checksums.',
      );
    } on TimeoutException {
      throw const UpdateException(
        UpdateErrorKind.timeout,
        'Timed out while fetching release checksums.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw UpdateException(
        UpdateErrorKind.checksumMissing,
        'Unable to download ${checksumAsset.name} (HTTP ${response.statusCode}).',
      );
    }

    final parsed = parseSha256Sums(response.body);
    if (parsed.isEmpty) {
      throw UpdateException(
        UpdateErrorKind.checksumMissing,
        '${checksumAsset.name} contained no valid SHA-256 entries.',
      );
    }
    return parsed;
  }

  static Future<void> _safeCloseAndDelete(IOSink? sink, File file) async {
    try {
      await sink?.close();
    } catch (_) {}
    await _safeDelete(file);
  }

  static Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static Future<void> _cleanOldApks(
    Directory targetDir, {
    required String keepName,
  }) async {
    try {
      await for (final entity in targetDir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name == keepName) continue;
        if (name.endsWith('.apk') || name.endsWith('.part')) {
          await _safeDelete(entity);
        }
      }
    } catch (_) {}
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
