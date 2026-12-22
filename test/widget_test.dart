import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/app/app.dart';

void main() {
  testWidgets('SonoraApp launches with LastWave-inspired online Home screen', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: SonoraApp()));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Stay in the Moment.'), findsOneWidget);
    expect(find.text('Quick access'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -360));
    await tester.pumpAndSettle();
    expect(find.text('Quick picks'), findsOneWidget);

    // Clean launch has no dummy local demo track in mini-player
    expect(find.text('Clair de Lune (Audiophile Re-Master)'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
