import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/app_preferences_service.dart';
import '../../../core/utils/platform_env.dart';
import '../data/github_update_service.dart';
import '../data/update_platform_bridge.dart';
import '../domain/update_models.dart';

final updatePlatformBridgeProvider = Provider<UpdatePlatformBridge>((ref) {
  if (isWeb) {
    return const WebStubUpdatePlatformBridge();
  }
  return const MethodChannelUpdatePlatformBridge();
});

final githubUpdateServiceProvider = Provider<GitHubUpdateService>((ref) {
  return GitHubUpdateService();
});

final updateProvider = NotifierProvider<UpdateNotifier, UpdateState>(
  UpdateNotifier.new,
);

/// Manages GitHub release checks, cooldown caching, ABI-aware APK downloads,
/// SHA-256 verification, and Android package-installer handoff.
class UpdateNotifier extends Notifier<UpdateState> {
  static const String prefLastCheckedMs = 'update_last_checked_ms';
  static const String prefDismissedVersion = 'update_dismissed_version';
  static const Duration autoCheckCooldown = Duration(hours: 6);

  UpdateCancelToken? _activeCancelToken;
  bool _checkInFlight = false;
  bool _hydrated = false;

  @override
  UpdateState build() {
    ref.onDispose(() {
      _activeCancelToken?.cancel();
      _activeCancelToken = null;
    });
    return const UpdateState(
      installedVersion: AppConstants.appVersion,
      installedBuildNumber: AppConstants.appBuildNumber,
    );
  }

  Future<void> _ensureHydrated() async {
    if (_hydrated) return;
    _hydrated = true;
    final prefs = await const AppPreferencesService().loadAll();
    if (!ref.mounted) return;
    final lastCheckedRaw = prefs[prefLastCheckedMs];
    final lastCheckedAt = lastCheckedRaw is num
        ? DateTime.fromMillisecondsSinceEpoch(lastCheckedRaw.toInt())
        : null;
    final dismissedVersion = prefs[prefDismissedVersion] as String?;
    state = state.copyWith(
      lastCheckedAt: lastCheckedAt,
      dismissedVersion: dismissedVersion,
    );
  }

