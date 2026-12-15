import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/router.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/app/theme/theme_accent.dart';
import 'package:sonora/features/settings/presentation/settings_providers.dart';
import 'package:sonora/features/settings/presentation/settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/about_settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/appearance_settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/playback_settings_screen.dart';

void main() {
  group('SettingsScreen — UI/UX Restructuring & Categories', () {
    testWidgets(
      'Uses single Dynamic Dark Gray theme without Light/System toggle and supports accent selection',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dynamic Dark Gray'), findsOneWidget);
        expect(find.text('Light'), findsNothing);
        expect(find.text('System'), findsNothing);

        await tester.tap(find.byTooltip('Amber Warmth'));
        await tester.pumpAndSettle();
        expect(container.read(themeAccentProvider), ThemeAccent.amberWarmth);

        // Clean unmount
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('Renders all consolidated category cards on main screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify header sections
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Account & Preferences'), findsOneWidget);

      // Verify all consolidated category cards
      expect(find.text('Profile & Listening Stats'), findsOneWidget);
      expect(find.text('Playback & Streaming'), findsOneWidget);
      expect(find.text('Equalizer & Sound'), findsOneWidget);
      expect(find.text('Appearance & Personalization'), findsOneWidget);
      expect(find.text('Storage, Cache & Downloads'), findsOneWidget);
      expect(find.text('Notifications & Media Session'), findsOneWidget);
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('About SONORA'), findsOneWidget);

      expect(find.text('v1.0.1'), findsOneWidget);

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('PlaybackSettingsScreen toggles options and updates state', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const PlaybackSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Streaming Quality'), findsOneWidget);
      expect(find.text('Stream on Wi-Fi Only'), findsOneWidget);
      expect(find.text('Radio Autoplay'), findsOneWidget);
      expect(find.text('Gapless Playback'), findsOneWidget);
      expect(find.text('Crossfade'), findsOneWidget);
      expect(find.text('Pause on Disconnect'), findsOneWidget);

      // Initial state is true
      expect(container.read(settingsProvider).gaplessPlayback, isTrue);

      // Tap crossfade tile to open dialog
      await tester.tap(find.text('Crossfade'));
      await tester.pumpAndSettle();

      expect(find.text('Crossfade Duration'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);

      // Tap Done
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'AboutSettingsScreen prominently displays developer credit MRH RAFI',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const AboutSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SONORA'), findsOneWidget);
        expect(find.text('VERSION 1.0.1'), findsOneWidget);
        expect(
          find.text('A modern online music streaming application.'),
          findsOneWidget,
        );

        expect(find.text('DEVELOPER'), findsOneWidget);
        expect(find.text('MRH RAFI'), findsOneWidget);

        expect(find.text('License'), findsOneWidget);
        expect(find.text('GitHub'), findsOneWidget);
        expect(find.text('https://github.com/MrhRafi3/SONORA'), findsOneWidget);
        expect(find.text('Third-Party Acknowledgements'), findsNothing);
        expect(find.text('Privacy Information'), findsNothing);

        // Clean unmount
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('AppearanceSettingsScreen renders themes and accents', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const AppearanceSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Appearance & Personalization'), findsOneWidget);
      expect(find.text('Audiophile Accents'), findsOneWidget);
      expect(find.text('Amber Warmth'), findsOneWidget);
      expect(find.text('Rose Copper'), findsOneWidget);
      expect(find.text('Champagne Gold'), findsOneWidget);
      expect(find.text('Emerald Velvet'), findsOneWidget);
      expect(find.text('Sapphire Tube'), findsOneWidget);

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Router navigates smoothly to Settings subpages', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.darkTheme,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to /settings
      router.go('/settings');
      await tester.pumpAndSettle();
      expect(find.text('Account & Preferences'), findsOneWidget);

      // Tap on About SONORA card
      await tester.tap(find.text('About SONORA'));
      await tester.pumpAndSettle();

      // Should be on About page with MRH RAFI credit
      expect(find.text('MRH RAFI'), findsOneWidget);
      expect(find.text('DEVELOPER'), findsOneWidget);

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
