import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/feed_type.dart';
import '../../models/growth_record.dart';
import '../../models/pig.dart';
import '../../services/analytics.dart';
import '../../services/api.dart';
import '../../services/fcr.dart';
import '../../widgets/common.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsData {
  final List<Pig> pigs;
  final List<GrowthRecord> growth;
  final List<FeedType> feeds;

  const _AnalyticsData({
    required this.pigs,
    required this.growth,
    required this.feeds,
  });
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late Future<_AnalyticsData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AnalyticsData> _load() async {
    final results = await Future.wait([
      Api.instance.listPigs(all: true),
      Api.instance.listGrowthAll(),
      Api.instance.listFeeds(),
    ]);
    return _AnalyticsData(
      pigs: results[0] as List<Pig>,
      growth: results[1] as List<GrowthRecord>,
      feeds: results[2] as List<FeedType>,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics Report'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _future = _load();
            }),
          ),
        ],
      ),
      body: FutureBuilder<_AnalyticsData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('analytics'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final d = snap.data!;
          final kpis = computeKpis(d.pigs, d.growth);
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _kpiGrid(context, kpis),
                const SizedBox(height: 20),
                _sectionTitle(context, 'Average weight · active hogs'),
                SectionCard(
                  child: SizedBox(height: 220, child: _weightChart(context, d)),
                ),
                const SizedBox(height: 8),
                _sectionTitle(context, 'Weight gain per week'),
                SectionCard(
                  child: SizedBox(height: 200, child: _gainChart(context, d)),
                ),
                const SizedBox(height: 8),
                _sectionTitle(context, 'Feed in vs used · last 8 weeks'),
                SectionCard(child: _feedChart(context, d)),
                const SizedBox(height: 8),
                _sectionTitle(context, 'Feed conversion (FCR)'),
                SectionCard(child: _fcrCard(context, d)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _kpiGrid(BuildContext context, KpiData k) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        SizedBox(
          width: (MediaQuery.of(context).size.width - 54) / 2,
          child: StatTile(
            label: 'Active hogs',
            value: '${k.active}',
            icon: Icons.savings_outlined,
            color: Colors.green,
          ),
        ),
        SizedBox(
          width: (MediaQuery.of(context).size.width - 54) / 2,
          child: StatTile(
            label: 'Avg weight',
            value: k.avgWeightKg == null
                ? '—'
                : '${numFmt(k.avgWeightKg!.roundToDouble())} kg',
            icon: Icons.monitor_weight_outlined,
            color: scheme.primary,
          ),
        ),
        SizedBox(
          width: (MediaQuery.of(context).size.width - 54) / 2,
          child: StatTile(
            label: 'Avg daily gain',
            // "0 kg/day" is indistinguishable from "never measured" in the
            // model (analytics.dart returns 0.0 when adgCount == 0). Say which
            // one it is - pig_detail already shows "not yet measured" for the
            // same herd, so the two screens must agree.
            value: k.adgKgPerDay > 0
                ? '${numFmt(k.adgKgPerDay)} kg/day'
                : '- not measured',
            icon: Icons.trending_up,
            color: scheme.tertiary,
          ),
        ),
        SizedBox(
          width: (MediaQuery.of(context).size.width - 54) / 2,
          child: StatTile(
            label: 'Mortality',
            value: '${(k.mortalityRate * 100).toStringAsFixed(0)}%',
            icon: Icons.warning_amber_outlined,
            color: k.mortalityRate > 0.05 ? Colors.red : Colors.blueGrey,
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 4, top: 4),
    child: Text(
      t,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  // ---------- weight trend ----------

  Widget _weightChart(BuildContext context, _AnalyticsData d) {
    final activePigs = d.pigs
        .where((p) => p.status == 'active' || p.status == 'sick')
        .toList();
    final avg = weeklyAverageWeight(activePigs: activePigs, growth: d.growth);
    if (avg.isEmpty) {
      return const EmptyState(
        title: 'No weight data yet',
        message:
            'Record weigh-ins under Livestock to see the growth trend here.',
        icon: Icons.show_chart,
      );
    }
    final first = avg.first.weekStart;
    final avgSpots = [
      for (final p in avg)
        FlSpot(p.weekStart.difference(first).inDays.toDouble(), p.value),
    ];

    final byPig = growthByPig(d.growth);
    final pigCurves = <_PigCurve>[];
    for (final p in activePigs.take(6)) {
      final recs = byPig[p.id];
      if (recs == null || recs.length < 3) continue;
      final spots = [
        for (final r in recs)
          FlSpot(r.date.difference(first).inDays.toDouble(), r.weight),
      ];
      pigCurves.add(_PigCurve(spots: spots));
    }

    double minY = double.infinity;
    double maxY = double.negativeInfinity;
    double maxX = 0;
    for (final s in avgSpots) {
      minY = math.min(minY, s.y);
      maxY = math.max(maxY, s.y);
      maxX = math.max(maxX, s.x);
    }
    for (final c in pigCurves) {
      for (final s in c.spots) {
        minY = math.min(minY, s.y);
        maxY = math.max(maxY, s.y);
        maxX = math.max(maxX, s.x);
      }
    }
    final range = (maxY - minY).clamp(1, double.infinity).toDouble();
    final xInterval = maxX <= 21 ? 7.0 : (maxX / 6).ceilToDouble();
    final yInterval = (range / 4).ceilToDouble();

    final scheme = Theme.of(context).colorScheme;
    return LineChart(
      LineChartData(
        minY: (minY - range * 0.15).clamp(0, double.infinity).toDouble(),
        maxY: maxY + range * 0.15,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 45,
              interval: yInterval,
              getTitlesWidget: (v, _) =>
                  Text('${v.round()}', style: const TextStyle(fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: xInterval,
              getTitlesWidget: (v, _) => Text(
                fmtDateShort(first.add(Duration(days: v.toInt()))),
                style: const TextStyle(fontSize: 9),
              ),
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          for (final c in pigCurves)
            LineChartBarData(
              spots: c.spots,
              isCurved: true,
              color: Colors.grey.shade400,
              barWidth: 1.1,
              dotData: const FlDotData(show: false),
            ),
          LineChartBarData(
            spots: avgSpots,
            isCurved: true,
            color: scheme.primary,
            barWidth: 2.6,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: scheme.primaryContainer.withAlpha(70),
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => scheme.surface,
            tooltipBorder: BorderSide(color: Colors.grey.shade300),
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${fmtDateShort(first.add(Duration(days: spot.x.toInt())))}\n'
                  '${numFmt(spot.y)} kg',
                  const TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- weight gain per week ----------

  Widget _gainChart(BuildContext context, _AnalyticsData d) {
    final points = weeklyGainKg(growth: d.growth);
    final hasData = points.any((p) => p.value > 0);
    if (!hasData) {
      return const EmptyState(
        title: 'No gain data yet',
        message: 'Add at least two weigh-ins for a hog to see weekly gain.',
        icon: Icons.bar_chart_outlined,
      );
    }
    final maxY = points.map((p) => p.value).reduce(math.max);
    final scheme = Theme.of(context).colorScheme;
    return BarChart(
      BarChartData(
        maxY: maxY * 1.2,
        alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: (maxY / 4)
                  .ceilToDouble()
                  .clamp(1, double.infinity)
                  .toDouble(),
              getTitlesWidget: (v, _) =>
                  Text('${v.round()}', style: const TextStyle(fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                if (v.toInt() % 2 != 0) return const SizedBox.shrink();
                final idx = v.toInt();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    fmtDateShort(points[idx].weekStart),
                    style: const TextStyle(fontSize: 9),
                  ),
                );
              },
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: [
          for (var i = 0; i < points.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: points[i].value,
                  color: scheme.primary,
                  width: 16,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(3),
                  ),
                ),
              ],
            ),
        ],
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => scheme.surface,
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
                  '${fmtDateShort(points[group.x].weekStart)}\n'
                  '${numFmt(rod.toY)} kg gained',
                  const TextStyle(fontSize: 12),
                ),
          ),
        ),
      ),
    );
  }

  // ---------- feed in vs used ----------

  Widget _feedChart(BuildContext context, _AnalyticsData d) {
    // Inventory (stock movements) has been removed — no consumption data.
    final weeks = weeklyFeedInOut(feeds: d.feeds, weeks: 8);
    final hasData = weeks.any((w) => w.inKg > 0 || w.outKg > 0);
    if (!hasData) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: EmptyState(
          title: 'No feed data yet',
          message:
              'Add feed types and weigh your hogs to see consumption here.',
          icon: Icons.inventory_2_outlined,
        ),
      );
    }
    double maxY = 0;
    double inTotal = 0;
    double outTotal = 0;
    for (final w in weeks) {
      maxY = math.max(maxY, math.max(w.inKg, w.outKg));
      inTotal += w.inKg;
      outTotal += w.outKg;
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '8-week total · in: ${kg(inTotal)} · used: ${kg(outTotal)}',
          style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 190,
          child: BarChart(
            BarChartData(
              maxY: maxY * 1.25,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: true, drawVerticalLine: false),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 45,
                    interval: (maxY / 4)
                        .ceilToDouble()
                        .clamp(1, double.infinity)
                        .toDouble(),
                    getTitlesWidget: (v, _) => Text(
                      '${v.round()}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (v, meta) {
                      if (v.toInt() % 2 != 0) return const SizedBox.shrink();
                      final idx = v.toInt();
                      if (idx < 0 || idx >= weeks.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          fmtDateShort(weeks[idx].weekStart),
                          style: const TextStyle(fontSize: 9),
                        ),
                      );
                    },
                  ),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
              ),
              borderData: FlBorderData(show: false),
              barGroups: [
                for (var i = 0; i < weeks.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: weeks[i].inKg,
                        color: Colors.green,
                        width: 9,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(2),
                        ),
                      ),
                      BarChartRodData(
                        toY: weeks[i].outKg,
                        color: Colors.orange,
                        width: 9,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(2),
                        ),
                      ),
                    ],
                  ),
              ],
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => scheme.surface,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                      BarTooltipItem(
                        '${fmtDateShort(weeks[group.x].weekStart)}\n'
                        '${rodIndex == 0 ? 'In: ' : 'Used: '}${kg(rod.toY)}',
                        const TextStyle(fontSize: 12),
                      ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          children: [
            _legend(Icons.square, Colors.green, 'Feed in'),
            _legend(Icons.square, Colors.orange, 'Feed used'),
          ],
        ),
      ],
    );
  }

  // ---------- feed conversion ratio ----------

  Widget _fcrCard(BuildContext context, _AnalyticsData d) {
    // Inventory (stock movements) has been removed — no consumption data,
    // so FCR cannot be measured. Weight gain is still tracked from weigh-ins.
    final r = computeFcr(feeds: d.feeds, growth: d.growth);
    if (r.points.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: EmptyState(
          title: 'No FCR data yet',
          message: 'Weigh your hogs at least twice to measure feed conversion.',
          icon: Icons.percent_outlined,
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    double maxBar = 0;
    for (final p in r.points) {
      maxBar = math.max(maxBar, math.max(p.feedKg, p.gainKg));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Expanded is what keeps this from overflowing at 360 dp: the Text is
        // non-flexible inside a Row, so it claimed its full intrinsic width
        // (~282 px for a realistic "FCR 3.24 (1,234.5 kg feed / 456.7 kg
        // gained)" against ~296 px available) and painted past the card edge.
        // Letting it flex means it ellipsises instead of overflowing.
        Row(
          children: [
            Icon(Icons.percent, color: scheme.primary, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                r.overallFcr == null
                    ? 'No gain measured yet'
                    : 'FCR ${r.overallFcr!.toStringAsFixed(2)} '
                          '(${kg(r.feedTotalKg)} feed / ${kg(r.gainTotalKg)} gained)',
                style: const TextStyle(fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 170,
          child: BarChart(
            BarChartData(
              maxY: maxBar * 1.25,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: true, drawVerticalLine: false),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 45,
                    interval: (maxBar / 4)
                        .ceilToDouble()
                        .clamp(1, double.infinity)
                        .toDouble(),
                    getTitlesWidget: (v, _) => Text(
                      '${v.round()}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (v, meta) {
                      if (v.toInt() % 2 != 0) return const SizedBox.shrink();
                      final idx = v.toInt();
                      if (idx < 0 || idx >= r.points.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          fmtDateShort(r.points[idx].weekStart),
                          style: const TextStyle(fontSize: 9),
                        ),
                      );
                    },
                  ),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
              ),
              borderData: FlBorderData(show: false),
              barGroups: [
                for (var i = 0; i < r.points.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: r.points[i].feedKg,
                        color: Colors.orange,
                        width: 9,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(2),
                        ),
                      ),
                      BarChartRodData(
                        toY: r.points[i].gainKg,
                        color: scheme.primary,
                        width: 9,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(2),
                        ),
                      ),
                    ],
                  ),
              ],
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => scheme.surface,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                      BarTooltipItem(
                        '${fmtDateShort(r.points[group.x].weekStart)}\n'
                        '${rodIndex == 0 ? 'Feed: ' : 'Gain: '}${kg(rod.toY)}',
                        const TextStyle(fontSize: 12),
                      ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          children: [
            _legend(Icons.square, Colors.orange, 'Feed used (kg)'),
            _legend(Icons.square, scheme.primary, 'Weight gained (kg)'),
          ],
        ),
      ],
    );
  }

  Widget _legend(IconData icon, Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: color),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );
}

class _PigCurve {
  final List<FlSpot> spots;
  const _PigCurve({required this.spots});
}
