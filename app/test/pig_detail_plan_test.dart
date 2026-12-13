// Purpose: Regression tests for hog feed plan stays visible on accounts with no feed types; priced budget stays unknown.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';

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
    'hog feed plan stays visible on accounts with no feed types; priced budget stays unknown',
    (tester) async {
      final pig = Pig(
        id: 'a',
        tag: 'PK-001',
        name: 'Other Farm Hog',
        pigType: 'fattening',
        status: 'active',
        targetWeight: 100,
      );
      fake.seedPig(pig);
      fake.seedGrowth(
        GrowthRecord(
          id: 'g1',
          pigId: 'a',
          date: DateTime(2026, 1, 1),
          weight: 50,
        ),
      );
      fake.seedGrowth(
        GrowthRecord(
          id: 'g2',
          pigId: 'a',
          date: DateTime(2026, 1, 2),
          weight: 50.5,
        ),
      );
      // Deliberately no fake.feeds entries: a different account/farm need not
      // inherit the seeded demo account's feed-cost catalogue.

      await pumpScreen(tester, PigDetailScreen(pig: pig));

      await scrollToText(tester, 'Feed plan to target');
      expect(find.text('Feed plan to target'), findsOneWidget);

      await scrollToText(tester, 'Feed needed');
      expect(find.text('Feed needed'), findsOneWidget);
      expect(find.text('Monthly feed'), findsOneWidget);
      expect(find.text('Medication'), findsOneWidget);
      expect(find.text('Medication price'), findsOneWidget);
      expect(find.textContaining('Package price'), findsWidgets);
      expect(find.textContaining('Medication price source'), findsWidgets);
      expect(find.textContaining('monthly total unknown'), findsWidgets);

      await scrollToText(tester, 'No feed type added');
      expect(find.textContaining('No feed type added'), findsOneWidget);

      await scrollToText(tester, 'feed price not set');
      expect(find.textContaining('feed price not set'), findsWidgets);
      // Never render unknown feed cost as a confident zero-priced budget.
      expect(find.textContaining('₱0.00 feed'), findsNothing);
    },
  );

  testWidgets(
    'per-hog insights are collapsed dropdown; expands same insights',
    (tester) async {
      final pig = Pig(
        id: 'insights',
        tag: 'PK-INSIGHTS',
        name: 'Insights Hog',
        pigType: 'fattening',
        status: 'active',
        targetWeight: 100,
      );
      fake.seedPig(pig);
      fake.seedGrowth(
        GrowthRecord(
          id: 'insights-g1',
          pigId: pig.id,
          date: DateTime(2026, 1, 1),
          weight: 50,
        ),
      );

      await pumpScreen(tester, PigDetailScreen(pig: pig));
      await tester.ensureVisible(find.text('Insights'));
      await tester.pumpAndSettle();

      expect(find.text('Insights'), findsOneWidget);
      expect(find.textContaining('Weight check'), findsNothing);

      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Weight check'), findsOneWidget);
    },
  );

  testWidgets(
    'new hog with initial weight gets estimated shared-feed plan without growth history',
    (tester) async {
      final pig = Pig(
        id: 'new-hog',
        tag: 'NEW-1',
        name: 'New Account Hog',
        pigType: 'fattening',
        status: 'active',
        initialWeight: 50,
        targetWeight: 100,
      );
      fake.seedPig(pig);
      fake.feeds.add(
        FeedType(
          id: 'shared-grower',
          name: 'Shared Grower',
          unit: 'kg',
          unitCost: 38,
          source: 'Verified shared internet',
          shared: true,
          verified: true,
        ),
      );

      await pumpScreen(tester, PigDetailScreen(pig: pig));

      expect(find.text('Market forecast'), findsOneWidget);
      expect(find.text('Feed plan to target'), findsOneWidget);
      expect(find.text('Feed needed'), findsOneWidget);
      expect(find.text('Medication'), findsOneWidget);
      expect(find.textContaining('Estimated feed plan'), findsOneWidget);
      expect(find.textContaining('Shared Grower'), findsWidgets);
      expect(find.textContaining('not yet measured'), findsOneWidget);
      expect(find.textContaining('Add a second weight'), findsOneWidget);
    },
  );

  testWidgets(
    'stale weigh-in corrects Days left, Feed needed, monthly + prorated costs from today',
    (tester) async {
      final today = DateTime.now();
      final lastWeighIn = today.subtract(const Duration(days: 30));
      final earlier = lastWeighIn.subtract(const Duration(days: 1));
      final pig = Pig(
        id: 'stale-hog',
        tag: 'STALE-1',
        status: 'active',
        breed: 'Duroc',
        sex: 'male',
        targetWeight: 100,
      );
      fake.seedPig(pig);
      fake.seedGrowth(
        GrowthRecord(id: 'old0', pigId: pig.id, date: earlier, weight: 49.5),
      );
      fake.seedGrowth(
        GrowthRecord(id: 'old1', pigId: pig.id, date: lastWeighIn, weight: 50),
      );

      await pumpScreen(tester, PigDetailScreen(pig: pig));

      // measured .5 kg/day; 30 days elapsed since last snapshot; current
      // estimated 65 kg; remaining 35 kg; remaining days 70.
      // feed = 70 * kDefaultFeedKgPerPigPerDay (2.2) = 154 kg.
      expect(find.textContaining('154 kg'), findsOneWidget);
      expect(find.textContaining('66 kg/month'), findsOneWidget);
      expect(find.text('70 days'), findsOneWidget);
      expect(find.textContaining('70 days'), findsOneWidget);
      expect(find.text('Medication price'), findsOneWidget);
      expect(find.textContaining('total unknown'), findsWidgets);
    },
  );

  testWidgets('new hog without any weight shows exactly what is needed', (
    tester,
  ) async {
    final pig = Pig(
      id: 'blank-hog',
      tag: 'NEW-2',
      status: 'active',
      targetWeight: 100,
    );
    fake.seedPig(pig);

    await pumpScreen(tester, PigDetailScreen(pig: pig));

    expect(find.text('Market forecast'), findsOneWidget);
    expect(find.text('Feed plan to target'), findsOneWidget);
    expect(find.textContaining('No plan yet'), findsOneWidget);
    expect(find.textContaining('add an initial hog weight'), findsOneWidget);
    expect(find.text('Add weight'), findsOneWidget);
  });
}
