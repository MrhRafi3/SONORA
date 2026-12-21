import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';
import 'dynamic_theme_provider.dart';
import 'theme_accent.dart';

/// Extension for accessing SONORA specific audiophile theme tokens.
@immutable
class SonoraThemeExtension extends ThemeExtension<SonoraThemeExtension> {
  const SonoraThemeExtension({
    required this.surfaceElevated,
    required this.surfaceOverlay,
    required this.accentGlow,
    required this.accentGold,
    required this.backgroundGradient,
    required this.cardGradient,
    required this.accentGradient,
  });

  final Color surfaceElevated;
  final Color surfaceOverlay;
  final Color accentGlow;
  final Color accentGold;
  final LinearGradient backgroundGradient;
  final LinearGradient cardGradient;
  final LinearGradient accentGradient;

  static const SonoraThemeExtension dark = SonoraThemeExtension(
    surfaceElevated: AppColors.darkSurfaceElevated,
    surfaceOverlay: AppColors.darkSurfaceOverlay,
    accentGlow: AppColors.darkAccentGlow,
    accentGold: AppColors.darkAccentGold,
    backgroundGradient: AppColors.darkBackgroundGradient,
    cardGradient: AppColors.darkCardGradient,
    accentGradient: AppColors.darkAccentGradient,
  );

  static const SonoraThemeExtension light = SonoraThemeExtension(
    surfaceElevated: AppColors.lightSurfaceElevated,
    surfaceOverlay: AppColors.lightSurfaceOverlay,
    accentGlow: AppColors.lightAccentGlow,
    accentGold: AppColors.lightAccentGold,
    backgroundGradient: LinearGradient(
      colors: [AppColors.lightBackground, AppColors.lightSurfaceElevated],
    ),
    cardGradient: LinearGradient(
      colors: [AppColors.lightSurface, AppColors.lightSurfaceElevated],
    ),
    accentGradient: LinearGradient(
      colors: [AppColors.lightAccentLight, AppColors.lightAccent],
    ),
  );

  @override
  SonoraThemeExtension copyWith({
    Color? surfaceElevated,
    Color? surfaceOverlay,
    Color? accentGlow,
    Color? accentGold,
    LinearGradient? backgroundGradient,
    LinearGradient? cardGradient,
    LinearGradient? accentGradient,
  }) {
    return SonoraThemeExtension(
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceOverlay: surfaceOverlay ?? this.surfaceOverlay,
      accentGlow: accentGlow ?? this.accentGlow,
      accentGold: accentGold ?? this.accentGold,
      backgroundGradient: backgroundGradient ?? this.backgroundGradient,
      cardGradient: cardGradient ?? this.cardGradient,
      accentGradient: accentGradient ?? this.accentGradient,
    );
  }

  @override
  SonoraThemeExtension lerp(
    ThemeExtension<SonoraThemeExtension>? other,
    double t,
  ) {
    if (other is! SonoraThemeExtension) return this;
    return SonoraThemeExtension(
      surfaceElevated:
          Color.lerp(surfaceElevated, other.surfaceElevated, t) ??
          surfaceElevated,
      surfaceOverlay:
          Color.lerp(surfaceOverlay, other.surfaceOverlay, t) ?? surfaceOverlay,
      accentGlow: Color.lerp(accentGlow, other.accentGlow, t) ?? accentGlow,
      accentGold: Color.lerp(accentGold, other.accentGold, t) ?? accentGold,
      backgroundGradient:
          LinearGradient.lerp(
            backgroundGradient,
            other.backgroundGradient,
            t,
          ) ??
          backgroundGradient,
      cardGradient:
          LinearGradient.lerp(cardGradient, other.cardGradient, t) ??
          cardGradient,
      accentGradient:
          LinearGradient.lerp(accentGradient, other.accentGradient, t) ??
          accentGradient,
    );
  }
}

/// Convenience extension on [BuildContext] to retrieve Sonora theme tokens.
extension SonoraThemeContext on BuildContext {
  SonoraThemeExtension get sonoraTheme =>
      Theme.of(this).extension<SonoraThemeExtension>() ??
      SonoraThemeExtension.dark;
}

/// Reusable Theme configuration for SONORA.
abstract final class AppTheme {
  /// Default Dark Theme: Obsidian near-black with warm rose blush accents.
  static ThemeData get darkTheme => buildDarkTheme();

