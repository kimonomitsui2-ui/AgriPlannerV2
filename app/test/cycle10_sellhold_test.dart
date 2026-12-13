// Purpose: Regression tests for Cycle 10: dashboard — sell now vs keep card with weight + price.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/market_price.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/dashboard/dashboard_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets(
    'Cycle 10: dashboard — sell now vs keep card with weight + price',
    (tester) async {
      fake.seedPig(
        Pig(
          id: 'a',
          tag: 'A1',
          name: 'Alpha',
          pigType: 'fattening',
          status: 'active',
          targetWeight: 100,
        ),
      );
      final now = DateTime.now();
      fake.seedGrowth(
        GrowthRecord(
          id: 'g1',
          pigId: 'a',
          date: now.subtract(const Duration(days: 30)),
          weight: 30,
        ),
      );
      fake.seedGrowth(
        GrowthRecord(id: 'g2', pigId: 'a', date: now, weight: 40),
      );
      fake.prices.add(
        MarketPrice(
          id: 'p1',
          date: now,
          pricePerKg: 150,
          source: 'Manual',
          isManual: true,
        ),
      );

      await pumpScreen(tester, const DashboardScreen());

      await scrollToText(tester, 'Sell now or keep growing?');
      expect(find.text('Sell now or keep growing?'), findsOneWidget);
      expect(find.textContaining('Sell now →'), findsOneWidget);
      expect(find.textContaining('At target in'), findsOneWidget);
      final chips = find.byType(Chip);
      expect(chips, findsWidgets);
    },
  );

  testWidgets('Cycle 10: dashboard — no sell vs keep card without price', (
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
    fake.seedGrowth(
      GrowthRecord(id: 'g1', pigId: 'a', date: DateTime.now(), weight: 40),
    );

    await pumpScreen(tester, const DashboardScreen());

    expect(find.text('Sell now or keep growing?'), findsNothing);
  });
}
