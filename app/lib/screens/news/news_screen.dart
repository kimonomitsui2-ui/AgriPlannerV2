import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_session.dart';
import '../../core/format.dart';
import '../../core/ph_locations.dart';
import '../../models/market_price.dart';
import '../../models/news_item.dart';
import '../../services/api.dart';
import '../../services/offline_cache.dart';
import '../../widgets/common.dart';
import '../settings/settings_screen.dart';

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenData {
  final List<MarketPrice> prices;
  final List<NewsItem> news;
  const _NewsScreenData({required this.prices, required this.news});
}

class _NewsScreenState extends State<NewsScreen> {
  late Future<_NewsScreenData> _future;
  String _filter = 'all';
  bool _refreshing = false;
  bool _offline = false;
  int? _rangeDays = 30;
  String _priceCategory = 'all';
  String _scope = 'all';
  String _sort = 'newest';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_NewsScreenData> _load() async {
    try {
      final results = await Future.wait([
        Api.instance.listPrices(),
        Api.instance.listNews(),
      ]);
      final prices = results[0] as List<MarketPrice>;
      final news = results[1] as List<NewsItem>;
      try {
        await OfflineCache.instance.saveNews(prices, news);
      } catch (_) {}
      if (mounted) setState(() => _offline = false);
      return _NewsScreenData(prices: prices, news: news);
    } catch (e) {
      final cached = await OfflineCache.instance.read();
      if (cached != null) {
        if (mounted) setState(() => _offline = true);
        return _NewsScreenData(prices: cached.$1, news: cached.$2);
      }
      rethrow;
    }
  }

