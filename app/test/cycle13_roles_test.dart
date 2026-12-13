// Purpose: Regression tests for isAdmin is false for a plain hog farmer.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/app.dart';
import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/models/admin_account.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/admin/admin_console.dart';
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
    AppSession.instance.pb = fakePb;
  }

  group('roles', () {
    testWidgets('isAdmin is false for a plain hog farmer', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      await s.login('demo@agri.test', 'pw12345678');
      expect(s.authenticated, isTrue);
      expect(s.isAdmin, isFalse);
    });

    testWidgets('isAdmin is true for role=admin', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      await s.login('boss@agri.test', 'pw12345678');
      expect(s.isAdmin, isTrue);
    });

    testWidgets('public register always sends role=user', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'user';
      await s.register('new@agri.test', 'pw12345678', 'Sunrise Farm');
      expect(fakePb.createdUsers, isNotEmpty);
      expect(fakePb.createdUsers.first['role'], 'user');
      expect(s.isAdmin, isFalse);
    });
  });

  group('farmless admin login', () {
    testWidgets('admin login skips the farm lookup and clears farm', (
      tester,
    ) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      // Seed a farm from a previous farmer session; admin login must drop it.
      s.farm = RecordModel.fromJson({'id': 'farm1', 'name': 'Old Farm'});

      await s.login('boss@agri.test', 'pw12345678');

      expect(s.isAdmin, isTrue);
      expect(s.farm, isNull);
    });

    testWidgets('farmer login still loads the farm', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'user';
      await s.login('demo@agri.test', 'pw12345678');
      expect(s.isAdmin, isFalse);
      expect(s.farm, isNotNull);
    });
  });

  group('routing', () {
    testWidgets('admin is routed to the console, not the farm shell', (
      tester,
    ) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      fakeApi.seedAdmin('boss@agri.test');

      await tester.pumpWidget(const AgriPlannerApp());
      await settle(tester, 400);
      s.pb = fakePb;
      await s.login('boss@agri.test', 'pw12345678');
      await settle(tester, 600);

      expect(find.byType(AdminConsoleScreen), findsOneWidget);
      expect(find.byType(HomeShell), findsNothing);
      expect(find.text('Admin Console'), findsWidgets);
    });

    testWidgets('farmer is routed to the farm shell', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'user';
      fakeApi.seedPig(_pig('P-1'));

      await tester.pumpWidget(const AgriPlannerApp());
      await settle(tester, 400);
      s.pb = fakePb;
      await s.login('demo@agri.test', 'pw12345678');
      await settle(tester, 600);

      expect(find.byType(HomeShell), findsOneWidget);
      expect(find.byType(AdminConsoleScreen), findsNothing);
    });
  });

  group('admin guard', () {
    testWidgets('createAdmin refuses a non-admin session', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'user';
      await s.login('demo@agri.test', 'pw12345678');

      expect(s.isAdmin, isFalse);
      var threw = false;
      try {
        await fakeApi.createAdmin(email: 'x@agri.test', password: 'pw12345678');
      } catch (_) {
        threw = true;
      }
      expect(
        threw,
        isTrue,
        reason: 'non-admins must not be able to create admins',
      );
      expect(fakeApi.admins, isEmpty);
    });

    testWidgets('admin session can create another admin', (tester) async {
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      await s.login('boss@agri.test', 'pw12345678');

      await fakeApi.createAdmin(
        email: 'second@agri.test',
        password: 'pw12345678',
      );
      expect(fakeApi.admins.length, 1);
      expect(fakeApi.admins.first.email, 'second@agri.test');
    });
  });

  group('admin console UI', () {
    /// The console is a long ListView; use a tall surface so every card is
    /// laid out and tappable without scroll physics in the way.
    void useTallViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(1000, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('lists admins and creates one through the form', (
      tester,
    ) async {
      useTallViewport(tester);
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      await s.login('boss@agri.test', 'pw12345678');
      fakeApi
        ..seedAdmin('first@agri.test')
        ..farmerCount = 3;

      await pumpScreen(tester, const AdminConsoleScreen());
      expect(find.text('first@agri.test'), findsOneWidget);
      // The count line uses plain plurals now (no "admin(s)" hedging), and is only
      // rendered once loading has succeeded.
      expect(find.textContaining('1 admins'), findsWidgets);
      expect(find.textContaining('3 hog farmers'), findsWidgets);

      // The register card sits below the fold in this ListView.
      final emailField = find.widgetWithText(TextField, 'Email');
      final passField = find.widgetWithText(
        TextField,
        'Password (min 8 chars)',
      );
      final createBtn = find.widgetWithText(FilledButton, 'Create admin');
      expect(emailField, findsOneWidget, reason: 'email field not built');
      expect(passField, findsOneWidget, reason: 'password field not built');
      expect(createBtn, findsOneWidget, reason: 'create button not built');

      await tester.enterText(emailField, 'second@agri.test');
      await tester.enterText(passField, 'pw12345678');
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await settle(tester, 500);

      expect(fakeApi.admins.length, 2);
      expect(find.text('second@agri.test'), findsOneWidget);
    });

    testWidgets('registered-accounts dashboard shows all accounts + counts', (
      tester,
    ) async {
      useTallViewport(tester);
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      await s.login('boss@agri.test', 'pw12345678');
      fakeApi.registeredAccounts.addAll([
        RegisteredAccount(
          id: 'u1',
          email: 'farmer@agri.test',
          name: 'Farmer One',
          role: 'user',
          created: '2026-12-01 00:00:00.000Z',
          farmName: 'Sunrise Farm',
          location: 'Escalante',
        ),
        RegisteredAccount(
          id: 'u2',
          email: 'admin@agri.test',
          role: 'admin',
          created: '2026-12-02 00:00:00.000Z',
        ),
      ]);

      await pumpScreen(tester, const AdminConsoleScreen());

      expect(find.text('Registered accounts dashboard'), findsOneWidget);
      expect(find.text('Total registered'), findsOneWidget);
      expect(find.text('Hog farmers'), findsWidgets);
      expect(find.text('Admins'), findsWidgets);
      expect(
        find.text('2 total registered · 1 hog farmers · 1 admins'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Farmer One · farmer@agri.test'),
        findsOneWidget,
      );
      expect(find.textContaining('admin@agri.test'), findsWidgets);
      expect(find.textContaining('Farm: Sunrise Farm'), findsOneWidget);
      expect(find.textContaining('Hog farmer'), findsWidgets);
      expect(find.textContaining('Admin'), findsWidgets);
    });

    testWidgets('rejects a short password before calling the server', (
      tester,
    ) async {
      useTallViewport(tester);
      await pumpApp(tester);
      final s = AppSession.instance;
      s.pb = fakePb;
      fakePb.nextAuthRole = 'admin';
      await s.login('boss@agri.test', 'pw12345678');

      await pumpScreen(tester, const AdminConsoleScreen());
      final emailField = find.widgetWithText(TextField, 'Email');
      final passField = find.widgetWithText(
        TextField,
        'Password (min 8 chars)',
      );
      final createBtn = find.widgetWithText(FilledButton, 'Create admin');
      await tester.enterText(emailField, 'short@agri.test');
      await tester.enterText(passField, 'short');
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await settle(tester, 400);

      expect(find.byType(SnackBar), findsOneWidget);
      expect(fakeApi.admins, isEmpty);
      expect(find.textContaining('at least 8 characters'), findsWidgets);
    });
  });
}

Pig _pig(String tag) => Pig(id: 'p1', tag: tag, initialWeight: 20);
