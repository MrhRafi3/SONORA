import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../core/utils/platform_env.dart';

/// Deduplicated bridge that pushes live playback metadata and play/pause state
/// to the native Android Home Screen widgets (2×2 and 4×2).
class AndroidWidgetBridge {
  AndroidWidgetBridge({
    MethodChannel? channel,
    this.bypassPlatformCheckForTesting = false,
  }) : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.mrhrafi3.sonora/home_widget';
  static final AndroidWidgetBridge instance = AndroidWidgetBridge();

  final MethodChannel _channel;
  @visibleForTesting
  final bool bypassPlatformCheckForTesting;
  String? _lastSignature;

  /// Synchronizes the current track & playback state if it differs from the
  /// last pushed snapshot.
  Future<void> sync({
    required String? trackId,
    required String title,
    required String artist,
    required bool isPlaying,
    required bool hasTrack,
    String? artworkPath,
    String? artworkUrl,
  }) async {
    if (!bypassPlatformCheckForTesting &&
        (isFlutterTest || defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    final signature =
        '$trackId|$title|$artist|$isPlaying|$hasTrack|${artworkPath ?? ''}|${artworkUrl ?? ''}';
    if (signature == _lastSignature) {
      return;
    }
    _lastSignature = signature;

    try {
      await _channel.invokeMethod<bool>('updateWidget', <String, dynamic>{
        'title': title,
        'artist': artist,
        'isPlaying': isPlaying,
        'hasTrack': hasTrack,
        'artworkPath': artworkPath,
        'artworkUrl': artworkUrl,
      });
    } on MissingPluginException {
      // Safe no-op on unsupported platforms or uninitialized test bindings.
    } catch (e) {
      debugPrint('AndroidWidgetBridge sync error: $e');
    }
  }

  @visibleForTesting
  void resetForTesting() {
    _lastSignature = null;
  }
}
