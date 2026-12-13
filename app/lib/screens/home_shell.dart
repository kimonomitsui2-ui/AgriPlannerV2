import 'package:flutter/material.dart';

import '../core/app_session.dart';
import '../core/l10n.dart';
import '../services/connectivity_service.dart';
import '../widgets/common.dart';
import '../widgets/hog_icon.dart';
import 'analytics/analytics_screen.dart';
import 'breeding/breeding_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'finances/finances_screen.dart';
import 'livestock/livestock_screen.dart';
import 'news/news_screen.dart';
import 'reports/reports_screen.dart';
import 'settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Per-tab recreate counter.
  ///
  /// An [IndexedStack] keeps every page mounted, so a record added on one tab
  /// stays invisible on another until something forces a reload. Bumping the
  /// counter for the tab being *entered* rebuilds just that page (re-running
  /// its `initState` and its data fetch) while leaving the other tabs' state —
  /// scroll offset, filters — untouched.
  final Map<int, int> _epochs = <int, int>{};

  int _epochOf(int tab) => _epochs[tab] ?? 0;

  void _onTabSelected(int i) {
    if (i == _index) return;
    setState(() {
      _epochs[i] = _epochOf(i) + 1;
      _index = i;
    });
  }

  @override
  void initState() {
    super.initState();
    AppSession.instance.addListener(_onSessionChange);
  }

  void _onSessionChange() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    AppSession.instance.removeListener(_onSessionChange);
    super.dispose();
  }

  Future<void> _retryConnection() async {
    final recovered = await AppSession.instance.ensureConnection();
    if (mounted) {
      showAppSnack(
        context,
        recovered
            ? 'Server connection restored.'
            : 'Cannot reach the server right now. Check your internet connection and try again.',
      );
    }
  }

  Widget _page(int tab, Widget child) => KeyedSubtree(
    key: ValueKey<Object>(tab * 1000 + _epochOf(tab)),
    child: child,
  );

  Widget _offlineBanner(BuildContext context) {
    return Material(
      color: Colors.amber.shade100,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                color: Colors.amber,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cannot reach the server right now.',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.amber,
                      ),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: _retryConnection,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Try again'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keyed per tab so the incoming page re-fetches (see _onTabSelected).
    final pages = <Widget>[
      _page(0, const DashboardScreen()),
      _page(1, const LivestockScreen()),
      _page(2, const BreedingScreen()),
      _page(3, const MoreScreen()),
    ];
    return Scaffold(
      body: ListenableBuilder(
        listenable: ConnectivityService.instance,
        builder: (context, _) => Column(
          children: [
            if (!ConnectivityService.instance.isOnline) _offlineBanner(context),
            Expanded(
              child: IndexedStack(index: _index, children: pages),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _onTabSelected,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard),
            label: L10n.tr(context, 'navHome'),
          ),
          NavigationDestination(
            icon: const HogIcon(size: 24),
            selectedIcon: const HogIcon(size: 24),
            label: L10n.tr(context, 'navLivestock'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.favorite_outline),
            selectedIcon: const Icon(Icons.favorite),
            label: L10n.tr(context, 'navBreeding'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz),
            selectedIcon: const Icon(Icons.apps),
            label: L10n.tr(context, 'navMore'),
          ),
        ],
      ),
    );
  }
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(L10n.tr(context, 'navMore'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildTile(
            context,
            'Finances & Budget',
            Icons.savings_outlined,
            () => _push(context, const FinanceSectionScreen()),
          ),
          _buildTile(
            context,
            'News & Trends',
            Icons.newspaper_outlined,
            () => _push(context, const NewsScreen()),
          ),
          _buildTile(
            context,
            'Analytics Report',
            Icons.query_stats_outlined,
            () => _push(context, const AnalyticsScreen()),
          ),
          _buildTile(
            context,
            'Reports',
            Icons.description_outlined,
            () => _push(context, const ReportsScreen()),
          ),
          _buildTile(
            context,
            L10n.tr(context, 'settings'),
            Icons.settings_outlined,
            () => _push(context, const SettingsScreen()),
          ),
          const SizedBox(height: 24),
          _buildTile(
            context,
            L10n.tr(context, 'signOut'),
            Icons.logout,
            () async {
              await AppSession.instance.logout();
            },
            danger: true,
          ),
        ],
      ),
    );
  }

  Widget _buildTile(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    final color = danger ? Theme.of(context).colorScheme.error : null;
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title, style: TextStyle(color: color)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class FinanceSectionScreen extends StatelessWidget {
  const FinanceSectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Finances & Budget')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _tile(
            context,
            'Expenses',
            Icons.receipt_long_outlined,
            const ExpensesScreen(),
          ),
          _tile(
            context,
            'Budgets',
            Icons.account_balance_wallet_outlined,
            const BudgetsScreen(),
          ),
          _tile(
            context,
            'Sales',
            Icons.storefront_outlined,
            const SalesScreen(),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, String title, IconData icon, Widget page) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, page),
      ),
    );
  }
}

void _push(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
