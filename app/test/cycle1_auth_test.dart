// Purpose: Regression tests for Cycle 1: validation blocks blank sign-in.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/app.dart';
import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/screens/auth/login_screen.dart';
import 'package:agri_planner/screens/home_shell.dart';
import 'package:agri_planner/services/api.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';
import 'helpers/fake_pocketbase.dart';

void main() {
  late FakePocketBase fakePb;
  late FakeApi fakeApi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fakePb = FakePocketBase();
    fakeApi = FakeApi();
    final s = AppSession.instance;
    s.user = null;
    s.farm = null;
    s.loaded = false;
    s.serverUrl = '';
    Api.instance = fakeApi;
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(const AgriPlannerApp());
    await settle(tester, 800);
    // AppSession.init() rebuilds its own PocketBase from prefs; swap it with
    // the fake AFTER init completes so login/register stay offline.
    AppSession.instance.pb = fakePb;
  }

  testWidgets('Cycle 1: validation blocks blank sign-in', (tester) async {
    await pumpApp(tester);
    expect(find.byType(LoginScreen), findsOneWidget);

    await tapText(tester, 'Sign in');
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);
  });

  testWidgets('Cycle 1: login screen exposes no server-address UI', (
    tester,
  ) async {
    await pumpApp(tester);

    // Deployed builds use an embedded DEFAULT_SERVER_URL, so the login screen
    // must not offer a server address / connect dialog.
    expect(find.byIcon(Icons.dns_outlined), findsNothing);
    expect(find.text('Connect to your farm server'), findsNothing);
    expect(find.text('Save & connect'), findsNothing);
    expect(find.textContaining('farm server'), findsNothing);
  });

  testWidgets('Cycle 1: failed login shows an error snack', (tester) async {
    await pumpApp(tester);
    fakePb.users.failAuth = true;

    await enter(tester, 'Email', 'bad@test.local');
    await enter(tester, 'Password', 'wrongpass1');
    await tapText(tester, 'Sign in');
    await settle(tester, 800);

    expect(
      find.textContaining('Login failed: Invalid credentials.'),
      findsOneWidget,
    );
    expect(find.byType(HomeShell), findsNothing);
  });

  testWidgets('Cycle 1: successful login lands on the home shell', (
    tester,
  ) async {
    await pumpApp(tester);

    await enter(tester, 'Email', 'owner@test.local');
    await enter(tester, 'Password', 'Password2026!');
    await tapText(tester, 'Sign in');
    await settle(tester, 1500);

    expect(find.byType(HomeShell), findsOneWidget);
    expect(AppSession.instance.authenticated, isTrue);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Cycle 1: register form validation + flow', (tester) async {
    await pumpApp(tester);
    await tapText(tester, 'Create an account');
    await settle(tester, 400);
    expect(find.byType(RegisterScreen), findsOneWidget);

    // Blank submit -> every validator fires (passwords equal when both empty).
    await tapText(tester, 'Create my account');
    expect(find.text('Enter a farm name'), findsOneWidget);
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Enter a password'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsNothing);

    // Mismatched confirm password.
    await enter(tester, 'Password', 'Password2026!');
    await enter(tester, 'Confirm password', 'Different!');
    await tapText(tester, 'Create my account');
    expect(find.text('Passwords do not match'), findsOneWidget);

    // Valid registration -> home shell.
    await enter(tester, 'Confirm password', 'Password2026!');
    await enter(tester, 'Farm name', 'Sunrise Farm');
    await enter(tester, 'Email', 'sunrise@test.local');
    await selectDropdown(tester, 'Region', 'National Capital Region');
    await selectDropdown(tester, 'Province', 'Metro Manila');
    await selectDropdown(tester, 'City / Municipality', 'Quezon City');
    await tapText(tester, 'Create my account');
    await settle(tester, 1500);

    expect(find.byType(HomeShell), findsOneWidget);
    expect(AppSession.instance.farm?.getStringValue('name'), 'Sunrise Farm');

    // Sign out via home shell settings -> back to login.
    final s = AppSession.instance;
    await s.logout();
    await settle(tester, 300);
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
