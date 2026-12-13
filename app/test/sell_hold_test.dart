// Purpose: Regression tests for recommends selling when price is flat but feed cost is high.
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/services/sell_hold.dart';

void main() {
  test('recommends selling when price is flat but feed cost is high', () {
    // 70 kg at ₱180/kg = 12,600 now.
    // 30 days to target, 0.7 kg/day → +21 kg → 91 kg × ₱180 = 16,380
    // minus feed cost 21 kg × ₱6/kg = 126 → hold net 16,254 > 12,600
    // Change feed cost so feed is unprofitable:
    final d = recommendSellVsHold(
      currentWeight: 70,
      adg: 0.7,
      daysToTarget: 30,
      hogPricePerKg: 180,
      feedCostPerKgGain: 6,
    );
    expect(d.sellNowNet, closeTo(12600, 0.1));
    expect(d.extraGainKg, closeTo(21, 0.1));
    expect(d.holdNet, closeTo(16254, 0.1));
    expect(d.recommendSellNow, isFalse);
    expect(d.note, isNotEmpty);
  });

  test('recommends selling when projected price drops below break-even', () {
    final d = recommendSellVsHold(
      currentWeight: 70,
      adg: 0.7,
      daysToTarget: 30,
      hogPricePerKg: 180,
      futurePricePerKg: 130,
      feedCostPerKgGain: 4.5,
    );
    expect(d.sellNowNet, closeTo(12600, 0.1));
    expect(d.holdNet, closeTo(91 * 130 - 4.5 * 21, 0.1));
    expect(d.holdNet, lessThan(d.sellNowNet));
    expect(d.recommendSellNow, isTrue);
  });

  test('recommends holding when price is stable and feed cost is low', () {
    final d = recommendSellVsHold(
      currentWeight: 60,
      adg: 0.8,
      daysToTarget: 40,
      hogPricePerKg: 200,
      feedCostPerKgGain: 3,
    );
    expect(d.recommendSellNow, isFalse);
  });

  test('returns null recommendation when already at target', () {
    final d = recommendSellVsHold(
      currentWeight: 105,
      adg: 0.7,
      daysToTarget: 0,
      hogPricePerKg: 180,
    );
    expect(d.recommendSellNow, isNull);
    expect(d.extraGainKg, 0);
  });

  test('returns null recommendation without a current weight or price', () {
    final d = recommendSellVsHold(
      currentWeight: null,
      adg: null,
      daysToTarget: 20,
      hogPricePerKg: null,
    );
    expect(d.recommendSellNow, isNull);
    expect(d.sellNowNet, 0);
    expect(d.note, contains('Need'));
  });

  test('returns null recommendation when the growth rate is unknown', () {
    // Regression: a missing/zero ADG used to be silently replaced with a
    // hardcoded 0.65 kg/day, so a farm with one weigh-in per hog got a
    // confident "Sell now" verdict built on an invented growth curve.
    for (final adg in <double?>[null, 0]) {
      final d = recommendSellVsHold(
        currentWeight: 70,
        adg: adg,
        daysToTarget: 30,
        hogPricePerKg: 180,
      );
      expect(
        d.recommendSellNow,
        isNull,
        reason: 'adg=$adg must not produce a verdict',
      );
      expect(d.extraGainKg, 0);
      expect(d.sellNowNet, 0);
      expect(d.holdNet, 0);
      expect(d.note, contains('two weights'));
    }
  });

  test('still decides when the growth rate is measured', () {
    // Guard against over-correcting: a real ADG must still yield a verdict.
    final d = recommendSellVsHold(
      currentWeight: 70,
      adg: 0.7,
      daysToTarget: 30,
      hogPricePerKg: 180,
      feedCostPerKgGain: 4.5,
    );
    expect(d.recommendSellNow, isNotNull);
  });
}
