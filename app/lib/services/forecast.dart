import '../core/breed_growth.dart';
import '../core/constants.dart';
import '../models/budget.dart';
import '../models/breeding_event.dart';
import '../models/expense.dart';
import '../models/feed_type.dart';
import '../models/growth_record.dart';
import '../models/pig.dart';

extension _DateOnly on DateTime {
  DateTime toDateOnly() => DateTime(year, month, day);
}

DateTime _utcDateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

int calendarDaysBetween(DateTime start, DateTime end) =>
    _utcDateOnly(end).difference(_utcDateOnly(start)).inDays;

int calendarDaysUntil(DateTime? target, DateTime now) {
  if (target == null) return 0;
  final diff = calendarDaysBetween(now, target);
  return diff < 0 ? 0 : diff;
}

DateTime addCalendarDays(DateTime date, int days) => DateTime(
  date.year,
  date.month,
  date.day + days,
  date.hour,
  date.minute,
  date.second,
  date.millisecond,
  date.microsecond,
);

/// Average daily gain (kg/day), measured as the first-to-last weight change
/// divided by the days between them.
///
/// Not a regression: intermediate weigh-ins do not influence the result, so a
/// single dip or spike between the two endpoints is invisible.
double computeAdg(List<GrowthRecord> growth) {
  if (growth.length < 2) return 0;
  final sorted = List<GrowthRecord>.of(growth)
    ..sort((a, b) => a.date.compareTo(b.date));
  final first = sorted.first;
  final last = sorted.last;
  final days = calendarDaysBetween(first.date, last.date);
  if (days <= 0) return 0;
  return (last.weight - first.weight) / days;
}

class MarketForecast {
  /// Total days from last weigh-in to target; **not** `Days left` from today.
  final int daysToTarget;
  final DateTime? projectedDate;
  final double adg;
  final bool fromGrowth; // measured individual ADG; false means estimated
  final double lastWeight;
  final double targetWeight;
  final DateTime? lastWeighInDate;
  final String adgSource; // measured | breed_sex | breed | estimated
  final String projectionSourceName;
  final String projectionSourceUrl;
  final String projectionCondition;
  final String projectionSex;
  final String projectionBreed;
  final BreedGrowthProfile? breedProfile;

  MarketForecast({
    required this.daysToTarget,
    this.projectedDate,
    required this.adg,
    required this.fromGrowth,
    required this.lastWeight,
    required this.targetWeight,
    this.lastWeighInDate,
    this.adgSource = 'estimated',
    this.projectionSourceName = '',
    this.projectionSourceUrl = '',
    this.projectionCondition = 'backyard',
    this.projectionSex = 'female',
    this.projectionBreed = '',
    this.breedProfile,
  });

  /// Remaining calendar days **from today**, distinct from [daysToTarget].
  int daysLeftFrom(DateTime now) =>
      projectedDate == null ? 0 : calendarDaysUntil(projectedDate, now);
}