  Future<void> _refresh({bool force = false}) async {
    if (_refreshing) return;
    if (!Api.instance.hasLocation) return;
    setState(() => _refreshing = true);
    try {
      final result = await Api.instance.refreshNews(force: force);
      if (!mounted) return;
      final msg = result['cached'] == true
          ? 'Already up to date. Pull to force a refresh.'
          : 'Added ${result['addedNews'] ?? 0} articles'
                ' and ${result['addedPrices'] ?? 0} prices '
                '(${result['queriesFetched'] ?? 0} sources).';
      showAppSnack(context, msg);
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          'Refresh failed. Check the farm server connection.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
      if (mounted) {
        setState(() {
          _future = _load();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = AppSession.instance.farmLocation;

    return Scaffold(
      appBar: AppBar(
        title: const Text('News & Trends'),
        actions: [
          if (location.isEmpty)
            IconButton(
              icon: const Icon(Icons.place_outlined),
              tooltip: 'Set location',
              onPressed: () => _goSetLocation(),
            )
          else
            IconButton(
              icon: _refreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              tooltip: 'Refresh news',
              onPressed: _refreshing ? null : () => _refresh(),
            ),
        ],
      ),
      body: location.isEmpty
          ? _noLocation()
          : FutureBuilder<_NewsScreenData>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const PageLoader();
                }
                if (snap.hasError) {
                  return ErrorRetry(
                    message: loadFailure('news & trends'),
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
                    children: [
                      _locationBanner(location),
                      if (_offline) ...[
                        const SizedBox(height: 8),
                        _offlineBanner(),
                      ],
                      const SizedBox(height: 8),
                      _priceSection(d.prices),
                      const SizedBox(height: 20),
                      _newsSection(d.news),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _noLocation() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.location_off_outlined,
              size: 48,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              'Set your farm location',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Choose a region/province in Settings so we can localize '
              'market prices and disease alerts for you.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _goSetLocation,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Set location'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _offlineBanner() {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: Colors.amber.withValues(alpha: .15),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.cloud_off_outlined, color: Colors.amber.shade900),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Offline — showing last downloaded data. Reconnect to refresh.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _locationBanner(PhLocation location) {
    return SectionCard(
      child: Row(
        children: [
          Icon(
            Icons.place_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              location.isEmpty
                  ? 'Location not set'
                  : 'Watching: ${location.label}',
            ),
          ),
          TextButton(onPressed: _goSetLocation, child: const Text('Change')),
        ],
      ),
    );
  }

  Widget _priceSection(List<MarketPrice> prices) {
    final filtered = _filteredPrices(prices);
    final (_, change) = _latestChange(filtered);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Market prices & services',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (_priceCategory == 'market_hog_price' && change != null) ...[
              const SizedBox(width: 8),
              Chip(
                label: Text(
                  '${change >= 0 ? '?' : '?'} ${change.abs().toStringAsFixed(1)}%',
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
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in [
              ('all', 'All'),
              ('market_hog_price', 'Market hog price/kg'),
              ('medicine_price', 'Medicine price'),
              ('feed_price', 'Feed prices'),
              ('vet_pig_technician_service', 'Vet/Pig Technician service'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _priceCategory == key,
                onSelected: (_) => setState(() => _priceCategory = key),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _scope,
                decoration: const InputDecoration(
                  labelText: 'Local / National',
                ),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All locations')),
                  DropdownMenuItem(value: 'local', child: Text('Local')),
                  DropdownMenuItem(value: 'national', child: Text('National')),
                ],
                onChanged: (v) => setState(() => _scope = v ?? 'all'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _sort,
                decoration: const InputDecoration(labelText: 'Sort'),
                items: const [
                  DropdownMenuItem(value: 'newest', child: Text('Newest')),
                  DropdownMenuItem(value: 'oldest', child: Text('Oldest')),
                  DropdownMenuItem(
                    value: 'price_low',
                    child: Text('Price low-high'),
                  ),
                  DropdownMenuItem(
                    value: 'price_high',
                    child: Text('Price high-low'),
                  ),
                ],
                onChanged: (v) => setState(() => _sort = v ?? 'newest'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (days, label) in [
              (7, '7d'),
              (30, '30d'),
              (90, '90d'),
              (null, 'All'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _rangeDays == days,
                onSelected: (_) => setState(() => _rangeDays = days),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (prices.isEmpty)
          SectionCard(
            child: Text(
              'No verified price data yet. Tap refresh; no invented prices.',
              style: TextStyle(color: Colors.grey.shade700),
            ),
          )
        else if (filtered.isEmpty)
          SectionCard(
            child: Text(
              'No verified prices match this category / scope / range.',
              style: TextStyle(color: Colors.grey.shade700),
            ),
          )
        else ...[
          _priceStats(filtered),
          const SizedBox(height: 8),
          _priceList(filtered),
          if (_priceCategory == 'market_hog_price') ...[
            const SizedBox(height: 8),
            SizedBox(height: 160, child: _priceChart(filtered)),
          ],
        ],
      ],
    );
  }

  List<MarketPrice> _filteredPrices(List<MarketPrice> prices) {
    var result = _filterPricesByRange(prices).toList();
    if (_priceCategory != 'all') {
      result = result.where((p) => p.category == _priceCategory).toList();
    }
    if (_scope != 'all') {
      result = result.where((p) => p.scope == _scope).toList();
    }
    result.sort((a, b) {
      return switch (_sort) {
        'oldest' => a.date.compareTo(b.date),
        'price_low' => a.pricePerKg.compareTo(b.pricePerKg),
        'price_high' => b.pricePerKg.compareTo(a.pricePerKg),
        _ => b.date.compareTo(a.date),
      };
    });
    return result;
  }

  List<MarketPrice> _filterPricesByRange(List<MarketPrice> prices) {
    if (_rangeDays == null) return prices;
    final cutoff = DateTime.now().subtract(Duration(days: _rangeDays!));
    return prices.where((p) => !p.date.isBefore(cutoff)).toList();
  }

  (MarketPrice?, double?) _latestChange(List<MarketPrice> prices) {
    if (prices.isEmpty) return (null, null);
    final sorted = [...prices]..sort((a, b) => a.date.compareTo(b.date));
    final latest = sorted.last;
    MarketPrice? prev;
    for (var i = sorted.length - 2; i >= 0; i--) {
      if (!_sameDate(sorted[i].date, latest.date)) {
        prev = sorted[i];
        break;
      }
    }
    if (prev == null || prev.pricePerKg == 0) return (latest, null);
    final change =
        (latest.pricePerKg - prev.pricePerKg) / prev.pricePerKg * 100;
    return (latest, change);
  }

  bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _priceList(List<MarketPrice> prices) {
    String categoryLabel(String category) => switch (category) {
      'medicine_price' => 'Medicine price',
      'feed_price' => 'Feed price',
      'vet_pig_technician_service' => 'Vet/Pig Technician service',
      _ => 'Market hog price/kg',
    };
    return Column(
      children: [
        for (final p in prices.take(20))
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text(categoryLabel(p.category)),
              subtitle: Text(
                [
                  p.scope == 'national' ? 'National' : 'Local',
                  fmtDateShort(p.date),
                  if (p.source.isNotEmpty) p.source,
                ].join(' · '),
              ),
              trailing: Text(
                peso(p.pricePerKg),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
      ],
    );
  }

  Widget _priceStats(List<MarketPrice> prices) {
    final sorted = [...prices]..sort((a, b) => a.date.compareTo(b.date));
    final latest = sorted.last;
    final avg =
        sorted.fold<double>(0, (s, p) => s + p.pricePerKg) / sorted.length;
    final low = sorted.map((p) => p.pricePerKg).reduce((a, b) => a < b ? a : b);
    final high = sorted
        .map((p) => p.pricePerKg)
        .reduce((a, b) => a > b ? a : b);
    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Latest',
            value: peso(latest.pricePerKg),
            icon: Icons.trending_up,
            color: Colors.green,
          ),
        ),
        Expanded(
          child: StatTile(
            label: 'Avg',
            value: peso(avg),
            icon: Icons.show_chart,
          ),
        ),
        Expanded(
          child: StatTile(
            label: 'Range',
            value: '${peso(low)}–${peso(high)}',
            icon: Icons.stacked_line_chart,
          ),
        ),
      ],
    );
  }

  Widget _priceChart(List<MarketPrice> prices) {
    final sorted = [...prices]..sort((a, b) => a.date.compareTo(b.date));
    final first = sorted.first.date;
    final demos = sorted.length >= 40 ? sorted.length ~/ 40 : null;
    final spots = <double, FlSpot>{};
    for (var i = 0; i < sorted.length; i++) {
      final p = sorted[i];
      final days = p.date.difference(first).inDays.toDouble();
      final spot = FlSpot(days, p.pricePerKg);
      if (demos == null || i % demos == 0) spots[days] = spot;
    }
    spots[sorted.last.date.difference(first).inDays.toDouble()] = FlSpot(
      sorted.last.date.difference(first).inDays.toDouble(),
      sorted.last.pricePerKg,
    );
    final flat = spots.values.toList()..sort((a, b) => a.x.compareTo(b.x));
    final minY = flat.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    final maxY = flat.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    final range = (maxY - minY).clamp(1, double.infinity).toDouble();
    final lastDay = spotDays(prices, first);
    return LineChart(
      LineChartData(
        minY: (minY - range * 0.15).clamp(0, double.infinity).toDouble(),
        maxY: maxY + range * 0.15,
        gridData: FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 45,
              interval: range <= 20 ? 10 : (range / 4).ceilToDouble(),
              getTitlesWidget: (v, _) =>
                  Text('${v.round()}', style: const TextStyle(fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: lastDay <= 14 ? 2 : (lastDay / 5).ceilToDouble(),
              getTitlesWidget: (v, _) => Text(
                fmtDateShort(first.add(Duration(days: v.toInt()))),
                style: const TextStyle(fontSize: 9),
              ),
            ),
          ),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: flat,
            isCurved: true,
            color: Theme.of(context).colorScheme.primary,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: Theme.of(context).colorScheme.primaryContainer
                  .withAlpha(60),
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => Theme.of(context).colorScheme.surface,
            tooltipBorder: BorderSide(color: Colors.grey.shade300),
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${fmtDate(first.add(Duration(days: spot.x.toInt())))}\n'
                  '${peso(spot.y)}/kg',
                  const TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }

  double spotDays(List<MarketPrice> prices, DateTime first) => prices
      .map((p) => p.date.difference(first).inDays)
      .reduce((a, b) => a > b ? a : b)
      .toDouble();

  static const _hogTerms = [
    'hog',
    'pork',
    'pig',
    'piglet',
    'liempo',
    'asf',
    'african swine',
    'farrow',
    'baboy',
    'piggery',
    'hog raiser',
  ];

  bool _isHogNews(NewsItem n) {
    if (n.category == 'service') return true;
    final t = '${n.title} ${n.summary} ${n.category}'.toLowerCase();
    if (_hogTerms.any((term) => t.contains(term.toLowerCase()))) return true;
    return [
      'vet',
      'veterinarian',
      'veterinary',
      'technician',
      'service',
      'feed',
      'medicine',
    ].any((term) => t.contains(term));
  }

  Widget _newsSection(List<NewsItem> news) {
    final filtered = news.where(_isHogNews);
    var shown = _filter == 'all'
        ? filtered.toList()
        : filtered.where((n) => n.category == _filter).toList();
    if (_scope != 'all') {
      shown = shown.where((n) => n.scope == _scope).toList();
    }
    final date = DateTime.fromMillisecondsSinceEpoch(0);
    DateTime published(NewsItem n) => n.publishedDate ?? date;
    shown.sort((a, b) {
      return switch (_sort) {
        'oldest' => published(a).compareTo(published(b)),
        _ => published(b).compareTo(published(a)),
      };
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'News & alerts',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (_filter != 'all')
              InkWell(
                onTap: () => setState(() => _filter = 'all'),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (key, label) in [
              ('all', 'All'),
              ('market_price', 'Market'),
              ('disease', 'Disease alerts'),
              ('service', 'Services'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _filter == key,
                onSelected: (_) => setState(() => _filter = key),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          SectionCard(
            child: Text(
              _refreshing
                  ? 'Fetching the latest news…'
                  : _filter == 'all'
                  ? 'No hog news yet. Tap refresh to fetch the latest.'
                  // Whole sentences per filter. Interpolating the key (or a
                  // "disease-alert hog articles" label) produced broken
                  // word order, e.g. "No market_price hog articles yet."
                  : switch (_filter) {
                      'market_price' => 'No market-price articles yet.',
                      'disease' =>
                        'No disease-alert articles yet. Pull down to refresh.',
                      'service' => 'No verified market-service articles yet. Pull down to refresh.',
                      _ => 'No articles in this category yet.',
                    },
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ),
        for (final n in shown) _newsCard(n),
      ],
    );
  }

  Widget _newsCard(NewsItem n) {
    final color = switch (n.category) {
      'disease' => Colors.red.shade700,
      'market_price' => Colors.green.shade700,
      _ => Colors.blueGrey.shade600,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: n.url.isEmpty ? null : () => _openUrl(n.url),
        title: Text(
          n.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (n.summary.isNotEmpty)
                Text(
                  n.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Chip(
                    label: Text(switch (n.category) {
                      'disease' => 'Disease alert',
                      'market_price' => 'Market',
                      'service' => 'Service',
                      _ => 'General',
                    }, style: TextStyle(color: color, fontSize: 10)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  const SizedBox(width: 6),
                  Chip(
                    label: Text(
                      n.scope == 'national' ? 'National' : 'Local',
                      style: const TextStyle(fontSize: 10),
                    ),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        if (n.source.isNotEmpty) n.source,
                        if (n.publishedDate != null)
                          fmtDateShort(n.publishedDate),
                      ].join(' · '),
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        trailing: n.url.isEmpty
            ? null
            : const Icon(Icons.open_in_new, size: 16),
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not open link.');
    }
  }

  Future<void> _goSetLocation() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (mounted) {
      setState(() {
        _future = _load();
      });
    }
  }
}
