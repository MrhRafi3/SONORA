import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sonora/features/splash/presentation/splash_screen.dart';
import 'package:sonora/features/splash/presentation/widgets/sonora_splash_canvas.dart';
import 'package:sonora/features/splash/presentation/widgets/sonora_splash_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  GoRouter buildTestRouter() {
    return GoRouter(
      initialLocation: '/splash',
      routes: [
        GoRoute(
          path: '/splash',
          builder: (context, state) => const SplashScreen(),
        ),
        GoRoute(
          path: '/',
          builder: (context, state) =>
              const Scaffold(body: Text('Home Target')),
        ),
        GoRoute(
          path: '/downloads',
          builder: (context, state) =>
              const Scaffold(body: Text('Downloads Target')),
        ),
      ],
    );
  }

  Widget buildTestSplash({
    required GoRouter router,
    bool disableAnimations = false,
    Size size = const Size(400, 800),
    EdgeInsets padding = EdgeInsets.zero,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        disableAnimations: disableAnimations,
        size: size,
        padding: padding,
        textScaler: textScaler,
      ),
      child: ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
  }

  double opacityOf(WidgetTester tester, Key key) {
    return tester.widget<Opacity>(find.byKey(key)).opacity;
  }

  testWidgets(
    'SplashScreen renders obsidian backdrop, neon ribbon canvas, SONORA logo, SONORA and MRH STUDIO',
    (tester) async {
      final router = buildTestRouter();

      await tester.pumpWidget(buildTestSplash(router: router));
      await tester.pump();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFF0D0E10));

      final overlay = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(overlay.value.statusBarIconBrightness, Brightness.light);
      expect(overlay.value.statusBarBrightness, Brightness.dark);

      expect(find.byType(SonoraSplashCanvas), findsOneWidget);
      expect(find.byKey(const Key('splash_animation_canvas')), findsOneWidget);
      expect(find.byType(SonoraSplashIcon), findsOneWidget);
      expect(find.byKey(const Key('splash_logo_image')), findsOneWidget);
      expect(find.text('SONORA'), findsOneWidget);
      expect(find.text('MRH STUDIO'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);
    },
  );

  testWidgets(
    'SplashScreen animates icon materialization, SONORA wordmark, MRH STUDIO, and navigates on completion',
    (tester) async {
      final router = buildTestRouter();

      await tester.pumpWidget(buildTestSplash(router: router));

      // Frame 0: Ribbons sweep in first; icon, SONORA, and MRH STUDIO start hidden.
      await tester.pump();
      expect(opacityOf(tester, const Key('splash_icon_opacity')), 0.0);
      expect(opacityOf(tester, const Key('splash_title_opacity')), 0.0);
      expect(opacityOf(tester, const Key('splash_studio_opacity')), 0.0);

      // Mid animation (~1.45s): Icon and SONORA actively revealing.
      await tester.pump(const Duration(milliseconds: 1450));
      expect(
        opacityOf(tester, const Key('splash_icon_opacity')),
        greaterThan(0.3),
      );
      expect(
        opacityOf(tester, const Key('splash_title_opacity')),
        greaterThan(0.1),
      );

      // Settled phase (~2.2s): Icon, SONORA, and MRH STUDIO fully visible while sheen sweeps.
      await tester.pump(const Duration(milliseconds: 750));
      expect(
        opacityOf(tester, const Key('splash_icon_opacity')),
        closeTo(1.0, 0.01),
      );
      expect(
        opacityOf(tester, const Key('splash_title_opacity')),
        closeTo(1.0, 0.01),
      );
      expect(
        opacityOf(tester, const Key('splash_studio_opacity')),
        closeTo(1.0, 0.01),
      );

      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);
    },
  );

  testWidgets('SplashScreen respects reduced-motion accessibility setting', (
    tester,
  ) async {
    final router = buildTestRouter();

    await tester.pumpWidget(
      buildTestSplash(router: router, disableAnimations: true),
    );

    await tester.pump();
    expect(opacityOf(tester, const Key('splash_icon_opacity')), 1.0);
    expect(opacityOf(tester, const Key('splash_title_opacity')), 1.0);
    expect(opacityOf(tester, const Key('splash_studio_opacity')), 1.0);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Home Target'), findsOneWidget);
  });

  testWidgets(
    'SplashScreen supports subsequent launches cleanly without stale state',
    (tester) async {
      final firstRouter = buildTestRouter();
      await tester.pumpWidget(buildTestSplash(router: firstRouter));
      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final secondRouter = buildTestRouter();
      await tester.pumpWidget(buildTestSplash(router: secondRouter));
      await tester.pump();
      expect(opacityOf(tester, const Key('splash_icon_opacity')), 0.0);

      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);
    },
  );

  testWidgets(
    'SplashScreen respects SafeArea and avoids overflow across phone, landscape, and tablet displays',
    (tester) async {
      const viewports = [
        Size(320, 480),
        Size(360, 640),
        Size(412, 915),
        Size(800, 400),
        Size(800, 1200),
      ];

      for (final viewport in viewports) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;

        final router = buildTestRouter();
        await tester.pumpWidget(
          buildTestSplash(
            router: router,
            size: viewport,
            padding: const EdgeInsets.only(top: 44, bottom: 34),
            textScaler: const TextScaler.linear(1.35),
          ),
        );

        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.pump(const Duration(milliseconds: 1400));
        expect(tester.takeException(), isNull);

        await tester.pump(const Duration(milliseconds: 1000));
        expect(tester.takeException(), isNull);

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Home Target'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