  /// Builds SONORA's single Dynamic Dark Gray theme, optionally tinted by
  /// [dynamicPalette] derived from the active track's artwork.
  static ThemeData buildDarkTheme({
    ThemeAccent accent = ThemeAccent.roseBlush,
    DynamicThemePalette? dynamicPalette,
  }) {
    final textTheme = AppTypography.createDarkTextTheme();
    final bg = dynamicPalette?.background ?? AppColors.darkBackground;
    final surface = dynamicPalette?.surface ?? AppColors.darkSurface;
    final surfaceElevated =
        dynamicPalette?.surfaceElevated ?? AppColors.darkSurfaceElevated;
    final surfaceOverlay =
        dynamicPalette?.surfaceOverlay ?? AppColors.darkSurfaceOverlay;
    final primary = dynamicPalette?.accent ?? accent.accentColor;
    final primaryLight = dynamicPalette?.accentLight ?? accent.accentLight;
    final gold = dynamicPalette?.accentGold ?? accent.accentGold;
    final glow = dynamicPalette?.accentGlow ?? accent.accentGlow;

    final extension = SonoraThemeExtension(
      surfaceElevated: surfaceElevated,
      surfaceOverlay: surfaceOverlay,
      accentGlow: glow,
      accentGold: gold,
      backgroundGradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [surface, bg],
      ),
      cardGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [surfaceElevated, surface],
      ),
      accentGradient: LinearGradient(colors: [primaryLight, primary]),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: primary,
        onPrimary: Colors.black,
        secondary: gold,
        onSecondary: Colors.black,
        error: AppColors.darkError,
        onError: Colors.white,
        surface: surface,
        onSurface: AppColors.darkTextPrimary,
        outline: AppColors.darkBorder,
        outlineVariant: AppColors.darkBorderHighlight,
      ),
      textTheme: textTheme,
      extensions: [extension],
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        iconTheme: IconThemeData(color: AppColors.darkTextPrimary),
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.darkTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppSpacing.roundedMd,
          side: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: surfaceOverlay,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: primary);
          }
          return const IconThemeData(color: AppColors.darkTextTertiary);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: primary,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.darkTextTertiary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surfaceElevated,
        indicatorColor: surfaceOverlay,
        elevation: 0,
        selectedIconTheme: IconThemeData(color: primary),
        unselectedIconTheme: const IconThemeData(
          color: AppColors.darkTextTertiary,
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: primary,
        ),
        unselectedLabelTextStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.darkTextTertiary,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return primary.withValues(alpha: 0.18);
            }
            return surfaceElevated;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return primary;
            }
            return AppColors.darkTextSecondary;
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: AppColors.darkBorder),
          ),
          shape: WidgetStateProperty.all(
            const RoundedRectangleBorder(borderRadius: AppSpacing.roundedMd),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceElevated.withValues(alpha: 0.94),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceElevated.withValues(alpha: 0.92),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.10),
            width: 0.8,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.06),
        selectedColor: primary.withValues(alpha: 0.20),
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.11),
          width: 0.8,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: const TextStyle(
          fontSize: 12,
          color: AppColors.darkTextPrimary,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: surfaceOverlay,
        thumbColor: primary,
        overlayColor: glow,
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkDivider,
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// Light Theme: Minimalist warm companion theme.
  static ThemeData get lightTheme => buildLightTheme();

  /// Builds custom light theme using the selected [ThemeAccent].
  static ThemeData buildLightTheme({
    ThemeAccent accent = ThemeAccent.roseBlush,
  }) {
    final textTheme = AppTypography.createLightTextTheme();
    final isDefault = accent == ThemeAccent.roseBlush;
    final primaryColor = isDefault ? AppColors.lightAccent : accent.accentColor;
    final glowColor = isDefault ? AppColors.lightAccentGlow : accent.accentGlow;
    final goldColor = isDefault ? AppColors.lightAccentGold : accent.accentGold;

    final extension = SonoraThemeExtension(
      surfaceElevated: AppColors.lightSurfaceElevated,
      surfaceOverlay: AppColors.lightSurfaceOverlay,
      accentGlow: glowColor,
      accentGold: goldColor,
      backgroundGradient: AppColors.lightBackgroundGradient,
      cardGradient: AppColors.lightCardGradient,
      accentGradient: LinearGradient(
        colors: [accent.accentLight, primaryColor],
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.lightBackground,
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: primaryColor,
        onPrimary: Colors.white,
        secondary: goldColor,
        onSecondary: Colors.black,
        error: AppColors.lightError,
        onError: Colors.white,
        surface: AppColors.lightSurface,
        onSurface: AppColors.lightTextPrimary,
        outline: AppColors.lightBorder,
        outlineVariant: AppColors.lightBorderHighlight,
      ),
      textTheme: textTheme,
      extensions: [extension],
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: AppColors.lightTextPrimary),
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.lightTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0.5,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: AppSpacing.roundedMd,
          side: const BorderSide(color: AppColors.lightBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.lightSurface,
        indicatorColor: AppColors.lightSurfaceElevated,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: primaryColor);
          }
          return const IconThemeData(color: AppColors.lightTextTertiary);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: primaryColor,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.lightTextTertiary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.lightSurfaceElevated,
        indicatorColor: AppColors.lightSurfaceOverlay,
        elevation: 0,
        selectedIconTheme: IconThemeData(color: primaryColor),
        unselectedIconTheme: const IconThemeData(
          color: AppColors.lightTextTertiary,
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: primaryColor,
        ),
        unselectedLabelTextStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.lightTextTertiary,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return primaryColor.withValues(alpha: 0.15);
            }
            return AppColors.lightSurfaceElevated;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return primaryColor;
            }
            return AppColors.lightTextSecondary;
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: AppColors.lightBorder),
          ),
          shape: WidgetStateProperty.all(
            const RoundedRectangleBorder(borderRadius: AppSpacing.roundedMd),
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightSurfaceElevated,
        surfaceTintColor: Colors.transparent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.lightSurfaceElevated,
        side: const BorderSide(color: AppColors.lightBorder),
        shape: const RoundedRectangleBorder(borderRadius: AppSpacing.roundedSm),
        labelStyle: const TextStyle(
          fontSize: 12,
          color: AppColors.lightTextPrimary,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryColor,
        inactiveTrackColor: AppColors.lightSurfaceOverlay,
        thumbColor: primaryColor,
        overlayColor: glowColor,
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightDivider,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
