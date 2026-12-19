import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/utils/platform_env.dart';
import '../../features/player/domain/ui_track.dart';
import '../../features/player/presentation/player_state.dart';
import '../../shared/widgets/local_image_helper.dart';
import '../../shared/widgets/sonora_artwork.dart';
import 'app_colors.dart';
import 'theme_accent.dart';

/// Cohesive Dynamic Dark Gray palette derived from the active song's artwork
/// (with controlled HSL clamping and blending so surfaces always remain dark gray).
@immutable
class DynamicThemePalette {
  const DynamicThemePalette({
    required this.seedColor,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceOverlay,
    required this.accent,
    required this.accentLight,
    required this.accentGold,
    required this.accentGlow,
    required this.isArtworkDerived,
  });

  final Color? seedColor;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceOverlay;
  final Color accent;
  final Color accentLight;
  final Color accentGold;
  final Color accentGlow;
  final bool isArtworkDerived;

  /// Generates a balanced Dark Gray palette from an optional artwork [seed].
  ///
  /// Even when [seed] is bright or highly saturated, surface tinting is
  /// constrained to subtle 8-12% blends over SONORA's dark-gray foundation and
  /// the accent is lifted to maintain strong contrast on dark surfaces.
  factory DynamicThemePalette.fromSeed(
    Color? seed,
    ThemeAccent fallbackAccent,
  ) {
    if (seed == null) {
      return DynamicThemePalette(
        seedColor: null,
        background: AppColors.darkBackground,
        surface: AppColors.darkSurface,
        surfaceElevated: AppColors.darkSurfaceElevated,
        surfaceOverlay: AppColors.darkSurfaceOverlay,
        accent: fallbackAccent.accentColor,
        accentLight: fallbackAccent.accentLight,
        accentGold: fallbackAccent.accentGold,
        accentGlow: fallbackAccent.accentGlow,
        isArtworkDerived: false,
      );
    }

    final hsl = HSLColor.fromColor(seed);
    final surfaceTint = hsl
        .withSaturation(hsl.saturation.clamp(0.14, 0.45))
        .withLightness(0.32)
        .toColor();

    final background =
        Color.lerp(AppColors.darkBackground, surfaceTint, 0.12) ??
        AppColors.darkBackground;
    final surface =
        Color.lerp(AppColors.darkSurface, surfaceTint, 0.10) ??
        AppColors.darkSurface;
    final surfaceElevated =
        Color.lerp(AppColors.darkSurfaceElevated, surfaceTint, 0.08) ??
        AppColors.darkSurfaceElevated;
    final surfaceOverlay =
        Color.lerp(AppColors.darkSurfaceOverlay, surfaceTint, 0.08) ??
        AppColors.darkSurfaceOverlay;

    // Derive a WCAG-conscious accent on dark gray (lightness 0.72..0.84)
    final accentHsl = hsl
        .withSaturation(hsl.saturation.clamp(0.24, 0.56))
        .withLightness(hsl.lightness.clamp(0.72, 0.84));
    final accent = accentHsl.toColor();
    final accentLight = accentHsl
        .withLightness((accentHsl.lightness + 0.08).clamp(0.78, 0.92))
        .toColor();
    final accentGold = accentHsl
        .withSaturation((accentHsl.saturation * 0.78).clamp(0.18, 0.45))
        .withLightness((accentHsl.lightness - 0.12).clamp(0.56, 0.72))
        .toColor();

    return DynamicThemePalette(
      seedColor: seed,
      background: background,
      surface: surface,
      surfaceElevated: surfaceElevated,
      surfaceOverlay: surfaceOverlay,
      accent: accent,
      accentLight: accentLight,
      accentGold: accentGold,
      accentGlow: accent.withValues(alpha: 0.24),
      isArtworkDerived: true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DynamicThemePalette &&
          runtimeType == other.runtimeType &&
          seedColor == other.seedColor &&
          background == other.background &&
          surface == other.surface &&
          accent == other.accent &&
          isArtworkDerived == other.isArtworkDerived;

  @override
  int get hashCode =>
      Object.hash(seedColor, background, surface, accent, isArtworkDerived);
}

/// Reactively derives SONORA's global Dynamic Dark Gray palette from the
/// currently playing track's artwork, caching extracted colors to avoid
/// redundant image decoding.
class DynamicThemeNotifier extends Notifier<DynamicThemePalette> {
  static const int _maxCacheSize = 64;
  final Map<String, Color> _artworkColorCache = {};
  int _extractSeq = 0;

  @override
  DynamicThemePalette build() {
    final track = ref.watch(playerProvider.select((s) => s.track));
    final fallbackAccent = ref.watch(themeAccentProvider);

    if (track == null) {
      return DynamicThemePalette.fromSeed(null, fallbackAccent);
    }

    final cacheKey = _cacheKeyFor(track);
    if (cacheKey != null && _artworkColorCache.containsKey(cacheKey)) {
      return DynamicThemePalette.fromSeed(
        _artworkColorCache[cacheKey],
        fallbackAccent,
      );
    }

    // In widget tests or when no image exists, use track.artworkColor if distinct
    // from default neutral, or trigger non-blocking async extraction.
    if (!isFlutterTest && cacheKey != null) {
      final seq = ++_extractSeq;
      unawaited(_extractAndApply(track, cacheKey, fallbackAccent, seq));
    }

    final initialSeed = track.artworkColor != const Color(0xFF2C2523)
        ? track.artworkColor
        : null;
    return DynamicThemePalette.fromSeed(initialSeed, fallbackAccent);
  }

  String? _cacheKeyFor(UiTrack track) {
    final path = track.artworkPath?.trim();
    if (path != null && path.isNotEmpty) return 'file:$path';
    final uri = SonoraArtwork.parseValidHttpsUrl(track.artworkUrl);
    if (uri != null) return 'url:$uri';
    return null;
  }

  Future<void> _extractAndApply(
    UiTrack track,
    String cacheKey,
    ThemeAccent fallbackAccent,
    int seq,
  ) async {
    try {
      final path = track.artworkPath?.trim();
      final uri = SonoraArtwork.parseValidHttpsUrl(track.artworkUrl);
      ImageProvider? provider;
      if (path != null && path.isNotEmpty && localFileExistsSync(path)) {
        final fileProvider = createLocalFileImageProvider(path);
        if (fileProvider != null) {
          provider = ResizeImage(fileProvider, width: 24, height: 24);
        }
      } else if (uri != null) {
        provider = ResizeImage(
          NetworkImage(uri.toString()),
          width: 24,
          height: 24,
        );
      }
      if (provider == null) return;

      final color = await _sampleDominantColor(provider);
      if (color == null || !ref.mounted || seq != _extractSeq) return;

      if (_artworkColorCache.length >= _maxCacheSize) {
        _artworkColorCache.remove(_artworkColorCache.keys.first);
      }
      _artworkColorCache[cacheKey] = color;

      final currentTrack = ref.read(playerProvider).track;
      if (currentTrack?.canonicalId == track.canonicalId) {
        state = DynamicThemePalette.fromSeed(color, fallbackAccent);
      }
    } catch (_) {
      // Never block playback or UI on color extraction failures.
    }
  }

  Future<Color?> _sampleDominantColor(ImageProvider provider) async {
    final completer = Completer<ui.Image?>();
    final stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(info.image);
      },
      onError: (_, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);

    final image = await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );
    if (image == null) return null;

    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (bytes == null) return null;

    final data = bytes.buffer.asUint8List();
    double rSum = 0;
    double gSum = 0;
    double bSum = 0;
    double weightSum = 0;

    for (int i = 0; i + 3 < data.length; i += 4) {
      final a = data[i + 3];
      if (a < 64) continue;
      final r = data[i].toDouble();
      final g = data[i + 1].toDouble();
      final b = data[i + 2].toDouble();

      // Weight slightly toward colorful pixels while avoiding pure black/white spikes
      final maxC = r > g ? (r > b ? r : b) : (g > b ? g : b);
      final minC = r < g ? (r < b ? r : b) : (g < b ? g : b);
      final chroma = (maxC - minC) / 255.0;
      final weight = 0.35 + chroma * 1.65;

      rSum += r * weight;
      gSum += g * weight;
      bSum += b * weight;
      weightSum += weight;
    }

    if (weightSum <= 0) return null;
    return Color.fromARGB(
      255,
      (rSum / weightSum).round().clamp(0, 255),
      (gSum / weightSum).round().clamp(0, 255),
      (bSum / weightSum).round().clamp(0, 255),
    );
  }
}

final dynamicThemeProvider =
    NotifierProvider<DynamicThemeNotifier, DynamicThemePalette>(
      DynamicThemeNotifier.new,
    );
