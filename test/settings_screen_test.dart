import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/router.dart';
import 'package:sonora/app/theme/app_theme.dart';
import 'package:sonora/app/theme/theme_accent.dart';
import 'package:sonora/core/constants/app_constants.dart';
import 'package:sonora/core/services/external_link_service.dart';
import 'package:sonora/features/settings/presentation/settings_providers.dart';
import 'package:sonora/features/settings/presentation/settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/about_settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/appearance_settings_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/feedback_screen.dart';
import 'package:sonora/features/settings/presentation/subpages/playback_settings_screen.dart';

void main() {
  group('SettingsScreen — UI/UX Restructuring & Categories', () {
    testWidgets(
      'Uses single Dynamic Dark Gray theme without Light/System toggle and supports accent selection in AppearanceSettingsScreen',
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

        expect(find.text('Light'), findsNothing);
        expect(find.text('System'), findsNothing);
        expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const AppearanceSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dynamic Dark Gray Theme'), findsOneWidget);
        await tester.tap(find.text('Amber Warmth'));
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

      // Verify section headings
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Audio'), findsOneWidget);
      expect(find.text('Legal & Support'), findsOneWidget);
      expect(find.text('About'), findsNothing);

      // Verify only the 5 required sections/rows & About info
      expect(find.text('Listener'), findsOneWidget);
      expect(find.text('Equalizer'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Feedback'), findsOneWidget);
      expect(find.text('SONORA'), findsOneWidget);
      expect(find.text('MRH STUDIO'), findsOneWidget);
      expect(find.text('Developed by MRH RAFI'), findsOneWidget);
      expect(find.text('V1.0.5'), findsOneWidget);

      // Verify removed options are absent
      expect(find.text('@sonora_listener'), findsNothing);
      expect(find.text('Check for Updates'), findsNothing);
      expect(find.text('GitHub Repository'), findsNothing);
      expect(find.text('GPL-3.0 License'), findsNothing);
      expect(find.text('Playback'), findsNothing);
      expect(find.text('Downloads & Storage'), findsNothing);
      expect(find.text('Notifications'), findsNothing);
      expect(find.text('Advanced'), findsNothing);

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'Settings fits cleanly on a 393x873 phone screen and Profile card opens Instagram-style popup',
      (tester) async {
        tester.view.physicalSize = const Size(393, 873);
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

        final aboutRect = tester.getRect(
          find.byKey(const Key('settings_about_card')),
        );
        expect(aboutRect.bottom, lessThanOrEqualTo(873 - 96));

        // Tap Profile card -> opens popup with avatar & name only, no Edit button
        await tester.tap(find.byKey(const Key('settings_profile_card')));
        await tester.pumpAndSettle();

        final popup = find.byKey(const Key('sonora_profile_popup'));
        expect(popup, findsOneWidget);
        expect(
          find.descendant(of: popup, matching: find.text('Listener')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: popup, matching: find.text('Edit')),
          findsNothing,
        );
        expect(
          find.descendant(of: popup, matching: find.text('Edit Profile')),
          findsNothing,
        );

        // Tap backdrop outside popup -> dismisses cleanly
        await tester.tapAt(const Offset(16, 16));
        await tester.pumpAndSettle();
        expect(popup, findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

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
        expect(find.text('MRH STUDIO'), findsOneWidget);
        expect(find.text('Developed by MRH RAFI'), findsOneWidget);
        expect(find.text('V1.0.5'), findsOneWidget);
        expect(find.text('License'), findsNothing);
        expect(find.text('GitHub'), findsNothing);
        expect(find.text('https://github.com/MrhRafi3/SONORA'), findsNothing);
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
      expect(find.text('Feedback'), findsOneWidget);

      // Tap on Feedback row
      await tester.tap(find.text('Feedback'));
      await tester.pumpAndSettle();

      // Should be on FeedbackScreen
      expect(find.byType(FeedbackScreen), findsOneWidget);
      expect(find.text('Send Feedback via Email'), findsOneWidget);

      // Clean unmount
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test(
      'ExternalLinkService.buildFeedbackMailtoUri encodes mailto cleanly',
      () {
        final uri = ExternalLinkService.buildFeedbackMailtoUri(
          feedback: 'EQ slider feels smooth!',
          category: 'Audio & EQ',
        );
        expect(uri.scheme, 'mailto');
        expect(uri.path, 'mrhrafi99@gmail.com');
        expect(uri.query, contains('%20'));
        expect(uri.query, isNot(contains('+')));
        expect(
          uri.queryParameters['subject'],
          'SONORA Feedback [Audio & EQ] (v${AppConstants.appVersion})',
        );
        expect(
          uri.queryParameters['body'],
          contains('EQ slider feels smooth!'),
        );
      },
    );
  });
}
