import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/expense.dart';
import '../../models/budget.dart';
import '../../models/pig.dart';
import '../../models/sale.dart';
import '../../services/api.dart';
import '../../services/forecast.dart';
import '../../widgets/common.dart';

// ---------------------------------------------------------------------------
// Expenses
// ---------------------------------------------------------------------------

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  late Future<List<Expense>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Expense>> _load() => Api.instance.listExpenses();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _addExpense,
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: FutureBuilder<List<Expense>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('expenses'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final expenses = snap.data!;
          if (expenses.isEmpty) {
            return const EmptyState(
              title: 'No expenses recorded',
              message: 'Tap "Add expense" to log your first expense.',
              icon: Icons.receipt_long_outlined,
            );
          }
          final total = expenses.fold<double>(0, (s, e) => s + e.amount);
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionCard(
                  child: Row(
                    children: [
                      Icon(
                        Icons.payments_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Total: ${peso(total)}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ...expenses.map(
                  (e) => Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primaryContainer,
                        child: Icon(
                          _catIcon(e.category),
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      title: Text(
                        peso(e.amount),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(titleCase(e.category)),
                          Text(fmtDate(e.date)),
                          if (e.description.isNotEmpty)
                            Text(
                              e.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => _delete(e),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  IconData _catIcon(String cat) {
    switch (cat) {
      case 'feed':
        return Icons.eco;
      case 'labor':
        return Icons.group_outlined;
      case 'veterinary':
        return Icons.local_hospital_outlined;
      case 'utilities':
        return Icons.electric_bolt_outlined;
      case 'transport':
        return Icons.local_shipping_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }

  Future<void> _addExpense() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const _ExpenseForm()),
    );
    if (result == true && mounted) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<void> _delete(Expense e) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Delete expense?',
      message: 'This cannot be undone.',
    );
    if (confirm != true) return;
    try {
      await Api.instance.deleteExpense(e.id);
    } catch (err) {
      if (mounted) showAppSnack(context, 'Failed to delete: $err');
      return;
    }
    if (mounted) {
      setState(() {
        _future = _load();
      });
    }
  }
}

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm();

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final _form = GlobalKey<FormState>();
  String _category = kExpenseCategories.first;
  DateTime _date = DateTime.now();
  late final _amount = TextEditingController();
  late final _notes = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final expense = Expense(
        id: '',
        category: _category,
        date: _date,
        amount: double.parse(_amount.text.trim()),
        description: _notes.text.trim(),
      );
      await Api.instance.saveExpense(expense, isNew: true);
      if (mounted) {
        showAppSnack(context, 'Expense recorded');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add expense')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FieldLabel('Category'),
              DropdownButtonFormField<String>(
                initialValue: _category,
                items: kExpenseCategories
                    .map(
                      (c) =>
                          DropdownMenuItem(value: c, child: Text(titleCase(c))),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              DatePickerRow(
                label: 'Date',
                value: _date,
                onChanged: (d) => setState(() => _date = d ?? _date),
              ),
              const FieldLabel('Amount'),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(prefixText: '₱ '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Amount is required';
                  }
                  final n = double.tryParse(v.trim());
                  if (n == null || n <= 0) return 'Enter a valid amount';
                  return null;
                },
              ),
              const FieldLabel('Notes'),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'e.g. Hog ration Q1 restock',
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sales
// ---------------------------------------------------------------------------

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesData {
  final List<Sale> sales;
  final List<Expense> expenses;
  final List<Pig> pigs;

  const _SalesData({
    required this.sales,
    required this.expenses,
    required this.pigs,
  });
}

class _CashPoint {
  final DateTime monthStart;
  final double income;
  final double expense;
  const _CashPoint({
    required this.monthStart,
    required this.income,
    required this.expense,
  });
}

class _SalesScreenState extends State<SalesScreen> {
  late Future<_SalesData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_SalesData> _load() async {
    final results = await Future.wait([
      Api.instance.listSales(),
      Api.instance.listExpenses(),
      Api.instance.listPigs(all: true),
    ]);
    return _SalesData(
      sales: results[0] as List<Sale>,
      expenses: results[1] as List<Expense>,
      pigs: results[2] as List<Pig>,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sales')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _addSale,
        icon: const Icon(Icons.add),
        label: const Text('Add sale'),
      ),
      body: FutureBuilder<_SalesData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('sales'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final d = snap.data!;
          final cash = _cashflow(d.sales, d.expenses);
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _summaryCard(context, d, cash),
                const SizedBox(height: 16),
                const Text(
                  'Recent sales',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (d.sales.isEmpty)
                  const EmptyState(
                    title: 'No sales recorded',
                    message: 'Tap "Add sale" to log your first sale.',
                    icon: Icons.storefront_outlined,
                  )
                else
                  ...d.sales.map(
                    (s) => _SaleCard(
                      sale: s,
                      pigLabel: _pigLabel(d.pigs, s),
                      onDelete: () => _delete(s),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _pigLabel(List<Pig> pigs, Sale s) {
    for (final p in pigs) {
      if (p.id == s.pigId) return p.displayName;
    }
    return '—';
  }

  Widget _summaryCard(
    BuildContext context,
    _SalesData d,
    List<_CashPoint> cash,
  ) {
    final thisMonth = cash.last;
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: 'Income this month',
                  value: peso(thisMonth.income),
                  icon: Icons.trending_up,
                  color: Colors.green.shade700,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  label: 'Expenses this month',
                  value: peso(thisMonth.expense),
                  icon: Icons.trending_down,
                  color: Colors.red.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Income vs expenses · last 6 months',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
          const SizedBox(height: 8),
          SizedBox(height: 160, child: _cashChart(context, cash)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            children: [
              _legend(Icons.square, Colors.green.shade700, 'Income'),
              _legend(Icons.square, Colors.red.shade700, 'Expenses'),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.payments_outlined, color: scheme.primary, size: 18),
              const SizedBox(width: 8),
              Text(
                'Total income: ${peso(d.sales.fold<double>(0, (s, x) => s + x.salePrice))}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cashChart(BuildContext context, List<_CashPoint> cash) {
    double maxY = 0;
    for (final c in cash) {
      maxY = math.max(maxY, math.max(c.income, c.expense));
    }
    final scheme = Theme.of(context).colorScheme;
    return BarChart(
      BarChartData(
        maxY: maxY <= 0 ? 1 : maxY * 1.25,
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
                if (idx < 0 || idx >= cash.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _monthShort(cash[idx].monthStart),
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
          for (var i = 0; i < cash.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: cash[i].income,
                  color: Colors.green.shade700,
                  width: 9,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(2),
                  ),
                ),
                BarChartRodData(
                  toY: cash[i].expense,
                  color: Colors.red.shade700,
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
            getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
              '${_monthLabel(cash[group.x].monthStart)}\n'
              '${rodIndex == 0 ? 'Income: ' : 'Expenses: '}${peso(rod.toY)}',
              const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ),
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

  String _monthShort(DateTime d) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][d.month - 1];

  String _monthLabel(DateTime d) => '${_monthShort(d)} ${d.year}';

  List<_CashPoint> _cashflow(List<Sale> sales, List<Expense> expenses) {
    final now = DateTime.now();
    final months = <_CashPoint>[];
    for (var i = 5; i >= 0; i--) {
      final start = DateTime(now.year, now.month - i, 1);
      // `end` is the first instant of the NEXT month and must be EXCLUSIVE.
      // With `!isAfter(end)` both bounds were inclusive, so anything stamped
      // local midnight on the 1st — exactly what DatePickerRow returns —
      // landed in this bucket AND the next one, double counting it in two
      // adjacent chart bars.
      final end = DateTime(start.year, start.month + 1, 1);
      double income = 0;
      for (final s in sales) {
        if (!s.date.isBefore(start) && s.date.isBefore(end)) {
          income += s.salePrice;
        }
      }
      double expense = 0;
      for (final e in expenses) {
        if (!e.date.isBefore(start) && e.date.isBefore(end)) {
          expense += e.amount;
        }
      }
      months.add(
        _CashPoint(monthStart: start, income: income, expense: expense),
      );
    }
    return months;
  }

  Future<void> _addSale() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const _SaleForm()),
    );
    if (result == true && mounted) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<void> _delete(Sale s) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Delete sale?',
      message: 'This cannot be undone.',
    );
    if (confirm != true) return;
    try {
      await Api.instance.deleteSale(s.id);
    } catch (err) {
      if (mounted) showAppSnack(context, 'Failed to delete: $err');
      return;
    }
    if (mounted) {
      setState(() {
        _future = _load();
      });
    }
  }
}

class _SaleCard extends StatelessWidget {
  final Sale sale;
  final String pigLabel;
  final VoidCallback onDelete;

  const _SaleCard({
    required this.sale,
    required this.pigLabel,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final perKg = sale.weightKg != null && sale.weightKg! > 0
        ? sale.salePrice / sale.weightKg!
        : null;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            Icons.storefront_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          '$pigLabel · ${peso(sale.salePrice)}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fmtDate(sale.date)),
            if (sale.weightKg != null)
              Text(
                '${numFmt(sale.weightKg!)} kg'
                '${perKg != null ? ' · ${peso(perKg)}/kg' : ''}',
              ),
            if (sale.buyer.isNotEmpty) Text('Buyer: ${sale.buyer}'),
            if (sale.notes.isNotEmpty)
              Text(sale.notes, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        isThreeLine: true,
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: onDelete,
        ),
      ),
    );
  }
}

class _SaleForm extends StatefulWidget {
  const _SaleForm();

  @override
  State<_SaleForm> createState() => _SaleFormState();
}

class _SaleFormState extends State<_SaleForm> {
  final _form = GlobalKey<FormState>();
  late Future<List<Pig>> _pigsFuture;
  String? _pigId;
  DateTime _date = DateTime.now();
  late final _price = TextEditingController();
  late final _weight = TextEditingController();
  late final _buyer = TextEditingController();
  late final _notes = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _pigsFuture = Api.instance.listPigs();
  }

  @override
  void dispose() {
    _price.dispose();
    _weight.dispose();
    _buyer.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_pigId == null) {
      showAppSnack(context, 'Choose which hog was sold');
      return;
    }
    setState(() => _busy = true);
    try {
      final sale = Sale(
        id: '',
        pigId: _pigId!,
        date: _date,
        salePrice: double.parse(_price.text.trim()),
        weightKg: _weight.text.trim().isEmpty
            ? null
            : double.parse(_weight.text.trim()),
        buyer: _buyer.text.trim(),
        notes: _notes.text.trim(),
      );
      await Api.instance.saveSale(sale, _pigId!, isNew: true);
      if (mounted) {
        showAppSnack(context, 'Sale recorded');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add sale')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FieldLabel('Hog'),
              FutureBuilder<List<Pig>>(
                future: _pigsFuture,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const PageLoader();
                  }
                  final pigs = snap.data ?? <Pig>[];
                  return DropdownButtonFormField<String>(
                    initialValue: _pigId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Select hog'),
                    items: pigs
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.displayName),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _pigId = v),
                  );
                },
              ),
              DatePickerRow(
                label: 'Sale date',
                value: _date,
                onChanged: (d) => setState(() => _date = d ?? _date),
              ),
              const FieldLabel('Price (per head / total)'),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(prefixText: '₱ '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Price is required';
                  final n = double.tryParse(v.trim());
                  if (n == null || n <= 0) return 'Enter a valid amount';
                  return null;
                },
              ),
              const FieldLabel('Weight (kg) — optional'),
              TextFormField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(hintText: 'e.g. 95'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = double.tryParse(v.trim());
                  if (n == null || n <= 0) return 'Enter a valid weight';
                  return null;
                },
              ),
              const FieldLabel('Buyer — optional'),
              TextFormField(
                controller: _buyer,
                decoration: const InputDecoration(
                  hintText: 'e.g. Local trader',
                ),
              ),
              const FieldLabel('Notes — optional'),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'e.g. Sold at ₱4,000 live',
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
// Budgets
// ---------------------------------------------------------------------------

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  late Future<(List<Budget>, List<Expense>)> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<(List<Budget>, List<Expense>)> _load() async {
    final results = await Future.wait([
      Api.instance.listBudgets(),
      Api.instance.listExpenses(),
    ]);
    return (results[0] as List<Budget>, results[1] as List<Expense>);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Budgets')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _addBudget,
        icon: const Icon(Icons.add),
        label: const Text('Add budget'),
      ),
      body: FutureBuilder<(List<Budget>, List<Expense>)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('budgets'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final budgets = snap.data!.$1;
          if (budgets.isEmpty) {
            return const EmptyState(
              title: 'No budgets',
              message: 'Tap "Add budget" to set a monthly budget.',
              icon: Icons.account_balance_wallet_outlined,
            );
          }
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: budgets.length,
              itemBuilder: (context, i) {
                return _BudgetCard(
                  budget: budgets[i],
                  expenses: snap.data!.$2,
                  onDelete: () => _deleteBudget(budgets[i].id),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _addBudget() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const _BudgetForm()),
    );
    if (result == true && mounted) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<void> _deleteBudget(String id) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Delete budget?',
      message: 'This cannot be undone.',
    );
    if (confirm != true) return;
    try {
      await Api.instance.deleteBudget(id);
    } catch (err) {
      if (mounted) showAppSnack(context, 'Failed to delete: $err');
      return;
    }
    if (mounted) {
      setState(() {
        _future = _load();
      });
    }
  }
}

class _BudgetCard extends StatelessWidget {
  final Budget budget;
  final List<Expense> expenses;
  final VoidCallback onDelete;
  const _BudgetCard({
    required this.budget,
    required this.expenses,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final f = forecastBudget(budget: budget, expenses: expenses);
    final pct = f.utilization.clamp(0.0, 1.0).toDouble();
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: f.over
              ? Colors.red.shade50
              : Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            Icons.account_balance_wallet,
            color: f.over
                ? Colors.red.shade700
                : Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          budget.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fmtRange(budget.startDate, budget.endDate)),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: pct,
              backgroundColor: Colors.grey.shade200,
              color: f.over ? Colors.red : null,
              minHeight: 6,
            ),
            const SizedBox(height: 4),
            Text(
              '${peso(f.spent)} / ${peso(budget.amount)}'
              '${f.over ? '  Over budget!' : ''}',
              style: TextStyle(
                color: f.over ? Colors.red.shade700 : Colors.grey.shade700,
                fontSize: 13,
              ),
            ),
          ],
        ),
        isThreeLine: true,
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: onDelete,
        ),
      ),
    );
  }
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm();

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final _form = GlobalKey<FormState>();
  // Null by default: seeding this with kExpenseCategories.first silently named
  // every new budget "Feed" even when the user chose nothing, and the
  // dashboard prints that name verbatim.
  String? _name;
  DateTime _start = DateTime.now();
  DateTime _end = _endOfMonth(DateTime.now());
  late final _amount = TextEditingController();
  bool _busy = false;

  static DateTime _endOfMonth(DateTime d) => DateTime(d.year, d.month + 1, 0);

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_name == null) {
      showAppSnack(context, 'Choose a name for this budget');
      return;
    }
    if (_end.isBefore(_start)) {
      showAppSnack(context, 'End date must not be before the start date');
      return;
    }
    setState(() => _busy = true);
    try {
      final budget = Budget(
        id: '',
        name: _name!,
        startDate: _start,
        endDate: _end,
        amount: double.parse(_amount.text.trim()),
      );
      await Api.instance.saveBudget(budget, isNew: true);
      if (mounted) {
        showAppSnack(context, 'Budget added');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add budget')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _name,
                // Label lives on the field itself rather than a separate
                // FieldLabel widget, so it is announced by screen readers and
                // addressable by the dropdown test helper.
                decoration: const InputDecoration(labelText: 'Name'),
                items: kExpenseCategories
                    .map(
                      (c) =>
                          DropdownMenuItem(value: c, child: Text(titleCase(c))),
                    )
                    .toList(),
                // No extra "Other" entry: kExpenseCategories already ends with
                // 'other', so adding one rendered two rows both labelled
                // "Other" that stored different values.
                onChanged: (v) {
                  if (v != null) setState(() => _name = v);
                },
                validator: (v) =>
                    v == null ? 'Choose a name for this budget' : null,
              ),
              const FieldLabel('Amount'),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(prefixText: '₱ '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Amount is required';
                  }
                  final n = double.tryParse(v.trim());
                  if (n == null || n <= 0) return 'Enter a valid amount';
                  return null;
                },
              ),
              DatePickerRow(
                label: 'Start date',
                value: _start,
                onChanged: (d) => setState(() => _start = d ?? _start),
              ),
              DatePickerRow(
                label: 'End date',
                value: _end,
                onChanged: (d) => setState(() => _end = d ?? _end),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
