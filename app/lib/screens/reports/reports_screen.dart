import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'dart:io';

import '../../core/format.dart';
import '../../core/web_download.dart';
import '../../models/expense.dart';
import '../../models/feed_type.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late Future<_ReportData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_ReportData> _load() async {
    final results = await Future.wait([
      Api.instance.listPigs(all: true),
      Api.instance.listFeeds(),
      Api.instance.listExpenses(),
    ]);
    return _ReportData(
      pigs: results[0] as List<Pig>,
      feeds: results[1] as List<FeedType>,
      expenses: results[2] as List<Expense>,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            tooltip: 'Export CSV',
            onPressed: () async {
              final data = await _load();
              await _export(data);
            },
          ),
        ],
      ),
      body: FutureBuilder<_ReportData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('report data'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final d = snap.data!;
          final active = d.pigs.where((p) => p.status == 'active').length;
          final sold = d.pigs.where((p) => p.status == 'sold').length;
          final died = d.pigs.where((p) => p.status == 'died').length;
          final totalExpense = d.expenses.fold<double>(
            0,
            (s, e) => s + e.amount,
          );

          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _grid(context, [
                  ('Total hogs', '${d.pigs.length}', Icons.savings_outlined),
                  ('Active', '$active', Icons.check_circle_outline),
                  ('Sold', '$sold', Icons.price_change_outlined),
                  ('Died', '$died', Icons.cancel_outlined),
                ]),
                const SizedBox(height: 16),
                _sectionTitle(context, 'Hogs by status'),
                _barList([
                  ('Active', active.toDouble(), Colors.green),
                  ('Sold', sold.toDouble(), Colors.blueGrey),
                  ('Died', died.toDouble(), Colors.red),
                ]),
                const SizedBox(height: 16),
                _sectionTitle(context, 'Expenses by category'),
                if (d.expenses.isEmpty)
                  SectionCard(
                    child: Text(
                      'No expenses recorded.',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  )
                else ...[
                  SizedBox(height: 160, child: _expensePie(d.expenses)),
                  const SizedBox(height: 8),
                  Text(
                    'Total expenses: ${peso(totalExpense)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _grid(BuildContext context, List<(String, String, IconData)> items) {
    return Row(
      children: [
        for (final (label, value, icon) in items)
          Expanded(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Icon(icon, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  Widget _barList(List<(String, double, Color)> rows) {
    final max = rows.map((r) => r.$2).fold(0.0, (a, b) => a > b ? a : b);
    return SectionCard(
      child: Column(
        children: [
          for (final (label, value, color) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(width: 70, child: Text(label)),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: max <= 0 ? 0 : value / max,
                        minHeight: 12,
                        backgroundColor: Colors.grey.shade200,
                        color: color,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      value.toStringAsFixed(0),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _expensePie(List<Expense> expenses) {
    final totals = <String, double>{};
    for (final e in expenses) {
      totals[e.category] = (totals[e.category] ?? 0) + e.amount;
    }
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    const palette = [
      Color(0xFF4CAF50),
      Color(0xFF2196F3),
      Color(0xFFFF9800),
      Color(0xFF9C27B0),
      Color(0xFFF44336),
      Color(0xFF009688),
      Color(0xFF795548),
    ];
    final sum = entries.fold<double>(0, (s, e) => s + e.value);
    return PieChart(
      PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 40,
        sections: [
          for (var i = 0; i < entries.length; i++)
            PieChartSectionData(
              value: entries[i].value,
              title: '${(entries[i].value / sum * 100).toStringAsFixed(0)}%',
              color: palette[i % palette.length],
              radius: 46,
              titleStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  String _csvCell(Object? value) {
    var s = value?.toString() ?? '';
    if ((s == '') && (value is String)) return '""';
    if (RegExp(r'^[=+\-@\t\r\n]').hasMatch(s)) {
      s = "'$s";
    }
    if (s.contains(',') ||
        s.contains('"') ||
        s.contains('\n') ||
        s.contains('\r')) {
      s = '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  String _csvNum(num? v) => v == null ? '' : v.toString();

  Future<void> _export(_ReportData d) async {
    try {
      String csv = 'AGRI PLANNER EXPORT\n\n';

      csv += '=== PIGS ===\n';
      csv += 'Tag,Name,Type,Sex,Status,Breed,Pen,InitialWeight(kg),TargetWeight(kg),BirthDate,Acquired\n';
      for (final p in d.pigs) {
        csv +=
            '${[_csvCell(p.tag), _csvCell(p.name), _csvCell(p.pigType), _csvCell(p.sex), _csvCell(p.status), _csvCell(p.breed), _csvCell(p.pen), _csvNum(p.initialWeight), _csvNum(p.targetWeight), _csvCell(fmtDate(p.birthDate)), _csvCell(fmtDate(p.acquisitionDate))].join(',')}\n';
      }

      csv += '\n=== EXPENSES ===\n';
      csv += 'Date,Category,Amount,Notes\n';
      for (final e in d.expenses) {
        csv +=
            '${[_csvCell(fmtDate(e.date)), _csvCell(e.category), _csvNum(e.amount), _csvCell(e.description)].join(',')}\n';
      }

      final now = DateTime.now();
      final shareName =
          'agri_planner_report_${now.year}${now.month}_${now.day}.csv';

      if (kIsWeb) {
        downloadTextFile(csv, shareName);
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/agri_planner_report.csv');
        await file.writeAsString(csv, encoding: utf8);
        final xfile = XFile.fromData(
          await file.readAsBytes(),
          name: shareName,
          mimeType: 'text/csv',
        );
        await SharePlus.instance.share(ShareParams(files: [xfile]));
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          'Export failed. Check the farm server connection.',
        );
      }
    }
  }
}

class _ReportData {
  final List<Pig> pigs;
  final List<FeedType> feeds;
  final List<Expense> expenses;

  const _ReportData({
    required this.pigs,
    required this.feeds,
    required this.expenses,
  });
}
