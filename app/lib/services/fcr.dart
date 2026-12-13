import '../models/feed_type.dart';
import '../models/growth_record.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _weekStart(DateTime d) {
  final day = _day(d);
  return day.subtract(Duration(days: day.weekday - 1));
}

List<DateTime> _weekBuckets({required int weeks, DateTime? now}) {
  final current = _weekStart(now ?? DateTime.now());
  return List.generate(
    weeks,
    (i) => current.subtract(Duration(days: (weeks - 1 - i) * 7)),
  );
}

/// Kilograms contained in one stocked unit, or null when that figure was
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Measurement of feed consumed vs weight gained in a single week.
class FcrWeekPoint {
  final DateTime weekStart;
  final double feedKg;
  final double gainKg;

  /// kg of feed consumed per kg of weight gained; null when no gain recorded.
  final double? fcr;

  const FcrWeekPoint({
    required this.weekStart,
    required this.feedKg,
    required this.gainKg,
    this.fcr,
  });
}

class FcrReport {
  final List<FcrWeekPoint> points;
  final double feedTotalKg;
  final double gainTotalKg;

  /// Herd-level feed conversion ratio over the whole window, or null when
  /// no weight gain was recorded.
  final double? overallFcr;

  /// Out-movements excluded because their feed has no recorded unit weight.
  /// The inventory (stock movements) has been removed, so this is always 0.
  final int movementsSkipped;

  const FcrReport({
    required this.points,
    required this.feedTotalKg,
    required this.gainTotalKg,
    required this.overallFcr,
    this.movementsSkipped = 0,
  });
}

/// Computes the feed conversion ratio (kg feed consumed per kg of gained live
/// weight) over the last [weeks] weeks.
///
/// The inventory (stock movements) has been removed, so no feed consumption
/// data is available and this returns an empty report. Weight gain is still
/// computed from consecutive weigh-ins.
FcrReport computeFcr({
  required List<FeedType> feeds,
  required List<GrowthRecord> growth,
  int weeks = 8,
  DateTime? now,
}) {
  final buckets = _weekBuckets(weeks: weeks, now: now);

  final gainByWeek = List<double>.filled(weeks, 0);
  final byPig = <String, List<GrowthRecord>>{};
  for (final g in growth) {
    (byPig[g.pigId] ??= []).add(g);
  }
  for (final recs in byPig.values) {
    recs.sort((a, b) => a.date.compareTo(b.date));
    for (var i = 1; i < recs.length; i++) {
      final gain = recs[i].weight - recs[i - 1].weight;
      if (gain <= 0) continue;
      final idx = buckets.indexWhere(
        (b) => _sameDay(b, _weekStart(recs[i].date)),
      );
      if (idx >= 0) gainByWeek[idx] += gain;
    }
  }

  final points = <FcrWeekPoint>[];
  double feedTotal = 0;
  double gainTotal = 0;
  for (var i = 0; i < weeks; i++) {
    final gain = gainByWeek[i];
    feedTotal += 0; // no movement data available
    gainTotal += gain;
    if (gain > 0) {
      points.add(
        FcrWeekPoint(weekStart: buckets[i], feedKg: 0, gainKg: gain, fcr: null),
      );
    }
  }

  return FcrReport(
    points: points,
    feedTotalKg: feedTotal,
    gainTotalKg: gainTotal,
    overallFcr: null,
    movementsSkipped: 0,
  );
}
