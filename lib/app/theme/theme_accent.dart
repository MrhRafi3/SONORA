import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/app_preferences_service.dart';

/// Available accent color palettes in SONORA.
enum ThemeAccent {
  roseBlush(
    id: 'rose',
    name: 'Rose Blush',
    accentColor: Color(0xFFE8C5C9),
    accentLight: Color(0xFFF3DADD),
    accentGold: Color(0xFFC799A0),
    accentGlow: Color(0x33E8C5C9),
  ),
  amberWarmth(
    id: 'amber',
    name: 'Amber Warmth',
    accentColor: Color(0xFFE59866),
    accentLight: Color(0xFFF0B27A),
    accentGold: Color(0xFFE5C07B),
    accentGlow: Color(0x33E59866),
  ),
  roseCopper(
    id: 'copper',
    name: 'Rose Copper',
    accentColor: Color(0xFFE07A5F),
    accentLight: Color(0xFFF4A261),
    accentGold: Color(0xFFE76F51),
    accentGlow: Color(0x33E07A5F),
  ),
  champagneGold(
    id: 'gold',
    name: 'Champagne Gold',
    accentColor: Color(0xFFE5C07B),
    accentLight: Color(0xFFF9E79F),
    accentGold: Color(0xFFD4AC0D),
    accentGlow: Color(0x33E5C07B),
  ),
  emeraldVelvet(
    id: 'emerald',
    name: 'Emerald Velvet',
    accentColor: Color(0xFF52B788),
    accentLight: Color(0xFF74C69D),
    accentGold: Color(0xFF95D5B2),
    accentGlow: Color(0x3352B788),
  ),
  sapphireTube(
    id: 'sapphire',
    name: 'Sapphire Tube',
    accentColor: Color(0xFF5DADE2),
    accentLight: Color(0xFF85C1E9),
    accentGold: Color(0xFFAED6F1),
    accentGlow: Color(0x335DADE2),
  );

  const ThemeAccent({
    required this.id,
    required this.name,
    required this.accentColor,
    required this.accentLight,
    required this.accentGold,
    required this.accentGlow,
  });

  final String id;
  final String name;
  final Color accentColor;
  final Color accentLight;
  final Color accentGold;
  final Color accentGlow;
}

/// Riverpod notifier managing active accent theme.
class ThemeAccentNotifier extends Notifier<ThemeAccent> {
  static const _prefKey = 'theme_accent';
  bool _hasUserOverride = false;

  @override
  ThemeAccent build() {
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_hydrate());
    }
    return ThemeAccent.roseBlush;
  }

  Future<void> _hydrate() async {
    final prefs = await const AppPreferencesService().loadAll();
    if (!ref.mounted || _hasUserOverride) return;
    final parsed = AppPreferencesService.parseAccent(
      prefs[_prefKey] as String?,
    );
    if (parsed != null) {
      state = parsed;
    }
  }

  void setAccent(ThemeAccent accent) {
    _hasUserOverride = true;
    state = accent;
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(const AppPreferencesService().updateKey(_prefKey, accent.id));
    }
  }
}

/// Provider for active accent palette.
final themeAccentProvider = NotifierProvider<ThemeAccentNotifier, ThemeAccent>(
  ThemeAccentNotifier.new,
);