  /// Checks GitHub Releases for a newer stable version.
  ///
  /// When [manual] is `false`, respects [autoCheckCooldown] and avoids
  /// disturbing the user on offline/rate-limit errors.
  Future<void> checkForUpdates({bool manual = false}) async {
    if (_checkInFlight ||
        state.stage == UpdateStage.downloading ||
        state.stage == UpdateStage.verifying) {
      return;
    }

    await _ensureHydrated();
    if (!ref.mounted) return;

    final now = DateTime.now();
    if (!manual && state.lastCheckedAt != null) {
      final elapsed = now.difference(state.lastCheckedAt!);
      if (elapsed < autoCheckCooldown) {
        return;
      }
    }

    final bridge = ref.read(updatePlatformBridgeProvider);
    if (!bridge.supportsUpdateCheck) {
      if (manual) {
        state = state.copyWith(
          stage: UpdateStage.upToDate,
          statusMessage: 'Web builds update automatically when you reload.',
          errorMessage: null,
        );
      }
      return;
    }

    _checkInFlight = true;
    if (manual) {
      state = state.copyWith(
        stage: UpdateStage.checking,
        errorMessage: null,
        statusMessage: 'Checking GitHub Releases...',
        installerLaunched: false,
      );
    }

    try {
      final service = ref.read(githubUpdateServiceProvider);

      final installed = await bridge.getInstalledVersion();
      final supportedAbis = bridge.supportsInAppApkInstall
          ? await bridge.getSupportedAbis()
          : const <String>[];
      final installedSemver =
          SemanticVersion.tryParse(installed.versionName) ??
          SemanticVersion.tryParse(AppConstants.appVersion)!;

      final latestRelease = await service.fetchLatestStableRelease(
        supportedAbis: supportedAbis,
        allowApkSelection: bridge.supportsInAppApkInstall,
      );

      if (!ref.mounted) return;
      final checkedAt = DateTime.now();
      unawaited(
        const AppPreferencesService().updateKey(
          prefLastCheckedMs,
          checkedAt.millisecondsSinceEpoch,
        ),
      );

      if (latestRelease == null || latestRelease.version <= installedSemver) {
        state = state.copyWith(
          stage: UpdateStage.upToDate,
          installedVersion: installed.versionName,
          installedBuildNumber: installed.versionCode,
          supportedAbis: supportedAbis,
          availableRelease: null,
          lastCheckedAt: checkedAt,
          statusMessage:
              'You are on the latest version (${installed.versionName}).',
          errorMessage: null,
        );
        return;
      }

      if (bridge.supportsInAppApkInstall && latestRelease.selectedApk == null) {
        state = state.copyWith(
          stage: manual ? UpdateStage.error : UpdateStage.idle,
          installedVersion: installed.versionName,
          installedBuildNumber: installed.versionCode,
          supportedAbis: supportedAbis,
          availableRelease: latestRelease,
          lastCheckedAt: checkedAt,
          errorMessage: manual
              ? 'Release ${latestRelease.tagName} has no compatible APK for this device.'
              : null,
        );
        return;
      }

      var dismissed = state.dismissedVersion;
      if (manual && dismissed == latestRelease.tagName) {
        dismissed = null;
        unawaited(
          const AppPreferencesService().updateKey(prefDismissedVersion, null),
        );
      }

      state = state.copyWith(
        stage: UpdateStage.available,
        installedVersion: installed.versionName,
        installedBuildNumber: installed.versionCode,
        supportedAbis: supportedAbis,
        availableRelease: latestRelease,
        dismissedVersion: dismissed,
        lastCheckedAt: checkedAt,
        statusMessage: 'SONORA ${latestRelease.version} is available.',
        errorMessage: null,
        installerLaunched: false,
      );
    } on UpdateException catch (e) {
      if (!ref.mounted) return;
      if (manual) {
        state = state.copyWith(
          stage: UpdateStage.error,
          errorMessage: e.message,
          statusMessage: null,
        );
      }
    } catch (_) {
      if (!ref.mounted) return;
      if (manual) {
        state = state.copyWith(
          stage: UpdateStage.error,
          errorMessage: 'Unable to check for updates right now.',
          statusMessage: null,
        );
      }
    } finally {
      _checkInFlight = false;
    }
  }

  /// Records "Later" so automatic checks do not repeatedly interrupt for the
  /// same release tag.
  void dismissUpdate() {
    final tag = state.availableRelease?.tagName;
    if (tag == null) return;
    state = state.copyWith(dismissedVersion: tag);
    unawaited(
      const AppPreferencesService().updateKey(prefDismissedVersion, tag),
    );
  }

