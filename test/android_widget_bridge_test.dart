import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/features/player/data/android_widget_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'AndroidWidgetBridge deduplicates identical snapshots and syncs lyric/progress changes',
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
        positionMs: 1200,
        durationMs: 240000,
        lyricPrev: 'Forever young',
        lyricCurrent: 'As you come',
        lyricNext: "My friend who's lost",
      );
      // Sub-2s position tick within same bucket and same lyrics is deduplicated.
      await bridge.sync(
        trackId: 't1',
        title: 'Midnight Echo',
        artist: 'SONORA Artist',
        isPlaying: true,
        hasTrack: true,
        artworkUrl: 'https://example.com/art.jpg',
        positionMs: 1800,
        durationMs: 240000,
        lyricPrev: 'Forever young',
        lyricCurrent: 'As you come',
        lyricNext: "My friend who's lost",
      );
      expect(calls.length, 1);

      // Crossing into next 2s bucket or lyric change triggers a new sync.
      await bridge.sync(
        trackId: 't1',
        title: 'Midnight Echo',
        artist: 'SONORA Artist',
        isPlaying: true,
        hasTrack: true,
        artworkUrl: 'https://example.com/art.jpg',
        positionMs: 2500,
        durationMs: 240000,
        lyricPrev: 'As you come',
        lyricCurrent: "My friend who's lost",
        lyricNext: 'Into the light',
      );
      expect(calls.length, 2);
      expect(calls.last.arguments['lyricCurrent'], "My friend who's lost");
      expect(calls.last.arguments['positionMs'], 2500);
      expect(calls.last.arguments['durationMs'], 240000);
    },
  );
}
