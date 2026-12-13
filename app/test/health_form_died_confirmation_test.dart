// Purpose: Confirm Died outcome before saving + mark hog died; cancel saves nothing.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/health_form_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  Future<void> pumpDiedForm(WidgetTester tester) async {
    fake.seedPig(
      Pig(id: 'p1', tag: 'P1', pigType: 'fattening', status: 'active'),
    );
    await pumpScreen(
      tester,
      const HealthFormScreen(pigId: 'p1', pigLabel: 'P1'),
    );

    final outcome = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> && w.initialValue == 'ongoing',
    );
    expect(outcome, findsOneWidget);
    await tester.ensureVisible(outcome);
    await tester.tap(outcome, warnIfMissed: false);
    await tester.pump();

    final died = find.text('Died');
    expect(died, findsWidgets);
    await tester.tap(died.last, warnIfMissed: false);
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    final saveButton = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton, warnIfMissed: false);
    await tester.pump();
  }

  testWidgets('Died outcome asks for confirmation; cancel saves nothing', (
    tester,
  ) async {
    await pumpDiedForm(tester);
    await save(tester);

    expect(find.text('Confirm Died'), findsOneWidget);
    expect(
      find.textContaining('cannot be changed back to active'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pump();

    expect(find.text('Confirm Died'), findsNothing);
    expect(fake.health, isEmpty);
    expect(fake.pigs.single.status, 'active');
  });

  testWidgets('Confirm Died saves outcome + marks hog died', (tester) async {
    await pumpDiedForm(tester);
    await save(tester);

    expect(find.text('Confirm Died'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm died'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(fake.health.single.outcome, 'died');
    expect(fake.pigs.single.status, 'died');
  });
}