  /// Downloads the selected APK, verifies its SHA-256 checksum, checks install
  /// permission, and hands off to Android's Package Installer.
  Future<void> startDownloadAndInstall() async {
    final bridge = ref.read(updatePlatformBridgeProvider);
    if (!bridge.supportsInAppApkInstall) {
      state = state.copyWith(
        stage: UpdateStage.error,
        errorMessage:
            'In-app APK installation is only supported on Android. Download this release from GitHub.',
      );
      return;
    }

    final release = state.availableRelease;
    final apkAsset = release?.selectedApk;
    if (release == null || apkAsset == null) {
      state = state.copyWith(
        stage: UpdateStage.error,
        errorMessage: 'No compatible APK is available for this device.',
      );
      return;
    }

    if (state.stage == UpdateStage.downloading ||
        state.stage == UpdateStage.verifying) {
      return;
    }

    final service = ref.read(githubUpdateServiceProvider);
    final cancelToken = UpdateCancelToken();
    _activeCancelToken = cancelToken;

    state = state.copyWith(
      stage: UpdateStage.downloading,
      downloadReceivedBytes: 0,
      downloadTotalBytes: apkAsset.sizeBytes,
      downloadedApkPath: null,
      errorMessage: null,
      statusMessage: 'Downloading ${apkAsset.name}...',
      installerLaunched: false,
    );

    try {
      final targetDir = await bridge.getUpdatesCacheDirectory();
      final verifiedApk = await service.downloadAndVerifyApk(
        apkAsset: apkAsset,
        checksumAsset: release.checksumAsset,
        targetDir: targetDir,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (!ref.mounted || cancelToken.isCancelled) return;
          final effectiveTotal = total > 0 ? total : apkAsset.sizeBytes;
          final nextStage = (effectiveTotal > 0 && received >= effectiveTotal)
              ? UpdateStage.verifying
              : UpdateStage.downloading;
          state = state.copyWith(
            stage: nextStage,
            downloadReceivedBytes: received,
            downloadTotalBytes: effectiveTotal,
            statusMessage: nextStage == UpdateStage.verifying
                ? 'Verifying SHA-256 checksum...'
                : 'Downloading ${apkAsset.name}...',
          );
        },
      );

      if (!ref.mounted) return;
      state = state.copyWith(
        stage: UpdateStage.verifying,
        downloadedApkPath: verifiedApk.path,
        statusMessage: 'SHA-256 verified. Preparing installer...',
      );

      await _launchInstallerOrRequestPermission(verifiedApk.path);
    } on UpdateException catch (e) {
      if (!ref.mounted) return;
      if (e.kind == UpdateErrorKind.downloadCancelled) {
        state = state.copyWith(
          stage: UpdateStage.available,
          downloadReceivedBytes: 0,
          downloadTotalBytes: 0,
          statusMessage: 'Download cancelled.',
          errorMessage: null,
        );
      } else {
        state = state.copyWith(
          stage: UpdateStage.error,
          errorMessage: e.message,
          statusMessage: null,
        );
      }
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: UpdateStage.error,
        errorMessage: 'Update download failed. Please try again.',
        statusMessage: null,
      );
    } finally {
      if (identical(_activeCancelToken, cancelToken)) {
        _activeCancelToken = null;
      }
    }
  }

  void cancelDownload() {
    _activeCancelToken?.cancel();
  }

  Future<void> openInstallPermissionSettings() async {
    final bridge = ref.read(updatePlatformBridgeProvider);
    if (!bridge.supportsInAppApkInstall) return;
    await bridge.openUnknownAppSourcesSettings();
  }

  Future<void> retryInstallAfterPermission() async {
    final bridge = ref.read(updatePlatformBridgeProvider);
    if (!bridge.supportsInAppApkInstall) return;
    final path = state.downloadedApkPath;
    if (path == null || !await File(path).exists()) {
      await startDownloadAndInstall();
      return;
    }
    await _launchInstallerOrRequestPermission(path);
  }

  Future<void> _launchInstallerOrRequestPermission(String apkPath) async {
    final bridge = ref.read(updatePlatformBridgeProvider);
    if (!bridge.supportsInAppApkInstall) return;
    final allowed = await bridge.canRequestPackageInstalls();
    if (!ref.mounted) return;

    if (!allowed) {
      state = state.copyWith(
        stage: UpdateStage.awaitingPermission,
        downloadedApkPath: apkPath,
        statusMessage:
            'Allow SONORA to install updates from this source, then tap Install Now.',
        errorMessage: null,
        installerLaunched: false,
      );
      return;
    }

    try {
      final launched = await bridge.installApk(apkPath);
      if (!ref.mounted) return;
      if (!launched) {
        state = state.copyWith(
          stage: UpdateStage.error,
          errorMessage: 'Android Package Installer could not be opened.',
          installerLaunched: false,
        );
        return;
      }
      state = state.copyWith(
        stage: UpdateStage.installing,
        downloadedApkPath: apkPath,
        statusMessage:
            'Android installer opened. Confirm installation to finish updating.',
        errorMessage: null,
        installerLaunched: true,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: UpdateStage.error,
        errorMessage: 'Failed to open Android Package Installer.',
        installerLaunched: false,
      );
    }
  }
}