/// Projects the date a growing pig will reach its target (market) weight.
///
/// Uses recorded weights when available, otherwise falls back to a standard
/// daily gain estimate.
///
/// The projection is anchored on the **last weigh-in date**, not on today. A
/// hog weighed three weeks ago has been growing for those three weeks, and
/// anchoring on today would silently discard that elapsed time — pushing the
/// market date further out the longer a hog goes unweighed.
///
/// With no recorded weights there is no anchor and no measured gain, so
/// [MarketForecast.projectedDate] is left null rather than reporting a date
/// derived from an assumed 0 kg.
MarketForecast forecastMarketDate({
  required double targetWeight,
  required List<GrowthRecord> growth,
  double defaultAdg = kDefaultDailyGainKg,
  String breed = '',
  String sex = 'female',
  String pigType = 'fattening',
  String condition = 'backyard',
  DateTime? now,
}) {
  final sorted = List<GrowthRecord>.of(growth)
    ..sort((a, b) => a.date.compareTo(b.date));

  double adg = 0;
  double lastWeight = 0;
  bool fromGrowth = false;
  String adgSource = 'estimated';
  BreedGrowthProfile? breedProfile;

  if (sorted.isNotEmpty) {
    lastWeight = sorted.last.weight;
    adg = computeAdg(sorted);
  }
  if (adg > 0) {
    fromGrowth = true;
    adgSource = 'measured';
  } else {
    breedProfile = findBreedGrowthProfile(
      breed: breed,
      sex: sex,
      pigType: pigType,
      condition: condition,
    );
    // Never let source-conflict / source-only / Native/Crossbred entries
    // silently change a numeric projection. Exact conditions must match.
    if (breedProfile != null && breedProfile.verified == 'source_conflict') {
      breedProfile = null;
    }
    if (normalizeBreed(breed) == 'native/crossbred' ||
        normalizeBreed(breed) == 'native') {
      breedProfile = null; // pure Native vs. cross + matching target unknown
    }
    final breedAdg = breedProfile?.fallbackAdgKgPerDay;
    if (breedAdg != null && breedAdg > 0) {
      adg = breedAdg;
      adgSource = breedProfile!.sex == 'combined'
          ? 'breed'
          : breedProfile.sex == sex
          ? 'breed_sex'
          : 'breed';
    } else {
      adg = defaultAdg;
      adgSource = 'estimated';
    }
  }

  // `adg` is positive from measured, verified breed, or explicitly estimated
  // sources. Guard malformed/NaN input rather than producing negative days.
  final safeAdg = adg.isFinite && adg > 0 ? adg : defaultAdg;
  final remaining = targetWeight.isFinite ? targetWeight - lastWeight : 0;
  final days = remaining <= 0
      ? 0
      : remaining.isFinite
      ? (remaining / safeAdg).ceil()
      : 0;

  // Only `fromGrowth` means measured ADG. Verified breed fallback and generic
  // `.65` are explicitly estimated. Projection date remains tied to last
  // weigh-in + totalDays; render `Days left` as `projectedDate - today`.
  final DateTime? projected = fromGrowth && sorted.isNotEmpty
      ? addCalendarDays(sorted.last.date, days)
      : null;

  return MarketForecast(
    daysToTarget: days,
    projectedDate: projected,
    adg: safeAdg,
    fromGrowth: fromGrowth,
    lastWeight: lastWeight,
    targetWeight: targetWeight,
    lastWeighInDate: sorted.isEmpty ? null : sorted.last.date,
    adgSource: adgSource,
    projectionSourceName: fromGrowth
        ? 'measured individual history'
        : breedProfile?.sourceName ?? '',
    projectionSourceUrl: fromGrowth ? '' : breedProfile?.sourceUrl ?? '',
    projectionCondition: condition,
    projectionSex: sex,
    projectionBreed: breed,
    breedProfile: breedProfile,
  );
}

class FeedForecast {
  final double dailyFeedKg;
  final int activePigs;
  final double avgRemainingDays;
  final double neededKg;
  final double feedCost;
  final double monthlyCost;
  final bool usingEstimate;

  /// False when no feed type has a recorded unit cost. The cost fields are then
  /// genuinely unknown and the UI should say so rather than print ₱0.00.
  final bool hasFeedCost;

  FeedForecast({
    required this.dailyFeedKg,
    required this.activePigs,
    required this.avgRemainingDays,
    required this.neededKg,
    required this.feedCost,
    required this.monthlyCost,
    required this.usingEstimate,
    this.hasFeedCost = true,
  });
}

