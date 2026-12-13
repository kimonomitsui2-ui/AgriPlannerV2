// Purpose: Regression tests for Cycle 2: add pig, edit, growth record, delete.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/screens/livestock/livestock_screen.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';
import 'package:agri_planner/screens/livestock/pig_form_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 2: add pig, edit, growth record, delete', (tester) async {
    await pumpScreen(tester, const LivestockScreen());

    // Empty state first.
    expect(find.text('No active hogs'), findsOneWidget);

    // Add a pig via the form.
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester, 300);
    final single = find.text('Add one hog');
    if (single.evaluate().isNotEmpty) {
      await tapText(tester, 'Add one hog');
      await settle(tester, 300);
    }
    expect(find.byType(PigFormScreen), findsOneWidget);
    await enter(tester, 'e.g. P-001', 'P-001');
    await enter(tester, 'e.g. Duroc 1', 'Duroc 1');
    await enter(tester, 'e.g. Pen A1', 'Pen A1');
    await enter(tester, 'e.g. 20', '20');
    await enter(tester, 'e.g. 90 (market weight)', '100');
    await tapText(tester, 'Save');
    await settle(tester, 3000);

    // Back on the list, pig should be present.
    expect(find.text('Duroc 1 (P-001)'), findsOneWidget);
    expect(fake.pigs, hasLength(1));

    // Open the pig detail screen.
    await tester.tap(find.text('Duroc 1 (P-001)'));
    await settle(tester, 3000);
    expect(find.byType(PigDetailScreen), findsOneWidget);
    expect(find.text('No growth records'), findsOneWidget);

    // Add two growth records so the chart renders.
    Future<void> addWeight(String hint) async {
      await tapText(tester, 'Add weight');
      await tester.pump(const Duration(milliseconds: 300));
      // Date picker opens first; accept the default date.
      await tapText(tester, 'OK');
      await settle(tester, 500);
      await enter(tester, 'e.g. 45.5', hint);
      await tapText(tester, 'Save');
      await settle(tester, 2000);
    }

    await addWeight('45');
    await addWeight('60');

    expect(fake.growth, hasLength(2));
    // Records rendered (ListTile titles show "kg").
    expect(find.text('45 kg'), findsOneWidget);
    expect(find.text('60 kg'), findsWidgets);

    // Edit the pig: pencil icon -> change pen -> save. Edit pops back to the
    // list, which reloads.
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await settle(tester, 2000);
    expect(find.byType(PigFormScreen), findsOneWidget);
    await enter(tester, 'e.g. Pen A1', 'Pen B2');
    await tapText(tester, 'Save');
    await settle(tester, 3000);
    expect(fake.pigs.first.pen, 'Pen B2');
    expect(find.text('Duroc 1 (P-001)'), findsOneWidget);
    // Re-open detail to confirm the updated pen is shown.
    await tester.tap(find.text('Duroc 1 (P-001)'));
    await settle(tester, 2000);
    expect(find.text('Pen B2'), findsOneWidget);

    // Delete the pig from detail screen (appbar icon opens confirm dialog).
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.delete_outline),
      ),
    );
    await settle(tester, 500);
    await tapText(tester, 'Delete');
    await settle(tester, 3000);
    // Back on the liveststock list, pig is gone.
    expect(fake.pigs, isEmpty);
    expect(find.text('No active hogs'), findsOneWidget);
  });
}
