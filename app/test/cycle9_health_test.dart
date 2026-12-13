// Purpose: Regression tests for Cycle 9: health — pig detail shows empty health log.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/health_event.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/dashboard/dashboard_screen.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 9: health — pig detail shows empty health log', (
    tester,
  ) async {
    final pig = Pig(
      id: 'a',
      tag: 'A1',
      name: 'Alpha',
      pigType: 'fattening',
      status: 'active',
    );
    fake.seedPig(pig);

    await pumpScreen(tester, PigDetailScreen(pig: pig));

    expect(find.text('Health log'), findsOneWidget);
    await scrollToText(tester, 'No health records');
    expect(find.text('No health records'), findsOneWidget);
  });

  testWidgets('Cycle 9: health — add a record through the form appears', (
    tester,
  ) async {
    final pig = Pig(
      id: 'a',
      tag: 'A1',
      name: 'Alpha',
      pigType: 'fattening',
      status: 'active',
    );
    fake.seedPig(pig);

    await pumpScreen(tester, PigDetailScreen(pig: pig));
    await scrollToText(tester, 'Add record');
    await tapText(tester, 'Add record');

    expect(find.widgetWithText(AppBar, 'Add health record'), findsOneWidget);
    await enterByHint(tester, 'e.g. Coughing, off-feed', 'Coughing, off-feed');
    await enterByHint(tester, 'e.g. Oxytetracycline', 'Oxytetracycline');
    await enterByHint(tester, 'Vet advice, follow-up', 'Recheck in 3 days');

    await tapText(tester, 'Save');
    expect(find.widgetWithText(AppBar, 'Add health record'), findsNothing);

    await scrollToText(tester, 'Coughing');
    expect(find.text('No health records'), findsNothing);
    expect(find.textContaining('Vaccination'), findsOneWidget);
    expect(find.textContaining('Coughing, off-feed'), findsOneWidget);
    expect(find.textContaining('Rx: Oxytetracycline'), findsOneWidget);
  });

  testWidgets('Cycle 9: health — dashboard shows alerts for ongoing events', (
    tester,
  ) async {
    fake.seedPig(
      Pig(
        id: 'a',
        tag: 'A1',
        name: 'Alpha',
        pigType: 'fattening',
        status: 'active',
      ),
    );
    fake.health.add(
      HealthEvent(
        id: 'h1',
        pigId: 'a',
        date: DateTime.now(),
        eventType: 'illness',
        symptom: 'Coughing',
        outcome: 'ongoing',
      ),
    );

    await pumpScreen(tester, const DashboardScreen());

    await scrollToText(tester, 'Health alerts');
    expect(find.text('Health alerts'), findsOneWidget);
    expect(find.text('Alpha (A1) · Illness'), findsOneWidget);
  });

  testWidgets('Cycle 9: health — no alert card when nothing ongoing', (
    tester,
  ) async {
    fake.health.add(
      HealthEvent(
        id: 'h1',
        pigId: 'a',
        date: DateTime.now(),
        eventType: 'vaccination',
        outcome: 'recovered',
      ),
    );

    await pumpScreen(tester, const DashboardScreen());

    expect(find.text('Health alerts'), findsNothing);
  });
}
