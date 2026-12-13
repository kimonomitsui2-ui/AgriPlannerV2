// Purpose: Regression tests for login hog logo is square and horizontally centred.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/app.dart';
import 'package:agri_planner/core/app_session.dart';
import 'package:agri_planner/screens/auth/login_screen.dart';
import 'package:agri_planner/services/api.dart';
import 'package:agri_planner/widgets/hog_icon.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fakeApi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fakeApi = FakeApi();
    final s = AppSession.instance;
    s.user = null;
    s.farm = null;
    s.loaded = false;
    s.serverUrl = '';
    Api.instance = fakeApi;
  });

  testWidgets('login hog logo is square and horizontally centred', (
    tester,
  ) async {
    await tester.pumpWidget(const AgriPlannerApp());
    await settle(tester, 800);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(HogIcon), findsOneWidget);

    // Measure the painted surface, not the HogIcon widget itself: HogIcon
    // deliberately returns an Align that fills the parent to loosen inherited
    // constraints, so its own box is full-width by design. The CustomPaint is
    // what actually receives the painter's geometry.
    final paintFinder = find.descendant(
      of: find.byType(HogIcon),
      matching: find.byType(CustomPaint),
    );
    expect(paintFinder, findsOneWidget);

    // 1. Geometry: the painter assumes a square box. If the Column's
    //    crossAxisAlignment: stretch leaks through, the mark is stretched flat.
    final size = tester.getSize(paintFinder);
    expect(
      size,
      const Size(64, 64),
      reason: 'HogIcon paint surface must be square, but got $size',
    );

    // 2. Centring: the logo lives inside a Column with
    //    crossAxisAlignment: stretch, which pins crossAxisOffset to 0.
    //    Compare against the actual form card rather than a magic number.
    final cardRect = tester.getRect(
      find.descendant(
        of: find.byType(LoginScreen),
        matching: find.byType(Form),
      ),
    );
    final logoRect = tester.getRect(paintFinder);

    expect(
      (logoRect.center.dx - cardRect.center.dx).abs(),
      lessThan(0.5),
      reason:
          'HogIcon must be horizontally centred in the card.\n'
          '  logo centre dx = ${logoRect.center.dx}\n'
          '  card  centre dx = ${cardRect.center.dx}',
    );
  });
}
