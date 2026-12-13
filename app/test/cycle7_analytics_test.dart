// Purpose: Regression tests for Cycle 7: Analytics report — empty states when no data.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/analytics/analytics_screen.dart';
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

  testWidgets('Cycle 7: Analytics report — empty states when no data', (
    tester,
  ) async {
    await pumpScreen(tester, const AnalyticsScreen());

    expect(find.text('Analytics Report'), findsOneWidget);
    expect(find.text('Active hogs'), findsOneWidget);
    expect(find.text('Avg weight'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    // A herd with no measured gain rate must not present a confident
    // "0 kg/day" - that is indistinguishable from "measured as exactly zero".
    // It reads "not measured" instead, matching pig_detail's copy.
    expect(find.text('- not measured'), findsOneWidget);
    expect(find.text('0 kg/day'), findsNothing);
    expect(find.text('0%'), findsOneWidget);

    expect(find.text('No weight data yet'), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);

    await scrollToText(tester, 'Weight gain per week');
    expect(find.text('No gain data yet'), findsOneWidget);

    await scrollToText(tester, 'Feed in vs used · last 8 weeks');
    expect(find.text('No feed data yet'), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('Cycle 7: Analytics report — KPIs and charts with seeded data', (
    tester,
  ) async {
    final now = DateTime.now();
    final pigA = Pig(
      id: 'a',
      tag: 'A1',
      name: 'Alpha',
      pigType: 'fattening',
      status: 'active',
    );
    final pigB = Pig(
      id: 'b',
      tag: 'B1',
      name: 'Bravo',
      pigType: 'fattening',
      status: 'active',
    );
    final sold = Pig(
      id: 'c',
      tag: 'C1',
      name: 'Charlie',
      pigType: 'fattening',
      status: 'sold',
    );
    fake.seedPig(pigA);
    fake.seedPig(pigB);
    fake.seedPig(sold);

    fake.seedGrowth(
      GrowthRecord(
        id: 'g1',
        pigId: 'a',
        date: now.subtract(const Duration(days: 42)),
        weight: 20,
      ),
    );
    fake.seedGrowth(
      GrowthRecord(
        id: 'g2',
        pigId: 'a',
        date: now.subtract(const Duration(days: 7)),
        weight: 30,
      ),
    );
    fake.seedGrowth(
      GrowthRecord(
        id: 'g3',
        pigId: 'b',
        date: now.subtract(const Duration(days: 21)),
        weight: 25,
      ),
    );
    fake.seedGrowth(GrowthRecord(id: 'g4', pigId: 'b', date: now, weight: 40));

    final feed = FeedType(id: 'f1', name: 'Grower', unit: 'kg');
    fake.feeds.add(feed);

    await pumpScreen(tester, const AnalyticsScreen());

    expect(find.text('Analytics Report'), findsOneWidget);
    expect(find.text('Active hogs'), findsOneWidget);
    expect(find.text('Avg weight'), findsOneWidget);
    expect(find.text('Avg daily gain'), findsOneWidget);
    expect(find.text('Mortality'), findsOneWidget);

    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text('No weight data yet'), findsNothing);

    await scrollToText(tester, 'Weight gain per week');
    expect(find.byType(BarChart), findsWidgets);
    expect(find.text('No gain data yet'), findsNothing);

    await scrollToText(tester, 'Feed in vs used · last 8 weeks');
    expect(find.textContaining('8-week total'), findsNothing);
    expect(find.text('No feed data yet'), findsOneWidget);
  });

  testWidgets('Cycle 7: dashboard — Analytics Report card opens the screen', (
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
    await scrollToText(tester, 'Analytics Report');
    expect(find.text('40 kg'), findsOneWidget);
    final open = find.text('Open');
    expect(open, findsWidgets);
    await tester.ensureVisible(open.last);
    await tester.pump();
    await tester.tap(open.last, warnIfMissed: false);
    await settle(tester, 300);
    expect(find.widgetWithText(AppBar, 'Analytics Report'), findsOneWidget);
  });
}
