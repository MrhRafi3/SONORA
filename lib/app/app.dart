import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/services/app_preferences_service.dart';
import '../core/utils/platform_env.dart';
import '../features/collection/presentation/collection_providers.dart';
import '../features/home/presentation/home_providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';
import 'theme/dynamic_theme_provider.dart';
import 'theme/theme_accent.dart';

/// Notifier for managing active [ThemeMode]. Defaults to [ThemeMode.dark].
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _prefKey = 'theme_mode';
  bool _hasUserOverride = false;

  @override
  ThemeMode build() {
    if (!isFlutterTest) {
      unawaited(_hydrate());
    }
    return ThemeMode.dark;
  }

  Future<void> _hydrate() async {
    final prefs = await const AppPreferencesService().loadAll();
    if (!ref.mounted || _hasUserOverride) return;
    final parsed = AppPreferencesService.parseThemeMode(
      prefs[_prefKey] as String?,
    );
    if (parsed != null) {
      state = parsed;
    }
  }

  void setThemeMode(ThemeMode mode) {
    _hasUserOverride = true;
    state = mode;
    if (!isFlutterTest) {
      unawaited(
        const AppPreferencesService().updateKey(
          _prefKey,
          AppPreferencesService.serializeThemeMode(mode),
        ),
      );
    }
  }
}

/// Provider for managing active [ThemeMode]. Defaults to [ThemeMode.dark].
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// The root application widget for SONORA.
///
/// Uses a single cohesive Dynamic Dark Gray theme derived from the active
/// track's artwork, and warms collection/home providers in the background
/// during splash without blocking first frame rendering.
class SonoraApp extends ConsumerStatefulWidget {
  const SonoraApp({super.key});

  @override
  ConsumerState<SonoraApp> createState() => _SonoraAppState();
}

class _SonoraAppState extends ConsumerState<SonoraApp> {
  @override
  void initState() {
    super.initState();
    if (!isFlutterTest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(onlineCollectionProvider);
        ref.read(homeFeedProvider);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeAccent = ref.watch(themeAccentProvider);
    final dynamicPalette = ref.watch(dynamicThemeProvider);

    final activeTheme = AppTheme.buildDarkTheme(
      accent: themeAccent,
      dynamicPalette: dynamicPalette,
    );

    return MaterialApp.router(
      title: 'SONORA',
      debugShowCheckedModeBanner: false,
      theme: activeTheme,
      darkTheme: activeTheme,
      themeMode: ThemeMode.dark,
      themeAnimationDuration: const Duration(milliseconds: 450),
      themeAnimationCurve: Curves.easeOutCubic,
      routerConfig: router,
    );
  }
}
