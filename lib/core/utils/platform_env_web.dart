/// Whether the app is running in a Web browser.
bool get isWeb => true;

/// Whether the app is running on Android.
bool get isAndroid => false;

/// Whether the app is running on iOS.
bool get isIOS => false;

/// Whether the app is running on macOS.
bool get isMacOS => false;

/// Whether the app is running on Windows.
bool get isWindows => false;

/// Whether the app is running on Linux.
bool get isLinux => false;

/// Whether the app is running on a mobile OS (Android or iOS).
bool get isMobile => false;

/// Whether the app is running on a desktop OS (macOS, Windows, or Linux).
bool get isDesktop => false;

/// Whether the process is executing under `flutter test`.
bool get isFlutterTest => false;

/// Platform label suitable for HTTP `User-Agent` headers.
String get platformUserAgentName => 'Web';

/// Synchronous local-file existence check (unsupported on Web).
bool localFileExistsSync(String path) => false;

/// Asynchronous local-file existence check (unsupported on Web).
Future<bool> localFileExists(String path) async => false;

/// Returns true when [error] is a `dart:io` socket exception (never on Web).
bool isNetworkException(Object error) => false;

/// Returns true when [error] is a `dart:io` filesystem exception (never on Web).
bool isFileSystemException(Object error) => false;
