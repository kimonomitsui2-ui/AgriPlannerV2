import '../models/feed_type.dart';
import '../models/growth_record.dart';
import '../models/pig.dart';
import 'forecast.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Monday of the week containing [d].
DateTime weekStart(DateTime d) {
  final day = _day(d);
  return day.subtract(Duration(days: day.weekday - 1));
}

List<DateTime> weekBuckets({required int weeks, DateTime? now}) {
  final current = weekStart(now ?? DateTime.now());
  return List.generate(
    weeks,
    (i) => current.subtract(Duration(days: (weeks - 1 - i) * 7)),
  );
}

/// Growth records grouped by pig id, each list sorted ascending by date.
Map<String, List<GrowthRecord>> growthByPig(List<GrowthRecord> growth) {
  final map = <String, List<GrowthRecord>>{};
  for (final g in growth) {
    (map[g.pigId] ??= []).add(g);
  }
  for (final list in map.values) {
    list.sort((a, b) => a.date.compareTo(b.date));
  }
  return map;
}

class KpiData {
  final int total;
  final int active;
  final int sold;
  final int died;
  final double? avgWeightKg;
  final double totalStockKg;
  final double adgKgPerDay;
  final double mortalityRate; // 0..1

  const KpiData({
    required this.total,
    required this.active,
    required this.sold,
    required this.died,
    this.avgWeightKg,
    required this.totalStockKg,
    required this.adgKgPerDay,
    required this.mortalityRate,
  });
}

/// Herd-level KPIs: demographics, average current weight, average daily gain
/// of active hogs with measured growth, and mortality rate.
KpiData computeKpis(List<Pig> pigs, List<GrowthRecord> growth) {
  final active = pigs
      .where((p) => p.status == 'active' || p.status == 'sick')
      .toList();
  final sold = pigs.where((p) => p.status == 'sold').length;
  final died = pigs.where((p) => p.status == 'died').length;

  final byPig = growthByPig(growth);

  double weightSum = 0;
  int weightCount = 0;
  for (final p in active) {
    final recs = byPig[p.id];
    if (recs == null || recs.isEmpty) continue;
    final last = recs.last.weight;
    weightSum += last;
    weightCount++;
  }

  double adgSum = 0;
  int adgCount = 0;
  for (final p in active) {
    final recs = byPig[p.id];
    if (recs != null && recs.length >= 2) {
      adgSum += computeAdg(recs);
      adgCount++;
    }
  }

  final total = pigs.length;
  return KpiData(
    total: total,
    active: active.length,
    sold: sold,
    died: died,
    avgWeightKg: weightCount == 0 ? null : weightSum / weightCount,
    totalStockKg: weightSum,
    adgKgPerDay: adgCount == 0 ? 0 : adgSum / adgCount,
    mortalityRate: total == 0 ? 0 : died / total,
  );
}

class WeekPoint {
  final DateTime weekStart;
  final double value;
  const WeekPoint({required this.weekStart, required this.value});
}

/// Average of the most recent recorded weight of each active hog, carried
/// forward per week. Skips leading weeks with no data.
List<WeekPoint> weeklyAverageWeight({
  required List<Pig> activePigs,
  required List<GrowthRecord> growth,
  int weeks = 12,
  DateTime? now,
}) {
  final byPig = growthByPig(growth);
  final out = <WeekPoint>[];
  for (final ws in weekBuckets(weeks: weeks, now: now)) {
    final weekEnd = ws.add(const Duration(days: 6, hours: 23));
    double sum = 0;
    int count = 0;
    for (final p in activePigs) {
      final recs = byPig[p.id];
      if (recs == null || recs.isEmpty) continue;
      double? latest;
      for (final r in recs) {
        if (r.date.isAfter(weekEnd)) break;
        latest = r.weight;
      }
      if (latest != null) {
        sum += latest;
        count++;
      }
    }
    if (count > 0) {
      out.add(WeekPoint(weekStart: ws, value: sum / count));
    }
  }
  return out;
}

/// Total measured weight gained per week, summed across all hogs
/// (positive differences between consecutive weigh-ins, attributed to the week
/// of the later weigh-in). Buckets with no gain are kept as zero.
List<WeekPoint> weeklyGainKg({
  required List<GrowthRecord> growth,
  int weeks = 8,
  DateTime? now,
}) {
  final buckets = weekBuckets(weeks: weeks, now: now);
  final totals = List<double>.filled(weeks, 0);
  final byPig = growthByPig(growth);
  for (final recs in byPig.values) {
    for (var i = 1; i < recs.length; i++) {
      final gain = recs[i].weight - recs[i - 1].weight;
      if (gain <= 0) continue;
      final ws = weekStart(recs[i].date);
      final idx = buckets.indexWhere((b) => _sameDay(b, ws));
      if (idx >= 0) totals[idx] += gain;
    }
  }
  return [
    for (var i = 0; i < weeks; i++)
      WeekPoint(weekStart: buckets[i], value: totals[i]),
  ];
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The inventory (stock movements) has been removed, so there is no feed
/// movement data to bucket. Returns zeros for every week.
class FeedWeekPoint {
  final DateTime weekStart;
  final double inKg;
  final double outKg;
  const FeedWeekPoint({
    required this.weekStart,
    required this.inKg,
    required this.outKg,
  });
}

List<FeedWeekPoint> weeklyFeedInOut({
  required List<FeedType> feeds,
  int weeks = 8,
  DateTime? now,
}) {
  final buckets = weekBuckets(weeks: weeks, now: now);
  return [
    for (var i = 0; i < weeks; i++)
      FeedWeekPoint(weekStart: buckets[i], inKg: 0, outKg: 0),
  ];
}