/// Estimates daily feed consumption across the active fattening herd.
///
/// The inventory (stock movements) has been removed, so consumption is now
/// always the per-pig estimate × pig count rather than measured out-movements.
FeedForecast forecastFeed({
  required List<FeedType> feeds,
  required List<Pig> fatteningPigs,
  Map<String, List<GrowthRecord>> growthByPig = const {},
  double estimateKgPerPigPerDay = kDefaultFeedKgPerPigPerDay,
}) {
  final active = fatteningPigs
      .where((p) => p.status == 'active' || p.status == 'sick')
      .toList();

  // No movement data → always use the estimate.
  final dailyFeedKg = active.length * estimateKgPerPigPerDay;

  // average remaining growing days across active fattening pigs
  double sumRemainingDays = 0;
  int counted = 0;
  for (final p in active) {
    final target = p.targetWeight ?? kDefaultMarketWeightKg;
    final recs = List<GrowthRecord>.of(growthByPig[p.id] ?? const [])
      ..sort((a, b) => a.date.compareTo(b.date));
    // Current weight = latest weigh-in, else the weight it arrived at.
    final currentWeight = recs.isNotEmpty ? recs.last.weight : p.initialWeight;
    if (currentWeight == null) continue;
    // Prefer this hog's measured gain rate over the farm-wide default.
    final measured = computeAdg(recs);
    final gain = measured > 0 ? measured : kDefaultDailyGainKg;
    counted++;
    final remaining = target - currentWeight;
    sumRemainingDays += remaining <= 0 ? 0.0 : remaining / gain;
  }
  final avgRemainingDays = counted == 0 ? 0.0 : sumRemainingDays / counted;

  final neededKg = dailyFeedKg * avgRemainingDays;
  // Average only over feeds that HAVE a recorded cost.
  final costed = feeds.where((f) => f.costPerKg > 0).toList();
  final avgCostPerKg = costed.isEmpty
      ? 0
      : costed.map((f) => f.costPerKg).reduce((a, b) => a + b) / costed.length;
  final feedCost = neededKg * avgCostPerKg;
  final monthlyCost = dailyFeedKg * 30 * avgCostPerKg;

  return FeedForecast(
    dailyFeedKg: dailyFeedKg,
    activePigs: active.length,
    avgRemainingDays: avgRemainingDays,
    neededKg: neededKg,
    feedCost: feedCost,
    monthlyCost: monthlyCost,
    usingEstimate: true,
    hasFeedCost: avgCostPerKg > 0,
  );
}

