import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/features/player/data/android_widget_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'AndroidWidgetBridge deduplicates identical consecutive snapshots',
    () async {
      const channel = MethodChannel('com.mrhrafi3.sonora/home_widget_test');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return true;
          });

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = AndroidWidgetBridge(
        channel: channel,
        bypassPlatformCheckForTesting: true,
      );

      await bridge.sync(
        trackId: 't1',
        title: 'Midnight Echo',
        artist: 'SONORA Artist',
        isPlaying: true,
        hasTrack: true,
        artworkUrl: 'https://example.com/art.jpg',
      );
      // Identical consecutive snapshot is deduplicated.
      await bridge.sync(
        trackId: 't1',
        title: 'Midnight Echo',
        artist: 'SONORA Artist',
        isPlaying: true,
        hasTrack: true,
        artworkUrl: 'https://example.com/art.jpg',
      );
      expect(calls.length, 1);

      // Pause state change with same track triggers a new sync.
      await bridge.sync(
        trackId: 't1',
        title: 'Midnight Echo',
        artist: 'SONORA Artist',
        isPlaying: false,
        hasTrack: true,
        artworkUrl: 'https://example.com/art.jpg',
      );
      expect(calls.length, 2);
      expect(calls.last.arguments['isPlaying'], isFalse);
    },
  );
}
