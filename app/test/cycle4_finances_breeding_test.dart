// Purpose: Regression tests for Cycle 4: expenses CRUD + budget over/delete.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/breeding/breeding_screen.dart';
import 'package:agri_planner/screens/finances/finances_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets('Cycle 4: expenses CRUD + budget over/delete', (tester) async {
    await pumpScreen(tester, const ExpensesScreen());
    expect(find.text('No expenses recorded'), findsOneWidget);

    // Add two expenses.
    await tapText(tester, 'Add expense');
    expect(find.text('Category'), findsOneWidget);
    await enterByPrefix(tester, '₱', '1500');
    await enter(tester, 'e.g. Hog ration', 'Hog ration Q1');
    await tapText(tester, 'Save');
    await settle(tester, 2000);
    expect(find.textContaining('₱1,500'), findsWidgets);
    expect(find.text('Hog ration Q1'), findsOneWidget);

    await tapText(tester, 'Add expense');
    await enterByPrefix(tester, '₱', '2000');
    await tapText(tester, 'Save');
    await settle(tester, 2000);
    expect(find.textContaining('Total: ₱3,500.00'), findsOneWidget);

    // Budget of 2000 with 3500 spent -> over budget.
    await pumpScreen(tester, const BudgetsScreen());
    expect(find.text('No budgets'), findsOneWidget);
    await tapText(tester, 'Add budget');
    // The budget name used to default to kExpenseCategories.first ('feed'),
    // so saving without touching the dropdown silently created a budget called
    // "Feed". It now has to be chosen explicitly.
    await selectDropdown(tester, 'Name', 'Feed');
    await enterByPrefix(tester, '₱', '2000');
    await tapText(tester, 'Save');
    await settle(tester, 2000);
    // The option displays "Feed" but stores the raw category key, which is
    // what the list renders.
    expect(find.text('feed'), findsWidgets);
    expect(find.textContaining('₱3,500.00 / ₱2,000.00'), findsOneWidget);
    expect(find.textContaining('Over budget!'), findsOneWidget);

    // Delete the budget.
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await settle(tester, 500);
    await tapText(tester, 'Delete');
    await settle(tester, 2000);
    expect(fake.budgets, isEmpty);
    expect(find.text('No budgets'), findsOneWidget);

    // Back to expenses: delete the most recent expense (2000).
    await pumpScreen(tester, const ExpensesScreen());
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await settle(tester, 500);
    await tapText(tester, 'Delete');
    await settle(tester, 2000);
    expect(fake.expenses, hasLength(1));
    expect(find.textContaining('Total: ₱1,500.00'), findsOneWidget);
  });

  testWidgets('Cycle 4: breeding event add + upcoming + delete', (
    tester,
  ) async {
    fake.seedPig(
      Pig(
        id: 'sow1',
        tag: 'S-001',
        name: 'Sow A',
        sex: 'female',
        pigType: 'breeder',
      ),
    );

    await pumpScreen(tester, const BreedingScreen());
    expect(
      find.text('No upcoming farrowing or weaning events.'),
      findsOneWidget,
    );
    expect(find.textContaining('No breeding events yet'), findsOneWidget);

    // Record a mating event for the sow.
    await tapText(tester, 'New event');
    expect(find.text('New breeding event'), findsOneWidget);
    await selectDropdown(tester, 'Select sow', 'Sow A (S-001)');
    await tapText(tester, 'Save');
    await settle(tester, 2000);

    // History shows the mating + expected due date; upcoming shows farrowing.
    expect(find.textContaining('Sow A (S-001) · Mating'), findsOneWidget);
    expect(find.textContaining('Expected '), findsWidgets);
    expect(find.text('Farrowing expected'), findsOneWidget);

    // Delete the event -> both sections empty again.
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await settle(tester, 500);
    await tapText(tester, 'Delete');
    await settle(tester, 2000);
    expect(fake.breeding, isEmpty);
    expect(
      find.text('No upcoming farrowing or weaning events.'),
      findsOneWidget,
    );
  });
}
