// Purpose: Regression tests for budget card still shows on the budget\.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/budget.dart';
import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/market_price.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/dashboard/dashboard_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

/// Regressions for two date/cost defects that made the Dashboard contradict
/// the rest of the app.
void main() {
  late FakeApi fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeApi();
    setUpApp(fake);
  });

  testWidgets(
    'budget card still shows on the budget\'s FINAL day, not just before it',
    (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      fake.seedPig(
        Pig(
          id: 'a',
          tag: 'PK-001',
          name: 'Pikoy',
          pigType: 'fattening',
          status: 'active',
          initialWeight: 5,
          targetWeight: 80,
        ),
      );
      fake.seedGrowth(
        GrowthRecord(id: 'g1', pigId: 'a', date: today, weight: 12),
      );
      fake.seedGrowth(
        GrowthRecord(id: 'g2', pigId: 'a', date: today, weight: 13),
      );
      fake.prices.add(
        MarketPrice(
          id: 'p1',
          date: today,
          pricePerKg: 150,
          source: 'Manual',
          isManual: true,
        ),
      );

      // Budget whose period ENDS today. endDate comes from a date picker, so it
      // is local midnight; comparing it to the current time (midday) made the
      // Dashboard drop the budget from 00:01 onwards on its last day.
      fake.budgets.add(
        Budget(
          id: 'b1',
          name: 'Today budget',
          startDate: today.subtract(const Duration(days: 6)),
          endDate: today,
          amount: 1000,
        ),
      );

      await pumpScreen(tester, const DashboardScreen());

      expect(
        find.text('No active budget. Add one under Finances.'),
        findsNothing,
        reason: 'a budget ending today is still running, not expired',
      );
      // The Budget status card sits near the bottom of a lazy ListView.
      await scrollToText(tester, 'Budget status');
      expect(find.text('Today budget'), findsOneWidget);
    },
  );

  testWidgets('monthly feed estimate says "no price yet" when uncosted', (
    tester,
  ) async {
    final today = DateTime.now();

    fake.seedPig(
      Pig(
        id: 'a',
        tag: 'PK-001',
        name: 'Pikoy',
        pigType: 'fattening',
        status: 'active',
        initialWeight: 20,
        targetWeight: 80,
      ),
    );
    fake.seedGrowth(
      GrowthRecord(id: 'g1', pigId: 'a', date: today, weight: 30),
    );
    fake.seedGrowth(
      GrowthRecord(id: 'g2', pigId: 'a', date: today, weight: 40),
    );
    fake.prices.add(
      MarketPrice(
        id: 'p1',
        date: today,
        pricePerKg: 150,
        source: 'Manual',
        isManual: true,
      ),
    );

    // A feed type exists but the farmer never entered a cost.
    fake.feeds.add(FeedType(id: 'f1', name: 'Grower', unit: 'kg'));

    await pumpScreen(tester, const DashboardScreen());

    await scrollToText(tester, 'no price yet');
    expect(
      find.text('no price yet'),
      findsOneWidget,
      reason: 'a missing price must not be rendered as a confident ₱0.00',
    );
  });
}
