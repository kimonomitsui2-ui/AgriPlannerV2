import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:agri_planner/app.dart';
import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/screens/home_shell.dart';

/// Bounded pump loop. We avoid pumpAndSettle because progress indicators
/// (CircularProgressIndicator) animate forever and would never "settle".
Future<void> settle(WidgetTester tester, [int ms = 2000]) async {
  final steps = ms ~/ 50;
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const AgriPlannerApp());
  for (var i = 0; i < 100 && !AppSession.instance.loaded; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  Finder finder = find.widgetWithText(FilledButton, text);
  if (finder.evaluate().isEmpty) finder = find.text(text);
  expect(finder, findsWidgets, reason: 'tapText "$text"');
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  final f = find.byWidgetPredicate((w) =>
      w is TextField &&
      (w.decoration?.labelText?.toLowerCase().contains(label.toLowerCase()) ??
          false));
  expect(f, findsOneWidget, reason: 'field with label containing "$label"');
  await tester.enterText(f.first, value);
  await settle(tester, 300);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Cycle 1: register, settings, logout, login',
      (tester) async {
    final email =
        'cycle1_${DateTime.now().millisecondsSinceEpoch}@test.local';
    const password = 'Test2026!';

    await pumpApp(tester);

    // Login screen should be visible (no session on first run).
    expect(find.text('Sign in'), findsOneWidget);

    // Register a fresh account + farm.
    await tapText(tester, 'Create an account');
    await enter(tester, 'Farm name', 'Integration Farm');
    await enter(tester, 'Email', email);
    await enter(tester, 'Password', password);
    await enter(tester, 'Confirm password', password);
    await tapText(tester, 'Create my account');
    await settle(tester, 4000);

    // After registering we land on the HomeShell dashboard.
    expect(AppSession.instance.authenticated, isTrue);
    expect(find.byType(HomeShell), findsOneWidget);
    expect(AppSession.instance.farm?.getStringValue('name'),
        'Integration Farm');

    // Dashboard shows empty-state card (no pigs yet).
    expect(find.text('No pigs yet'), findsOneWidget);

    // Navigate to More -> Settings and verify the page renders.
    await tester.tap(find.text('More'));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(find.text('Server address'), findsOneWidget);

    // Sign out -> login screen returns.
    await tapText(tester, 'Sign out');
    await settle(tester, 3000);
    expect(AppSession.instance.authenticated, isFalse);
    expect(find.text('Sign in'), findsOneWidget);

    // Login again with the same credentials -> back to dashboard.
    await enter(tester, 'Email', email);
    await enter(tester, 'Password', password);
    await tapText(tester, 'Sign in');
    await settle(tester, 4000);
    expect(AppSession.instance.authenticated, isTrue);
    expect(find.byType(HomeShell), findsOneWidget);
  });
}