// Purpose: Regression tests for nav bar has no farmer feed inventory Feeds destination.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/screens/home_shell.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  setUp(() => setUpApp(FakeApi()));

  testWidgets('nav bar has no farmer feed inventory Feeds destination', (
    tester,
  ) async {
    await pumpScreen(tester, const HomeShell());
    await tester.pump();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Feeds'), findsNothing);
    expect(find.text('Feed'), findsNothing);
    expect(find.text('Feed inventory'), findsNothing);
    expect(find.text('Feed types'), findsNothing);

    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final labels = [
      for (final destination in nav.destinations)
        if (destination is NavigationDestination) destination.label,
    ];
    expect(labels, isNot(contains('Feeds')));
    expect(labels, isNot(contains('Feed')));
    expect(labels, contains('Home'));
    expect(labels, contains('Livestock'));
    expect(labels, contains('Breeding'));
    expect(labels, contains('More'));
  });
}
