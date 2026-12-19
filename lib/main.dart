import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/app.dart';
import 'core/services/app_preferences_service.dart';
import 'core/utils/platform_env.dart';
import 'features/player/data/sonora_audio_handler.dart';
import 'features/player/presentation/player_state.dart';

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Warm preferences cache from disk for instantaneous state restoration
  await const AppPreferencesService().init();

  // Configure edge-to-edge transparent system navigation and status bar on mobile
  if (isMobile) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  SonoraAudioHandler? audioHandler;
  try {
    audioHandler = await AudioService.init(
      builder: () => SonoraAudioHandler(),
      config: AudioServiceConfig(
        androidNotificationChannelId: 'com.mrhrafi3.sonora.channel.audio',
        androidNotificationChannelName: 'SONORA Audio Playback',
        androidNotificationChannelDescription:
            'SONORA Audiophile Music Playback Controls',
        androidNotificationIcon: 'drawable/ic_stat_sonora',
        androidShowNotificationBadge: true,
        androidStopForegroundOnPause: true,
        preloadArtwork: true,
        notificationColor: const Color(0xFFE59866),
      ),
    );
    await audioHandler.initAudioSession();
  } catch (e) {
    debugPrint('AudioService.init initialization fallback: $e');
  }

  runApp(
    ProviderScope(
      overrides: [
        if (audioHandler != null)
          audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const SonoraApp(),
    ),
  );
}
