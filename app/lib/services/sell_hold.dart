/// Sell-now vs keep-growing decision helper.
///
/// Compares the value of selling a hog today versus feeding it to the
/// target (market) weight and selling at a projected price, after accounting
/// for the feed cost of the extra liveweight gained.
library;

class SellVsHoldDecision {
  final double? currentWeight;
  final double? adg;
  final int daysToTarget;
  final double? hogPricePerKg;
  final double? futurePricePerKg;
  final double feedCostPerKgGain;
  final double sellNowNet;
  final double holdNet;
  final double extraGainKg;
  final bool? recommendSellNow; // null when not enough data
  final String note;

  const SellVsHoldDecision({
    this.currentWeight,
    this.adg,
    required this.daysToTarget,
    this.hogPricePerKg,
    this.futurePricePerKg,
    required this.feedCostPerKgGain,
    required this.sellNowNet,
    required this.holdNet,
    required this.extraGainKg,
    this.recommendSellNow,
    required this.note,
  });
}

/// Compares selling now vs keeping until the target weight.
///
/// [futurePricePerKg] defaults to [hogPricePerKg] (stable price). When
/// insufficient data is available, [recommendSellNow] is null and [note]
/// explains why. [feedCostPerKgGain] is the cost of adding one kg of
/// liveweight (feed cost per kg × FCR), used to subtract the extra feeding
/// cost from the hold scenario.
SellVsHoldDecision recommendSellVsHold({
  required double? currentWeight,
  required double? adg,
  required int daysToTarget,
  required double? hogPricePerKg,
  double? futurePricePerKg,
  double feedCostPerKgGain = 4.5,
}) {
  if (currentWeight == null ||
      currentWeight <= 0 ||
      hogPricePerKg == null ||
      hogPricePerKg <= 0) {
    return SellVsHoldDecision(
      daysToTarget: daysToTarget,
      feedCostPerKgGain: feedCostPerKgGain,
      sellNowNet: 0,
      holdNet: 0,
      extraGainKg: 0,
      note:
          'Need a recorded weight, a growth trend and the current hog price '
          'to compare sell now vs keep.',
    );
  }

  final futurePrice = futurePricePerKg ?? hogPricePerKg;
  final measuredRate = (adg ?? 0) > 0 ? adg! : 0.0;

  // Without a measured gain rate every number below - extra gain, hold value,
  // and the verdict itself - would rest on a guessed growth curve. Decline
  // rather than manufacture a confident answer from an assumed 0.65 kg/day.
  if (measuredRate <= 0 || daysToTarget <= 0 || futurePrice <= 0) {
    return SellVsHoldDecision(
      currentWeight: currentWeight,
      adg: adg,
      daysToTarget: daysToTarget,
      hogPricePerKg: hogPricePerKg,
      futurePricePerKg: futurePrice,
      feedCostPerKgGain: feedCostPerKgGain,
      sellNowNet: 0,
      holdNet: 0,
      extraGainKg: 0,
      recommendSellNow: null,
      note: measuredRate <= 0
          ? 'Record at least two weights for this hog so its growth rate can '
                'be measured before comparing sell now vs keep.'
          : 'Hog is at/above its target, so there is nothing to gain by '
                'holding longer.',
    );
  }

  final extraGainKg = measuredRate * daysToTarget;
  final sellNowNet = currentWeight * hogPricePerKg;
  final holdGain = currentWeight + extraGainKg;
  final holdNet = (holdGain * futurePrice) - (feedCostPerKgGain * extraGainKg);

  final recommend = holdNet < sellNowNet;

  return SellVsHoldDecision(
    currentWeight: currentWeight,
    adg: adg,
    daysToTarget: daysToTarget,
    hogPricePerKg: hogPricePerKg,
    futurePricePerKg: futurePrice,
    feedCostPerKgGain: feedCostPerKgGain,
    sellNowNet: sellNowNet,
    holdNet: holdNet,
    extraGainKg: extraGainKg,
    recommendSellNow: recommend,
    note: recommend
        ? 'Selling now nets more than feeding to target at the projected '
              'price.'
        : 'Keeping until the target weight looks more profitable than '
              'selling today.',
  );
}
