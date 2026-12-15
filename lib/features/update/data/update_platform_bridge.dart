import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_constants.dart';

/// Installed app version info returned by Android PackageManager.
class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;
}

/// Platform bridge for Android ABI detection, package version, install
/// permission, and Package Installer launch.
abstract interface class UpdatePlatformBridge {
  Future<List<String>> getSupportedAbis();

  Future<InstalledAppVersion> getInstalledVersion();

  Future<bool> canRequestPackageInstalls();

  Future<bool> openUnknownAppSourcesSettings();

  Future<bool> installApk(String filePath);

  Future<Directory> getUpdatesCacheDirectory();
}

class MethodChannelUpdatePlatformBridge implements UpdatePlatformBridge {
  const MethodChannelUpdatePlatformBridge();

  static const MethodChannel _channel = MethodChannel(
    'com.mrhrafi3.sonora/app_update',
  );

  @override
  Future<List<String>> getSupportedAbis() async {
    if (!Platform.isAndroid ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return const <String>[];
    }
    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'getSupportedAbis',
      );
      if (result == null) return const <String>[];
      return result.whereType<String>().toList(growable: false);
    } on MissingPluginException {
      return const <String>[];
    }
  }

  @override
  Future<InstalledAppVersion> getInstalledVersion() async {
    if (!Platform.isAndroid ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return const InstalledAppVersion(
        versionName: AppConstants.appVersion,
        versionCode: AppConstants.appBuildNumber,
      );
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getInstalledVersion',
      );
      final name = (result?['versionName'] as String?)?.trim();
      final code = (result?['versionCode'] as num?)?.toInt();
      return InstalledAppVersion(
        versionName: (name != null && name.isNotEmpty)
            ? name
            : AppConstants.appVersion,
        versionCode: code ?? AppConstants.appBuildNumber,
      );
    } on MissingPluginException {
      return const InstalledAppVersion(
        versionName: AppConstants.appVersion,
        versionCode: AppConstants.appBuildNumber,
      );
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!Platform.isAndroid ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    try {
      final allowed = await _channel.invokeMethod<bool>(
        'canRequestPackageInstalls',
      );
      return allowed ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    if (!Platform.isAndroid ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openUnknownAppSourcesSettings',
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> installApk(String filePath) async {
    if (!Platform.isAndroid ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    final installed = await _channel.invokeMethod<bool>('installApk', {
      'filePath': filePath,
    });
    return installed ?? false;
  }

  @override
  Future<Directory> getUpdatesCacheDirectory() async {
    final cacheRoot = await getTemporaryDirectory();
    final dir = Directory(p.join(cacheRoot.path, 'sonora_updates'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }
}
