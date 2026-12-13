// Purpose: Regression tests for returns an empty report with no data.
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/models/feed_type.dart';
import 'package:agri_planner/models/growth_record.dart';
import 'package:agri_planner/services/fcr.dart';

void main() {
  final now = DateTime(2026, 3, 20);

  test('returns an empty report with no data', () {
    final r = computeFcr(feeds: [], growth: [], now: now);
    expect(r.points, isEmpty);
    expect(r.overallFcr, isNull);
    expect(r.feedTotalKg, 0);
    expect(r.gainTotalKg, 0);
    expect(r.movementsSkipped, 0);
  });

  test('still tracks weight gain from growth records', () {
    final r = computeFcr(
      feeds: [FeedType(id: 'f1', name: 'Grower', unit: 'kg')],
      growth: [
        GrowthRecord(
          id: 'g1',
          pigId: 'p1',
          date: DateTime(2026, 3, 10),
          weight: 20,
        ),
        GrowthRecord(
          id: 'g2',
          pigId: 'p1',
          date: DateTime(2026, 3, 17),
          weight: 50,
        ),
      ],
      now: now,
    );
    expect(r.gainTotalKg, closeTo(30, 0.001));
    // No inventory → no feed consumption data → FCR is null.
    expect(r.overallFcr, isNull);
    expect(r.feedTotalKg, 0);
    expect(r.movementsSkipped, 0);
  });

  test('negative weight differences do not count as gain', () {
    final r = computeFcr(
      feeds: [FeedType(id: 'f1', name: 'Grower', unit: 'kg')],
      growth: [
        GrowthRecord(
          id: 'g1',
          pigId: 'p1',
          date: DateTime(2026, 3, 10),
          weight: 50,
        ),
        GrowthRecord(
          id: 'g2',
          pigId: 'p1',
          date: DateTime(2026, 3, 17),
          weight: 40,
        ),
      ],
      now: now,
    );
    expect(r.gainTotalKg, 0);
    expect(r.overallFcr, isNull);
  });
}
