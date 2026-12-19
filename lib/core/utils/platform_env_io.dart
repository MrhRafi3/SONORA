import 'dart:io';

/// Whether the app is running in a Web browser.
bool get isWeb => false;

/// Whether the app is running on Android.
bool get isAndroid => Platform.isAndroid;

/// Whether the app is running on iOS.
bool get isIOS => Platform.isIOS;

/// Whether the app is running on macOS.
bool get isMacOS => Platform.isMacOS;

/// Whether the app is running on Windows.
bool get isWindows => Platform.isWindows;

/// Whether the app is running on Linux.
bool get isLinux => Platform.isLinux;

/// Whether the app is running on a mobile OS (Android or iOS).
bool get isMobile => isAndroid || isIOS;

/// Whether the app is running on a desktop OS (macOS, Windows, or Linux).
bool get isDesktop => isMacOS || isWindows || isLinux;

/// Whether the process is executing under `flutter test`.
bool get isFlutterTest => Platform.environment.containsKey('FLUTTER_TEST');

/// Platform label suitable for HTTP `User-Agent` headers.
String get platformUserAgentName {
  if (Platform.isAndroid) return 'Android';
  if (Platform.isIOS) return 'iOS';
  if (Platform.isMacOS) return 'macOS';
  if (Platform.isWindows) return 'Windows';
  if (Platform.isLinux) return 'Linux';
  return 'Unknown';
}

/// Synchronous local-file existence check.
bool localFileExistsSync(String path) => File(path).existsSync();

/// Asynchronous local-file existence check.
Future<bool> localFileExists(String path) => File(path).exists();

/// Returns true when [error] is a low-level `dart:io` [SocketException].
bool isNetworkException(Object error) => error is SocketException;

/// Returns true when [error] is a `dart:io` [FileSystemException].
bool isFileSystemException(Object error) => error is FileSystemException;
