import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/app.dart';

void main() {
  testWidgets('AppShell navigates between destinations in online-only mode', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: SonoraApp()));
    await tester.pumpAndSettle();

    // 1. Initial on Home shows LastWave-inspired online Home
    expect(find.text('Stay in the Moment.'), findsOneWidget);
    expect(find.text('Quick access'), findsOneWidget);

    // 2. Tap Library tab
    await tester.tap(find.byIcon(Icons.library_music_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsWidgets);
    expect(find.text('Playlist'), findsOneWidget);
    expect(find.text('Favourites'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Artist'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('History'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Album'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);

    // 3. Tap Search tab
    await tester.tap(find.byIcon(Icons.search_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Suggested searches'), findsNothing);
    expect(find.text('Browse genres'), findsOneWidget);
    expect(find.text('POP'), findsOneWidget);
    expect(find.text('LO-FI'), findsOneWidget);
    expect(find.text('BANGLA'), findsOneWidget);
    expect(find.text('HINDI'), findsOneWidget);

    // 4. Tap Settings tab
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Feedback'), findsOneWidget);
    expect(find.text('Developed by MRH RAFI'), findsOneWidget);

    // 5. Clean launch has no demo track in MiniPlayer
    expect(find.text('Clair de Lune (Audiophile Re-Master)'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('AppShell adapts to wide tablet layout with NavigationRail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const ProviderScope(child: SonoraApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
