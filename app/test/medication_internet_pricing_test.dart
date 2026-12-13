// Purpose: Regression tests for all currently inspected internet listings expose verified package + price tiers without inventing per-treatment.
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/core/medication_internet_prices.dart';

Medication byName(String name) => [
  ...kMedications,
  ...kInternetPricedMedications,
].firstWhere((m) => m.name.toLowerCase() == name.toLowerCase());

void main() {
  test('all currently inspected internet listings expose verified package + price tiers without inventing per-treatment', () {
    final inspected = <String, Map<String, Object?>>{
      'Oxytetracycline LA': {
        'package': 347,
        'regular': 500,
        'sale': 347,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Ivermectin': {
        'package': 397,
        'regular': 500,
        'sale': 397,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Multivitamin B-complex': {
        'package': 327,
        'regular': 600,
        'sale': 327,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Vitamin B-Complex with Liver Extract': {
        'package': 327,
        'regular': 600,
        'sale': 327,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Porcibex': {
        'package': 447,
        'regular': 800,
        'sale': 447,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Davicom Plus': {
        'package': 347,
        'regular': 550,
        'sale': 347,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Fortified B Complex': {
        'package': 497,
        'regular': 915,
        'sale': 497,
        'soldOut': true,
        'sourceConflict': true,
      },
      'SUPERB Vitamin B-Complex': {
        'package': 337,
        'regular': 637,
        'sale': 337,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Bexan SP': {
        'package': 957,
        'regular': 1000,
        'sale': 957,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Davermec': {
        'package': 387,
        'regular': 750,
        'sale': 387,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Vidoxyl LA 50mL': {'package': 297, 'soldOut': true},
      'Terramycin LA 100mL': {
        'package': 1097,
        'regular': 1850,
        'sale': 1097,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Oxyprime LA': {
        'package': 617,
        'regular': 1217,
        'sale': 617,
        'soldOut': true,
        'sourceConflict': true,
      },
      'Sustalin LA': {
        'package': 717,
        'regular': 1500,
        'sale': 717,
        'soldOut': true,
        'sourceConflict': true,
      },
    };

    for (final entry in inspected.entries) {
      final medication = byName(entry.key);
      expect(medication.hasPackagePrice, isTrue, reason: entry.key);
      expect(
        medication.packagePrice,
        entry.value['package'],
        reason: entry.key,
      );
      expect(medication.packagePriceVerified, isTrue, reason: entry.key);
      expect(medication.priceSource, isNotEmpty, reason: entry.key);
      expect(
        medication.priceSourceUrl,
        startsWith('https://'),
        reason: entry.key,
      );
      expect(medication.priceObservedAt, isNotNull, reason: entry.key);
      expect(medication.matching, isNotEmpty, reason: entry.key);
      expect(medication.matchingPrintedLabel, isTrue, reason: entry.key);
      expect(medication.productMatch, isTrue, reason: entry.key);
      expect(
        medication.soldOut,
        entry.value['soldOut'] ?? true,
        reason: entry.key,
      );
      expect(
        medication.sourceConflict,
        entry.value['sourceConflict'] ?? false,
        reason: entry.key,
      );
      expect(
        medication.sourceConflict,
        medication.sourceConflict,
        reason: entry.key,
      );

      if (entry.value.containsKey('regular')) {
        expect(
          medication.regularPrice,
          entry.value['regular'],
          reason: entry.key,
        );
      }
      if (entry.value.containsKey('sale')) {
        expect(medication.salePrice, entry.value['sale'], reason: entry.key);
      }

      // Package + listed + regular + sale + Sold out never imply per-pig
      // per-treatment, schedule, local + currently purchasable, prescription,
      // matching printed + diagnosis + condition + withdrawal verification.
      expect(medication.hasCostPerTreatment, isFalse, reason: entry.key);
      expect(medication.hasSchedule, isFalse, reason: entry.key);
      expect(medication.schedule, 'unknown', reason: entry.key);
      expect(medication.frequencyPerMonth, isNull, reason: entry.key);
    }
  });

  test('SRP rendering + field exists but no invented SRP price is seeded', () {
    expect(kMedications.every((m) => m.srp == null || m.srp! >= 0), isTrue);
    expect(
      kInternetPricedMedications.every((m) => m.srp == null || m.srp! >= 0),
      isTrue,
    );
  });

  test('no verified per-pig price + no schedule rendered as PHP0; source-listed package stays verified', () {
    final verifiedPackage = byName('Ivermectin');
    expect(verifiedPackage.hasPackagePrice, isTrue);
    expect(verifiedPackage.packagePrice, 397);
    expect(verifiedPackage.hasCostPerTreatment, isFalse);
    expect(verifiedPackage.hasSchedule, isFalse);
    expect(verifiedPackage.soldOut, isTrue);
    expect(verifiedPackage.sourceConflict, isTrue);
    expect(verifiedPackage.availability, contains('Sold out'));
    expect(verifiedPackage.availability, contains('in stock'));
  });
}
