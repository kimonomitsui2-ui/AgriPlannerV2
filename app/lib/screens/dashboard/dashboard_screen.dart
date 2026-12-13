import '../analytics/analytics_screen.dart';

import 'package:flutter/material.dart';

import '../../core/app_session.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/budget.dart';
import '../../models/breeding_event.dart';
import '../../models/expense.dart';
import '../../models/feed_type.dart';
import '../../models/growth_record.dart';
import '../../models/health_event.dart';
import '../../models/market_price.dart';
import '../../models/news_item.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../services/analytics.dart';
import '../../services/forecast.dart';
import '../../services/sell_hold.dart';
import '../../widgets/common.dart';
import '../../widgets/hog_icon.dart';
import '../finances/finances_screen.dart';
import '../livestock/livestock_screen.dart';
import '../livestock/pig_form_screen.dart';
import '../news/news_screen.dart';
import '../settings/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardData {
  final List<Pig> pigs;
  final List<GrowthRecord> growth;
  final List<FeedType> feeds;
  final List<Expense> expenses;
  final List<Budget> budgets;
  final List<BreedingEvent> breeding;
  final List<MarketPrice> prices;
  final List<NewsItem> news;
  final List<HealthEvent> health;

  _DashboardData({
    required this.pigs,
    required this.growth,
    required this.feeds,
    required this.expenses,
    required this.budgets,
    required this.breeding,
    required this.prices,
    required this.news,
    required this.health,
  });
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DashboardData> _load() async {
    final results = await Future.wait([
      Api.instance.listPigs(all: true),
      Api.instance.listGrowthAll(),
      Api.instance.listFeeds(),
      Api.instance.listExpenses(),
      Api.instance.listBudgets(),
      Api.instance.listBreeding(),
      Api.instance.listPrices(),
      Api.instance.listNews(),
      Api.instance.listHealth(),
    ]);
    return _DashboardData(
      pigs: results[0] as List<Pig>,
      growth: results[1] as List<GrowthRecord>,
      feeds: results[2] as List<FeedType>,
      expenses: results[3] as List<Expense>,
      budgets: results[4] as List<Budget>,
      breeding: results[5] as List<BreedingEvent>,
      prices: results[6] as List<MarketPrice>,
      news: results[7] as List<NewsItem>,
      health: results[8] as List<HealthEvent>,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Agri Planner',
          style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _future = _load();
            }),
          ),
        ],
      ),
      body: FutureBuilder<_DashboardData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('data'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final d = snap.data!;
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: _buildSections(d),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildSections(_DashboardData d) {
    final active = d.pigs
        .where((p) => p.status == 'active' || p.status == 'sick')
        .toList();
    final sold = d.pigs.where((p) => p.status == 'sold').length;

    final now = DateTime.now();
    // Compare dates only. A budget's endDate comes from a date picker, so it
    // is local MIDNIGHT on the final day; comparing that against the current
    // time made `end.isBefore(today)` true from 00:01 on the last day and the
    // Dashboard dropped a budget that was still running — while the Budgets
    // screen (which uses .toDateOnly(), see forecastBudget) still showed it.
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(today.year, today.month, 1);
    final monthExpenses = d.expenses
        .where((e) => !e.date.isBefore(monthStart))
        .toList();
    double monthSpent = 0;
    for (final e in monthExpenses) {
      monthSpent += e.amount;
    }

    Budget? currentBudget;
    for (final b in d.budgets) {
      final end = b.endDate;
      final endDay = DateTime(end.year, end.month, end.day);
      if (!endDay.isBefore(today)) {
        currentBudget = b;
        break;
      }
    }

    double budgetSpent = 0;
    final budget = currentBudget;
    if (budget != null) {
      for (final e in d.expenses) {
        if (!e.date.isBefore(budget.startDate) &&
            !e.date.isAfter(budget.endDate)) {
          budgetSpent += e.amount;
        }
      }
    }

    final growthByPig = <String, List<GrowthRecord>>{};
    for (final g in d.growth) {
      (growthByPig[g.pigId] ??= []).add(g);
    }
    final feedForecast = forecastFeed(
      feeds: d.feeds,
      fatteningPigs: active,
      growthByPig: growthByPig,
    );
    final pigNames = {for (final p in d.pigs) p.id: p.displayName};
    final due = upcomingBreeding(events: d.breeding, pigNames: pigNames);

    final widgets = <Widget>[
      _introCard(
        active.length,
        d.pigs.where((p) => p.pigType == 'breeder').length,
        sold,
      ),
      const SizedBox(height: 8),
      _quickActions(),
      const SizedBox(height: 16),
    ];

    if (d.pigs.isEmpty) {
      widgets.add(
        const EmptyState(
          title: 'No hogs yet',
          message: 'Add your first hog under Livestock to get started.',
          iconWidget: HogIcon(size: 48),
        ),
      );
    }

    widgets.addAll([
      _newsTrendsCard(d),
      const SizedBox(height: 6),
      _budgetCard(currentBudget, budgetSpent),
      const SizedBox(height: 6),
      _activeHogsCard(active),
      const SizedBox(height: 6),
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Upcoming breeding dates',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (due.isEmpty)
              const Text(
                'No upcoming milestones.',
                style: TextStyle(fontSize: 13),
              )
            else
              for (final e in due.take(4))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: kSeedColor.withValues(alpha: .10),
                    child: const HogIcon(size: 18),
                  ),
                  title: Text(e.title, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    e.subtitle,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Text(
                    fmtDateShort(e.date),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      _analyticsReportCard(d),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: StatTile(
              label: 'Spent this month',
              value: peso(monthSpent),
              icon: Icons.payments_outlined,
            ),
          ),
          Expanded(
            child: StatTile(
              label: 'Monthly feed est.',
              // Never print a confident zero when the real answer is
              // "no feed price entered yet".
              value: feedForecast.hasFeedCost
                  ? peso(feedForecast.monthlyCost)
                  : 'no price yet',
              icon: Icons.shopping_cart_outlined,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_sellHoldDecision(d) case final decision?) ...[
        _sellHoldCard(decision, d),
        const SizedBox(height: 6),
      ],
      if (d.health.any((h) => h.outcome == 'ongoing' || h.outcome.isEmpty)) ...[
        _healthAlertsCard(d),
        const SizedBox(height: 6),
      ],
    ]);
    return widgets;
  }

  Widget _budgetCard(Budget? currentBudget, double budgetSpent) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Budget status',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (currentBudget == null)
            const Text(
              'No active budget. Add one under Finances.',
              style: TextStyle(fontSize: 13),
            )
          else ...[
            Text(
              currentBudget.name,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Text(
              peso(budgetSpent),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: currentBudget.amount <= 0
                    ? 0
                    : (budgetSpent / currentBudget.amount).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.grey.shade200,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              currentBudget.amount <= 0
                  ? 'No target set'
                  : 'of ${peso(currentBudget.amount)} budget',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _activeHogsCard(List<Pig> active) {
    int typeCount(String pigType) =>
        active.where((p) => p.pigType == pigType).length;
    final female = active.where((p) => p.sex == 'female').length;
    final male = active.where((p) => p.sex == 'male').length;

    Widget typeCard(String label, String pigType, Widget icon) {
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _open(LivestockScreen(initialType: pigType)),
          child: Semantics(
            button: true,
            label: 'View $label hogs',
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      icon,
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${typeCount(pigType)}',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'hog${typeCount(pigType) == 1 ? '' : 's'}',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final typeCards = <Widget>[
      typeCard('Fattening', 'fattening', const HogIcon(size: 20)),
      typeCard(
        'Breeder',
        'breeder',
        Icon(Icons.favorite, size: 20, color: kPinkHogColor),
      ),
      typeCard('Piglet', 'piglet', const PigletIcon(size: 22)),
    ];

    return SectionCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const HogIcon(size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Active hogs',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              Text(
                '${active.length}',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$female female, $male male',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 600) {
                return Column(
                  children: [
                    for (var i = 0; i < typeCards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      typeCards[i],
                    ],
                  ],
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < typeCards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: typeCards[i]),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _introCard(int active, int breeders, int sold) {
    return SectionCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: kSeedColor.withValues(alpha: .12),
            child: const HogIcon(size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back!',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  '${_plural(active, 'active hog')} · '
                  '${_plural(breeders, 'breeder')} · '
                  '${_plural(sold, 'sold')}',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickActions() {
    final actions =
        <({Widget icon, String label, Future<void> Function() onTap})>[
          (
            icon: const HogIcon(size: 26),
            label: 'Add hog',
            onTap: () => _open(const PigFormScreen()),
          ),
          (
            icon: Icon(
              Icons.monitor_weight_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: 'Record weight',
            onTap: () => _open(const LivestockScreen()),
          ),
          (
            icon: Icon(
              Icons.receipt_long_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: 'Record expense',
            onTap: () => _open(const ExpensesScreen()),
          ),
        ];
    return Row(
      children: [
        for (final action in actions)
          Expanded(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  await action.onTap();
                  if (mounted) {
                    setState(() {
                      _future = _load();
                    });
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      action.icon,
                      const SizedBox(height: 4),
                      Text(
                        action.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  SellVsHoldDecision? _sellHoldDecision(_DashboardData d) {
    final active = d.pigs.where((p) => p.status == 'active').toList();
    if (active.isEmpty || d.prices.isEmpty) return null;
    final kpis = computeKpis(d.pigs, d.growth);
    final avgWeight = kpis.avgWeightKg;
    if (avgWeight == null || avgWeight <= 0) return null;

    final sortedPrices = [...d.prices]
      ..sort((a, b) => a.date.compareTo(b.date));
    final price = sortedPrices.last.pricePerKg;

    // Honour the herd's own target rather than a blanket 100 kg. Every other
    // surface (forecast.dart, pig_detail_screen) uses the per-hog value with
    // kDefaultMarketWeightKg only as a fallback, so a farm fattening to 120 kg
    // used to see the verdict flip to "at/above target" the moment the herd
    // average passed 100 kg — directly contradicting each hog's own detail card.
    final target = d.pigs.isEmpty
        ? kDefaultMarketWeightKg
        : d.pigs
                  .map((p) => p.targetWeight)
                  .whereType<double>()
                  .fold<double>(0, (a, b) => a + b) /
              d.pigs.where((p) => p.targetWeight != null).length;
    final effectiveTarget = target > 0 ? target : kDefaultMarketWeightKg;
    final remaining = effectiveTarget - avgWeight;
    final adg = kpis.adgKgPerDay > 0 ? kpis.adgKgPerDay : kDefaultDailyGainKg;
    final days = remaining <= 0 ? 0 : (remaining / adg).ceil();

    // Only feeds that actually have a recorded cost may influence the verdict.
    // FeedType.costPerKg returns `unitCost ?? 0`, so a farmer who created feed
    // types but left the cost blank produced a mean of 0.0 — not null — which
    // bypassed the 4.5 backstop, made holding free, and pinned the chip to a
    // green "Keep growing" that was really "you never entered a price".
    final costed = d.feeds.where((f) => f.costPerKg > 0).toList();
    final avgFeedCostPerKg = costed.isEmpty
        ? null
        : costed.map((f) => f.costPerKg).reduce((a, b) => a + b) /
              costed.length;
    final feedCostPerKgGain = avgFeedCostPerKg == null
        ? 4.5
        : avgFeedCostPerKg * 3.2; // default FCR 3.2 kg feed per kg gain

    return recommendSellVsHold(
      currentWeight: avgWeight,
      adg: kpis.adgKgPerDay,
      daysToTarget: days,
      hogPricePerKg: price,
      feedCostPerKgGain: feedCostPerKgGain,
    );
  }

  /// `2 active hogs` / `1 active hog` — never "1 active hogs".
  String _plural(int n, String singular) => '$n $singular${n == 1 ? '' : 's'}';

  Widget _sellHoldCard(SellVsHoldDecision decision, _DashboardData d) {
    // A null verdict means "not enough data", NOT "sell now" — the service
    // returns null both when the hog is already at target and when no growth
    // rate could be measured. Rendering it as a ₱0.00 sale plus "At/above
    // target today." told the farmer their herd was market-ready purely
    // because no one had weighed it twice.
    final verdict = decision.recommendSellNow;
    final sellNow = verdict ?? false;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.compare_arrows,
                color: Colors.indigo.shade600,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Sell now or keep growing?',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              if (verdict != null)
                Chip(
                  label: Text(
                    sellNow ? 'Sell now' : 'Keep growing',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: sellNow
                          ? Colors.red.shade700
                          : Colors.green.shade700,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: (sellNow ? Colors.red : Colors.green)
                      .withValues(alpha: .1),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Avg herd: ${numFmt(decision.currentWeight!)} kg at '
            '${peso(decision.hogPricePerKg!)}/kg',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
          const SizedBox(height: 4),
          if (verdict == null)
            Text(
              decision.note,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            )
          else ...[
            Text(
              'Sell now → ${peso(decision.sellNowNet)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              'At target in ${decision.daysToTarget} days '
              '(${numFmt(decision.extraGainKg)} kg more) → '
              '${peso(decision.holdNet)}',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              decision.note,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _healthAlertsCard(_DashboardData d) {
    final ongoing = d.health
        .where((h) => h.outcome == 'ongoing' || h.outcome.isEmpty)
        .toList();
    final pigNames = {for (final p in d.pigs) p.id: p.displayName};
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.health_and_safety_outlined,
                color: Colors.red.shade700,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Health alerts',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final h in ongoing.take(4))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.circle, size: 8, color: Colors.red.shade700),
              title: Text(
                '${pigNames[h.pigId] ?? h.pigId} · ${titleCase(h.eventType)}',
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                h.symptom.isEmpty ? fmtDateShort(h.date) : h.symptom,
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _newsTrendsCard(_DashboardData d) {
    final location = AppSession.instance.farmLocation;
    final hasLocation = !location.isEmpty;
    final tieColor = Theme.of(context).colorScheme.primary;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.newspaper_outlined, color: tieColor, size: 20),
              const SizedBox(width: 8),
              const Text(
                'News & Trends',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _open(const NewsScreen()),
                child: const Text('View all'),
              ),
            ],
          ),
          if (!hasLocation)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Set your farm location to get local market prices '
                      'and disease alerts.',
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _open(const SettingsScreen()),
                    child: const Text('Set location'),
                  ),
                ],
              ),
            )
          else ...[
            if (d.prices.isNotEmpty) _priceLine(d.prices),
            const SizedBox(height: 4),
            if (d.news.isEmpty && d.prices.isEmpty)
              Text(
                'No data yet. Open News & Trends and tap refresh.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              )
            else if (d.news.isEmpty)
              Text(
                'No news yet. Open News & Trends and tap refresh.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              )
            else
              for (final n in d.news.take(3)) _newsRow(n),
          ],
        ],
      ),
    );
  }

  Widget _analyticsReportCard(_DashboardData d) {
    final kpis = computeKpis(d.pigs, d.growth);
    final tieColor = Theme.of(context).colorScheme.primary;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.query_stats_outlined, color: tieColor, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Analytics Report',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _open(const AnalyticsScreen()),
                child: const Text('Open'),
              ),
            ],
          ),
          if (d.pigs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Add hogs under Livestock to see growth analytics.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
            )
          else
            Row(
              children: [
                Expanded(child: _miniStat('${kpis.active}', 'Active')),
                Expanded(
                  child: _miniStat(
                    kpis.avgWeightKg == null
                        ? '-'
                        : '${numFmt(kpis.avgWeightKg!.roundToDouble())} kg',
                    'Avg weight',
                  ),
                ),
                Expanded(
                  child: _miniStat(
                    '${(kpis.mortalityRate * 100).toStringAsFixed(0)}%',
                    'Mortality',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _miniStat(String value, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
        ),
      ],
    ),
  );

  Widget _priceLine(List<MarketPrice> prices) {
    final sorted = [...prices]..sort((a, b) => a.date.compareTo(b.date));
    final latest = sorted.last;
    double? prev;
    for (var i = sorted.length - 2; i >= 0; i--) {
      if (!sorted[i].date.isSameDate(latest.date)) {
        prev = sorted[i].pricePerKg;
        break;
      }
    }
    final change = prev == null || prev == 0
        ? null
        : (latest.pricePerKg - prev) / prev * 100;
    return Row(
      children: [
        Icon(Icons.trending_up, size: 18, color: Colors.green.shade700),
        const SizedBox(width: 6),
        Text(
          'Hog price ${peso(latest.pricePerKg)}/kg',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (change != null) ...[
          const SizedBox(width: 8),
          Chip(
            label: Text(
              '${change >= 0 ? '▲' : '▼'} ${change.abs().toStringAsFixed(1)}%',
              style: TextStyle(
                fontSize: 11,
                color: change >= 0
                    ? Colors.green.shade700
                    : Colors.red.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: (change >= 0 ? Colors.green : Colors.red)
                .withValues(alpha: .1),
          ),
        ],
      ],
    );
  }

  Widget _newsRow(NewsItem n) {
    final color = switch (n.category) {
      'disease' => Colors.red.shade700,
      'market_price' => Colors.green.shade700,
      _ => Colors.blueGrey.shade600,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                Text(
                  [
                    if (n.source.isNotEmpty) n.source,
                    if (n.publishedDate != null) fmtDateShort(n.publishedDate),
                  ].join(' · '),
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }
}

extension on DateTime {
  bool isSameDate(DateTime other) =>
      year == other.year && month == other.month && day == other.day;
}
