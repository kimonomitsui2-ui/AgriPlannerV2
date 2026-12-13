// Purpose: Regression tests for Cycle 5: reports — summary + feed + movements.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/models/expense.dart';
import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/reports/reports_screen.dart';
import 'package:agri_planner/screens/settings/settings_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';
import 'helpers/fake_pocketbase.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 5: reports — summary + feed + movements', (tester) async {
    for (var i = 0; i < 2; i++) {
      fake.seedPig(Pig(id: 'a$i', tag: 'A-$i', status: 'active'));
    }
    fake.seedPig(Pig(id: 's', tag: 'R-S', status: 'sold'));
    fake.seedPig(Pig(id: 'd', tag: 'R-D', status: 'died'));
    fake.feeds.add(FeedType(id: 'f1', name: 'Grower pellets'));
    fake.expenses.addAll([
      Expense(
        id: 'e1',
        date: DateTime.now(),
        category: 'feed',
        amount: 1000,
        description: '',
      ),
      Expense(
        id: 'e2',
        date: DateTime.now(),
        category: 'veterinary',
        amount: 500,
        description: '',
      ),
    ]);

    await pumpScreen(tester, const ReportsScreen());

    expect(find.text('4'), findsWidgets);
    expect(find.text('2'), findsWidgets);
    expect(find.text('1'), findsWidgets);
    expect(find.text('Hogs by status'), findsOneWidget);
    await scrollToText(tester, 'Total expenses: ₱1,500.00');
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
  });

  testWidgets('Cycle 5: settings — server address removed', (tester) async {
    await pumpScreen(tester, const SettingsScreen());
    await scrollToText(tester, 'Test Farm');
    expect(find.text('Test Farm'), findsOneWidget);
    expect(find.text('t@test.local'), findsOneWidget);

    await scrollToTop(tester);

    expect(find.text('Server address'), findsNothing);
    expect(find.text('Test connection'), findsNothing);
    expect(find.text('Save & sign in again'), findsNothing);
    expect(find.text('http://<laptop-ip>:8090'), findsNothing);
  });

  testWidgets('Cycle 5: settings — sign out clears session', (tester) async {
    final s = AppSession.instance;
    s.pb = FakePocketBase();
    s.pb.authStore.save(kFakeToken, s.user);
    expect(s.authenticated, isTrue);

    await pumpScreen(tester, const SettingsScreen());
    await scrollToText(tester, 'Sign out');
    await tapText(tester, 'Sign out');
    await settle(tester, 300);

    expect(s.user, isNull);
    expect(s.farm, isNull);
    expect(s.authenticated, isFalse);
  });
}
