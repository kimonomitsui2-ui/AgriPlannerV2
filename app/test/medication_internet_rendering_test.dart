// Purpose: Regression tests for renders verified internet package + listed + regular + SRP + source separately.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/livestock/pig_detail_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

void main() {
  testWidgets(
    'renders verified internet package + listed + regular + SRP + source separately',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fake = FakeApi();
      setUpApp(fake);

      final pig = Pig(
        id: 'internet-priced',
        tag: 'INTERNET-1',
        status: 'active',
        pigType: 'fattening',
        initialWeight: 50,
        targetWeight: 100,
      );
      fake.seedPig(pig);
      fake.seedGrowth(
        GrowthRecord(id: 'g', pigId: pig.id, date: DateTime.now(), weight: 50),
      );
      fake.medications.add(
        Medication(
          name: 'Ivermectin',
          indication: 'deworming',
          dosageMgPerKg: .3,
          costPerTreatment: 0,
          priceVerified: false,
          productMatchKey: 'ivermectin-1-percent',
          packagePrice: 397,
          regularPrice: 500,
          salePrice: 397,
          srp: 450,
          packagePriceVerified: true,
          soldOut: true,
          sourceConflict: true,
          priceType: 'sale',
          availability: 'Sold out; source also shows in stock + Add to cart',
          packageSize: '100mL',
          matching: 'Ivercare 100mL; Ivermectin1%; 10mg/mL; SC; 1mL/33kg; matching; matching printed check',
          matchingPrintedLabel: true,
          productMatch: true,
          priceSource: 'Viddavet Trading — Ivercare 100mL',
          priceSourceUrl: 'https://viddavet.com.ph/products/ivercare-100ml',
          priceObservedAt: DateTime.utc(2026, 12, 8),
          schedule: 'unknown',
        ),
      );

      await pumpScreen(tester, PigDetailScreen(pig: pig));

      expect(find.textContaining('Recommended medication'), findsOneWidget);
      expect(find.text('Package price'), findsOneWidget);
      expect(find.textContaining('₱397.00 100mL listed'), findsOneWidget);
      expect(find.text('Regular price'), findsOneWidget);
      expect(
        find.textContaining('₱500.00 100mL source-listed regular'),
        findsOneWidget,
      );
      expect(find.text('SRP'), findsOneWidget);
      expect(find.textContaining('₱450.00 source-listed SRP'), findsOneWidget);
      expect(
        find.textContaining('Viddavet Trading — Ivercare 100mL'),
        findsWidgets,
      );
      expect(find.textContaining('Dec 8, 2026'), findsWidgets);
      expect(
        find.textContaining('Ivercare 100mL; Ivermectin1%; 10mg/mL; SC'),
        findsNothing,
      );

      for (final removed in [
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
        'Matching',
        'Matching printed',
        'Matching printed label',
      ]) {
        expect(find.textContaining(removed), findsNothing, reason: removed);
      }

      expect(
        find.textContaining('Sold out; verified listed baseline retained'),
        findsNothing,
      );
      expect(
        find.textContaining('source also shows in stock + Add to cart'),
        findsNothing,
      );
      expect(
        find.textContaining('not claim currently purchasable'),
        findsNothing,
      );
      expect(
        find.textContaining('package price not per-pig per-treatment'),
        findsNothing,
      );
      expect(
        find.textContaining('local + currently purchasable separate'),
        findsNothing,
      );
      expect(find.textContaining('Sold out not purchasable'), findsNothing);
      expect(
        find.textContaining('no verified internet per-pig per-treatment price'),
        findsOneWidget,
      );
      expect(find.textContaining('Pig Technician confirm'), findsNothing);
    },
  );
}
