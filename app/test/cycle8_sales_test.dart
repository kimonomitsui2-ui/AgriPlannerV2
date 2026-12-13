// Purpose: Regression tests for Cycle 8: sales — empty state.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/expense.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/models/sale.dart';
import 'package:agri_planner/screens/finances/finances_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 8: sales — empty state', (tester) async {
    await pumpScreen(tester, const SalesScreen());

    expect(find.widgetWithText(AppBar, 'Sales'), findsOneWidget);
    expect(find.text('No sales recorded'), findsOneWidget);
    expect(find.text('Income this month'), findsOneWidget);
    expect(find.text('Add sale'), findsOneWidget);
  });

  testWidgets('Cycle 8: sales — seeded sale shows income, per-kg and buyer', (
    tester,
  ) async {
    final pig = Pig(
      id: 'a',
      tag: 'A1',
      name: 'Alpha',
      pigType: 'fattening',
      status: 'sold',
    );
    fake.seedPig(pig);
    fake.sales.add(
      Sale(
        id: 'sl1',
        pigId: 'a',
        date: DateTime.now(),
        salePrice: 4200,
        weightKg: 100,
        buyer: 'Trader',
      ),
    );
    fake.expenses.add(
      Expense(
        id: 'e1',
        date: DateTime.now(),
        category: 'feed',
        amount: 1500,
        description: '',
      ),
    );

    await pumpScreen(tester, const SalesScreen());

    expect(find.text('No sales recorded'), findsNothing);
    expect(find.textContaining('Total income:'), findsOneWidget);
    expect(find.textContaining('4,200'), findsWidgets);
    expect(find.textContaining('Alpha (A1)'), findsOneWidget);
    expect(find.textContaining('42.00'), findsOneWidget);
    expect(find.textContaining('Trader'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
  });

  testWidgets('Cycle 8: sales — add a sale through the form updates income', (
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

    await pumpScreen(tester, const SalesScreen());
    await tapText(tester, 'Add sale');
    expect(find.widgetWithText(AppBar, 'Add sale'), findsOneWidget);

    await selectDropdown(tester, 'Select hog', 'Alpha (A1)');
    await enterByPrefix(tester, '₱', '8200');
    await enterByHint(tester, 'e.g. 95', '100');
    await enterByHint(tester, 'e.g. Local trader', 'Trader');

    await tapText(tester, 'Save');
    expect(find.widgetWithText(AppBar, 'Add sale'), findsNothing);

    expect(find.text('No sales recorded'), findsNothing);
    expect(find.textContaining('8,200'), findsWidgets);
    expect(find.textContaining('Alpha (A1)'), findsOneWidget);
    expect(find.textContaining('Trader'), findsOneWidget);
  });
}