/// Cheapest verified/recorded feeds across farm + shared catalogue, ordered
/// by real cost per kg. No B-MEG / brand / source restriction; no invented
/// products or prices. Ties are deterministic, not a preference for any brand.
List<FeedType> pickBestCheapFeeds(List<FeedType> feeds, {int limit = 3}) {
  if (limit <= 0) return <FeedType>[];
  final priced = feeds.where(_hasRecordedFeedPrice).toList();
  priced.sort((a, b) {
    final byCost = a.costPerKg.compareTo(b.costPerKg);
    if (byCost != 0) return byCost;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return priced.take(limit).toList();
}

/// Picks the cheapest feed (lowest cost per kg) from the catalog.
/// Returns null when no feed has a recorded price.
FeedType? pickBestCheapFeed(List<FeedType> feeds) {
  final picked = pickBestCheapFeeds(feeds, limit: 1);
  return picked.isEmpty ? null : picked.first;
}

/// `FeedType.unitCost` is nullable precisely to distinguish unknown from an
/// explicitly recorded PHP0 price. Unit conversion still needs positive
/// `unitWeightKg` for sacks/bags; `0` cost itself is not filtered out.
bool _hasRecordedFeedPrice(FeedType f) {
  final cost = f.unitCost;
  if (cost == null || cost < 0 || !cost.isFinite) return false;
  if (f.unit == 'kg') return true;
  final perUnit = f.unitWeightKg;
  return perUnit != null && perUnit.isFinite && perUnit > 0;
}

/// A per-pig feed plan: how much feed is needed to reach target weight, what
/// medication to use, and the total budget.
class PigFeedPlan {
  final int daysToTarget;
  final double feedNeededKg;
  final double feedCost;
  final double medicationCost;
  final double totalBudget;
  final Medication medication;
  final double currentWeight;
  final String feedName;
  final double feedCostPerKg;
  final bool hasFeedPrice;
  final bool hasMedicationPrice;
  final double dailyFeedKg;
  final double monthlyFeedKg;
  final double monthlyFeedCost;
  final double monthlyBudget;
  final double monthlyMedicationCost;
  final double monthlyOverhead;

  /// Verified-price fallback when schedule isn't verified. `daysToTarget <= 0`
  /// means no remaining medication; otherwise one-time-to-target cost is prorated.
  final double priceOnlyMonthlyMedicationCost;

  /// Price-only monthly estimate; schedule isn't claimed. Feed + medication +
  /// overhead; no `PHP0`, matching, prescription, withdrawal, diagnosis, or source invented.
  final double priceOnlyMonthlyBudget;
  final bool hasMonthlySchedule;
  final String medicationSchedule;
  final String feedSource;
  final String feedSourceUrl;
  final DateTime? feedObservedAt;

  PigFeedPlan({
    required this.daysToTarget,
    required this.feedNeededKg,
    required this.feedCost,
    required this.medicationCost,
    required this.totalBudget,
    required this.medication,
    required this.currentWeight,
    required this.feedName,
    required this.feedCostPerKg,
    required this.hasFeedPrice,
    required this.hasMedicationPrice,
    required this.dailyFeedKg,
    required this.monthlyFeedKg,
    required this.monthlyFeedCost,
    required this.monthlyBudget,
    required this.monthlyMedicationCost,
    required this.monthlyOverhead,
    required this.priceOnlyMonthlyMedicationCost,
    required this.priceOnlyMonthlyBudget,
    required this.hasMonthlySchedule,
    required this.medicationSchedule,
    this.feedSource = '',
    this.feedSourceUrl = '',
    this.feedObservedAt,
  });

  double get monthsToTarget => daysToTarget / 30.0;

  /// Whether medication schedule itself is known, independently of whether
  /// enough price + time + frequency information exists for a monthly total.
  bool get hasSchedule =>
      medicationSchedule.trim().isNotEmpty &&
      medicationSchedule.trim().toLowerCase() != 'unknown' &&
      medicationSchedule.trim().toLowerCase() != 'not_applicable';

  /// `Monthly projection` can still show a known zero medication portion when
  /// a verified one-time-to-target medication is no longer needed at target.
  bool get canProjectMonthly =>
      hasMonthlySchedule ||
      (daysToTarget == 0 &&
          medicationSchedule == 'one_time_to_target' &&
          hasSchedule);
}

/// Plans feed + medication + budget for a single pig to reach its target
/// weight.
///
/// [daysToTarget] comes from [forecastMarketDate]. [dailyFeedKg] is the
/// per-pig daily consumption (estimate since inventory was removed).
/// [medication] is chosen from the catalog based on the pig's type/stage.
PigFeedPlan planPigFeed({
  required double currentWeight,
  required double targetWeight,
  required double adg, // kg/day; 0 when unmeasured
  required double dailyFeedKgPerPig,
  required FeedType feed,
  required Medication medication,
  required double overheadPerPig,
}) {
  final remaining = targetWeight - currentWeight;
  final days = remaining <= 0
      ? 0
      : (remaining / (adg > 0 ? adg : kDefaultDailyGainKg)).ceil();

  final feedNeededKg = days * dailyFeedKgPerPig;
  final hasFeedPrice = _hasRecordedFeedPrice(feed);
  final hasMedicationPrice =
      medication.priceVerified &&
      medication.costPerTreatment.isFinite &&
      medication.costPerTreatment >= 0;
  final feedCost = feedNeededKg * feed.costPerKg;
  final medicationCost = medication.costPerTreatment;
  final totalBudget = feedCost + medicationCost + overheadPerPig;
  final monthlyFeedKg = dailyFeedKgPerPig * 30;
  final monthlyFeedCost = monthlyFeedKg * feed.costPerKg;
  final oneTimeMonthlyMedicationCost = days <= 0
      ? 0.0
      : (medicationCost / (days / 30.0));
  final monthlyOverhead = days <= 0 ? 0.0 : (overheadPerPig / (days / 30.0));

  final medicationSchedule = medication.schedule.trim().isEmpty
      ? 'unknown'
      : medication.schedule.trim();
  final frequency = medication.frequencyPerMonth;
  var monthlyMedicationCost = oneTimeMonthlyMedicationCost;
  var hasMonthlySchedule =
      days > 0 && medicationSchedule == 'one_time_to_target';

  switch (medicationSchedule) {
    case 'monthly':
      monthlyMedicationCost = medicationCost * (frequency ?? 0);
      hasMonthlySchedule =
          frequency != null && frequency.isFinite && frequency >= 0;
    case 'weekly':
      monthlyMedicationCost = medicationCost * (frequency ?? 0);
      hasMonthlySchedule =
          frequency != null && frequency.isFinite && frequency >= 0;
    case 'prescribed_frequency':
    case 'prescribed':
      monthlyMedicationCost = medicationCost * (frequency ?? 0);
      hasMonthlySchedule =
          frequency != null && frequency.isFinite && frequency >= 0;
    case 'actual_log':
      monthlyMedicationCost = medicationCost * (frequency ?? 0);
      hasMonthlySchedule =
          frequency != null && frequency.isFinite && frequency >= 0;
    case 'unknown':
      monthlyMedicationCost = 0;
      hasMonthlySchedule = false;
    default:
      // `one_time_to_target`, or an unrecognized value rendered unknown.
      hasMonthlySchedule =
          hasMonthlySchedule && medicationSchedule == 'one_time_to_target';
  }

  // `daysToTarget <= 0 ? 0 : medicationCost / (daysToTarget / 30)`.
  // Verified price only; no verified schedule is invented.
  final priceOnlyMonthlyMedicationCost = oneTimeMonthlyMedicationCost;
  final priceOnlyMonthlyBudget =
      monthlyFeedCost + priceOnlyMonthlyMedicationCost + monthlyOverhead;

  final monthlyBudget =
      monthlyFeedCost +
      (hasMonthlySchedule ? monthlyMedicationCost : 0) +
      monthlyOverhead;

  return PigFeedPlan(
    daysToTarget: days,
    feedNeededKg: feedNeededKg,
    feedCost: feedCost,
    medicationCost: medicationCost,
    totalBudget: totalBudget,
    medication: medication,
    currentWeight: currentWeight,
    feedName: feed.name,
    feedCostPerKg: feed.costPerKg,
    hasFeedPrice: hasFeedPrice,
    hasMedicationPrice: hasMedicationPrice,
    dailyFeedKg: dailyFeedKgPerPig,
    monthlyFeedKg: monthlyFeedKg,
    monthlyFeedCost: monthlyFeedCost,
    monthlyBudget: monthlyBudget,
    monthlyMedicationCost: monthlyMedicationCost,
    monthlyOverhead: monthlyOverhead,
    priceOnlyMonthlyMedicationCost: priceOnlyMonthlyMedicationCost,
    priceOnlyMonthlyBudget: priceOnlyMonthlyBudget,
    hasMonthlySchedule: hasMonthlySchedule,
    medicationSchedule: medicationSchedule,
    feedSource: feed.source,
    feedSourceUrl: feed.sourceUrl,
    feedObservedAt: feed.observedAt,
  );
}

class ExpenseForecast {
  final double dailyExpense;
  final double monthlyProjection;

  ExpenseForecast({
    required this.dailyExpense,
    required this.monthlyProjection,
  });
}

ExpenseForecast forecastExpenses({
  required List<Expense> expenses,
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  final since = today.subtract(const Duration(days: 30));
  final recent = expenses.where((e) => !e.date.isBefore(since)).toList();
  double total = 0;
  for (final e in recent) {
    total += e.amount;
  }
  final daily = recent.isEmpty ? 0.0 : total / 30;
  return ExpenseForecast(dailyExpense: daily, monthlyProjection: daily * 30);
}

class BudgetForecast {
  final double target;
  final double spent;
  final double utilization; // 0..1+
  final double projectedTotal;
  final bool over;

  BudgetForecast({
    required this.target,
    required this.spent,
    required this.utilization,
    required this.projectedTotal,
    required this.over,
  });
}

/// Compares spent amount within a budget's period against its target and
/// projects the final total based on the current spending rate.
BudgetForecast forecastBudget({
  required Budget budget,
  required List<Expense> expenses,
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  final startDate = budget.startDate.toDateOnly();
  final endDate = budget.endDate.toDateOnly();
  final todayOnly = today.toDateOnly();

  final periodExpenses = expenses.where((e) {
    final d = e.date.toDateOnly();
    return !d.isBefore(startDate) && !d.isAfter(endDate);
  }).toList();

  double spent = 0;
  for (final e in periodExpenses) {
    spent += e.amount;
  }

  final totalDays = endDate.difference(startDate).inDays + 1;
  final daysElapsed = (todayOnly.isBefore(startDate))
      ? 0
      : (todayOnly.isAfter(endDate)
            ? totalDays
            : todayOnly.difference(startDate).inDays + 1);
  final dailyRate = daysElapsed <= 0 ? 0.0 : spent / daysElapsed;
  final projectedTotal = dailyRate * totalDays;

  final utilization = budget.amount <= 0 ? 0.0 : spent / budget.amount;
  final over = spent > budget.amount && budget.amount > 0;

  return BudgetForecast(
    target: budget.amount,
    spent: spent,
    utilization: utilization,
    projectedTotal: projectedTotal,
    over: over,
  );
}

class DueEvent {
  final String title;
  final String subtitle;
  final DateTime date;
  final String kind; // farrowing | weaning | heat
  final DateTime? now;

  DueEvent({
    required this.title,
    required this.subtitle,
    required this.date,
    required this.kind,
    this.now,
  });

  /// Whole days from today until the due date (0 if overdue/today).
  int get daysUntil {
    DateTime ymd(DateTime d) => DateTime(d.year, d.month, d.day);
    final ref = now ?? DateTime.now();
    final diff = ymd(date).difference(ymd(ref)).inDays;
    return diff < 0 ? 0 : diff;
  }
}

/// Builds the upcoming breeding calendar from breeding events using
/// rule-based milestones (gestation ~114d, weaning ~21d), preferring a
/// user-provided expected date when one was saved.
List<DueEvent> upcomingBreeding({
  required List<BreedingEvent> events,
  DateTime? now,
  Map<String, String>? pigNames,
}) {
  final result = <DueEvent>[];

  for (final e in events) {
    if (e.id.isEmpty) continue;
    final milestone = e.milestoneDate;
    if (milestone == null) continue;
    // Never fall back to the raw PocketBase record id — it leaked into the
    // dashboard as "Sow 8gd8d8yvprnq12w", which means nothing to a farmer.
    final label = pigNames?[e.sowPigId] ?? 'Unknown sow';
    if (e.eventType == 'mating' &&
        (e.outcome == 'planned' || e.outcome == 'successful')) {
      result.add(
        DueEvent(
          title: 'Farrowing expected',
          subtitle: label,
          date: milestone,
          kind: 'farrowing',
          now: now,
        ),
      );
    }
    if (e.eventType == 'farrowing' &&
        (e.outcome == 'planned' || e.outcome == 'successful')) {
      result.add(
        DueEvent(
          title: 'Weaning due',
          subtitle: label,
          date: milestone,
          kind: 'weaning',
          now: now,
        ),
      );
    }
    if (e.eventType == 'heat' && e.outcome != 'failed') {
      result.add(
        DueEvent(
          title: 'Heat check',
          subtitle: label,
          date: e.date,
          kind: 'heat',
          now: now,
        ),
      );
    }
  }

  // Keep OVERDUE milestones, just sort them first. Dropping them here (the old
  // filter) meant a sow whose expected farrowing had already passed simply
  // vanished from the Dashboard card and the Breeding screen — the farmer was
  // never told the animal was past due. The 'Now' label and the daysUntil
  // clamp existed precisely to show them — dead code proving the intent.
  // Filter removed; overdue items now sort first.
  result.sort((a, b) => a.date.compareTo(b.date));
  return result;
}
