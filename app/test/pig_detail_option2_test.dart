// Purpose: Regression tests for Feed plan Option 2 renders verified prices + projection modes without removed fields.
import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    'Feed plan Option 2 renders verified prices + projection modes without removed fields',
    (tester) async {
      final pig = Pig(
        id: 'option2',
        tag: 'OPTION2',
        status: 'active',
        pigType: 'fattening',
        targetWeight: 100,
      );
      fake.seedPig(pig);
      final today = DateTime.now();
      fake.seedGrowth(
        GrowthRecord(id: 'g1', pigId: pig.id, date: today, weight: 50),
      );
      fake.seedGrowth(
        GrowthRecord(
          id: 'g2',
          pigId: pig.id,
          date: today.add(const Duration(days: 1)),
          weight: 50.5,
        ),
      );
      fake.feeds.add(
        FeedType(id: 'feed', name: 'Grower', unitCost: 30, source: 'Verified'),
      );
      fake.medications.add(
        Medication(
          name: 'Verified medication',
          indication: 'deworming',
          dosageMgPerKg: 0,
          costPerTreatment: 4,
          priceVerified: true,
          schedule: 'unknown',
          matching:
              'Verified matching detail not rendered as a Feed-plan field',
          matchingPrintedLabel: true,
          productMatch: true,
          prescriptionRequired: true,
          withdrawalPeriod: 'verified but not rendered in Feed plan',
          packagePrice: 400,
          regularPrice: 450,
          salePrice: 397,
          srp: 420,
          packagePriceVerified: true,
          soldOut: true,
          sourceConflict: true,
          priceType: 'sale',
          packageSize: '100mL',
          priceSource: 'Verified internet source',
          priceSourceUrl: 'https://example.com/verified',
          priceObservedAt: today,
        ),
      );

      await pumpScreen(tester, PigDetailScreen(pig: pig));
      await tester.ensureVisible(find.text('Insights'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();
      await scrollToText(tester, 'Feed plan to target');

      for (final label in [
        'Recommended medication',
        'Medication',
        'Medication price',
        'Package price',
        'Regular price',
        'Source',
        'price',
        'Feed',
        'Overhead',
        'Feed needed',
        'Monthly feed',
        'Est. budget',
        'Monthly projection',
        'Days left',
        'Projected market',
        'Condition',
        'Recommendation reason',
      ]) {
        expect(find.textContaining(label), findsWidgets, reason: label);
      }
      for (final removed in [
        'Medication schedule',
        'Frequency per month',
        'Vet / Pig Technician check',
        'Matching',
        'Matching printed',
        'Matching printed label',
        'Prescription + contraindications',
        'Diagnosis + condition',
        'Withdrawal',
        'Monthly medication',
        'Actual recorded medication this month',
        'Actual recorded by scope',
        'Sale price',
        'Sold out',
        'Availability',
        'Price type',
        'Scope',
        'Source conflict',
        'Medication price source URL',
        'Medication source URL',
        'Price scope',
        'Recorded cost scope',
      ]) {
        expect(find.textContaining(removed), findsNothing, reason: removed);
      }

      expect(
        find.textContaining(
          'Monthly projection (price-only; schedule not verified)',
        ),
        findsWidgets,
      );
      expect(
        find.textContaining('Monthly projection (schedule verified)'),
        findsNothing,
      );
      expect(find.textContaining('schedule not verified'), findsWidgets);
      expect(find.textContaining('Est. budget'), findsWidgets);
      expect(find.textContaining('no schedule required'), findsWidgets);
    },
  );

  testWidgets('unknown feed + medication prices are not rendered as PHP0', (
    tester,
  ) async {
    final pig = Pig(
      id: 'unknown-option2',
      tag: 'UNKNOWN',
      status: 'active',
      pigType: 'fattening',
      targetWeight: 100,
      initialWeight: 50,
    );
    fake.seedPig(pig);

    await pumpScreen(tester, PigDetailScreen(pig: pig));
    await scrollToText(tester, 'Feed plan to target');

    expect(find.textContaining('total unknown'), findsWidgets);
    expect(find.textContaining('monthly total unknown'), findsWidgets);
    expect(find.textContaining('PHP0'), findsNothing);
    expect(find.textContaining('₱0.00'), findsNothing);
  });
}
