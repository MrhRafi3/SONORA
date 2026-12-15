import 'package:material_ui/material_ui.dart';

/// Design tokens for SONORA's LastWave-inspired dark obsidian & warm rose palette.
abstract final class AppColors {
  // --- Dark Gray Palette (Cohesive Dark Gray & Artwork-Adaptive Identity) ---
  static const Color darkBackground = Color(0xFF141518);
  static const Color darkSurface = Color(0xFF1C1E22);
  static const Color darkSurfaceElevated = Color(0xFF24272C);
  static const Color darkSurfaceOverlay = Color(0xFF2E3238);

  static const Color darkGlassFill = Color(0xA61C1E22);
  static const Color darkGlassBorder = Color(0x26FFFFFF);
  static const Color darkRoseGlass = Color(0x29E8C5C9);

  // Warm muted rose/pink primary accent (LastWave reference)
  static const Color darkAccent = Color(0xFFE8C5C9);
  static const Color darkAccentLight = Color(0xFFF3DADD);
  static const Color darkAccentGold = Color(0xFFC799A0);
  static const Color darkAccentGlow = Color(0x33E8C5C9);

  static const Color darkTextPrimary = Color(0xFFF6F2F3);
  static const Color darkTextSecondary = Color(0xFFB3A9AC);
  static const Color darkTextTertiary = Color(0xFF7D7477);
  static const Color darkTextDisabled = Color(0xFF524B4E);

  static const Color darkBorder = Color(0xFF33373E);
  static const Color darkBorderHighlight = Color(0xFF454A54);
  static const Color darkDivider = Color(0xFF25282E);

  // Status colors (Dark)
  static const Color darkSuccess = Color(0xFF58C479);
  static const Color darkWarning = Color(0xFFF3A847);
  static const Color darkError = Color(0xFFE66767);
  static const Color darkInfo = Color(0xFF7AB8E8);

  // --- Light Palette (Frosted Cool-Mist Porcelain with Restrained Accents) ---
  static const Color lightBackground = Color(0xFFECEFF1);
  static const Color lightSurface = Color(0xF5FFFFFF);
  static const Color lightSurfaceElevated = Color(0xFAFFFFFF);
  static const Color lightSurfaceOverlay = Color(0xFFE1E7EC);

  static const Color lightAccent = Color(0xFFA84D5F);
  static const Color lightAccentLight = Color(0xFFC97888);
  static const Color lightAccentGold = Color(0xFF8C4150);
  static const Color lightAccentGlow = Color(0x24A84D5F);
  static const Color lightAccentGreen = Color(0xFF2D7A56);
  static const Color lightAccentOrange = Color(0xFFC96A2B);

  static const Color lightTextPrimary = Color(0xFF15181C);
  static const Color lightTextSecondary = Color(0xFF47505B);
  static const Color lightTextTertiary = Color(0xFF6B7480);
  static const Color lightTextDisabled = Color(0xFF98A1AD);

  static const Color lightBorder = Color(0xFFD5DCE2);
  static const Color lightBorderHighlight = Color(0xFFC2CCD5);
  static const Color lightDivider = Color(0xFFE2E7EC);

  // Status colors (Light)
  static const Color lightSuccess = Color(0xFF2ECC71);
  static const Color lightWarning = Color(0xFFE67E22);
  static const Color lightError = Color(0xFFC0392B);
  static const Color lightInfo = Color(0xFF2980B9);

  // --- Gradients ---
  static const LinearGradient darkBackgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1A1C20), Color(0xFF141518)],
  );

  static const LinearGradient darkCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF272A30), Color(0xFF1C1E22)],
  );

  static const LinearGradient darkAccentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF3DADD), Color(0xFFE8C5C9)],
  );

  static const LinearGradient lightBackgroundGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFEEF1F4), Color(0xFFE9ECEF), Color(0xFFF1ECEB)],
  );

  static const LinearGradient lightCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFAFFFFFF), Color(0xF0F6F8FA)],
  );

  static const LinearGradient champagneGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF3DADD), Color(0xFFC799A0)],
  );
}
