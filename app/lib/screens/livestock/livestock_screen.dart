import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';
import '../../widgets/hog_icon.dart';
import 'bulk_pig_form_screen.dart';
import 'pig_detail_screen.dart';
import 'pig_form_screen.dart';

class LivestockScreen extends StatefulWidget {
  /// Optional initial type filter: `fattening`, `breeder`, or `piglet`.
  final String? initialType;

  const LivestockScreen({super.key, this.initialType});

  @override
  State<LivestockScreen> createState() => _LivestockScreenState();
}

class _LivestockScreenState extends State<LivestockScreen> {
  static const _typeFilters = {'fattening', 'breeder', 'piglet'};

  late Future<List<Pig>> _future;
  late String _filter = _typeFilters.contains(widget.initialType)
      ? widget.initialType!
      : 'active';
  String _query = '';
  final _search = TextEditingController();
  List<Pig> all = [];

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<Pig>> _load() async {
    final pigs = await Api.instance.listPigs(all: true);
    all = pigs;
    return pigs;
  }

  List<Pig> _filtered(List<Pig> pigs) {
    final q = _query.trim().toLowerCase();
    return pigs.where((p) {
      final statusOk = _filter == 'all'
          ? true
          : (p.status == 'active' || p.status == 'sick');
      if (!statusOk) return false;
      if (_typeFilters.contains(_filter) &&
          p.pigType.trim().toLowerCase() != _filter) {
        return false;
      }
      if (q.isEmpty) return true;
      final hay =
          '${p.tag} ${p.name} ${p.breed} ${p.pen} ${p.pigType} ${p.status}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  String get _title => switch (_filter) {
    'all' => 'All hogs',
    'fattening' => 'Fattening hogs',
    'breeder' => 'Breeder hogs',
    'piglet' => 'Piglet hogs',
    _ => 'Active hogs',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Livestock'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _future = _load();
            }),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _addPig,
        icon: const Icon(Icons.add),
        label: const Text('Add hog'),
      ),
      body: FutureBuilder<List<Pig>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            final error = snap.error;
            return ErrorRetry(
              message: '${loadFailure('hogs')}\n$error',
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          all = snap.data!;
          final filtered = _filtered(all);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'active',
                              label: Text('Active'),
                            ),
                            ButtonSegment(value: 'all', label: Text('All')),
                            ButtonSegment(
                              value: 'fattening',
                              label: Text('Fattening'),
                            ),
                            ButtonSegment(
                              value: 'breeder',
                              label: Text('Breeder'),
                            ),
                            ButtonSegment(
                              value: 'piglet',
                              label: Text('Piglet'),
                            ),
                          ],
                          selected: {_filter},
                          showSelectedIcon: false,
                          onSelectionChanged: (s) =>
                              setState(() => _filter = s.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search tag, name, breed, pen...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.clear),
                          ),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Row(
                  children: [
                    Text(
                      '${filtered.length} ${filtered.length == 1 ? 'hog' : 'hogs'}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _bulkAdd,
                      icon: const Icon(Icons.library_add_outlined, size: 18),
                      label: const Text('Bulk add'),
                    ),
                  ],
                ),
              ),
              Expanded(child: _buildList(filtered)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildList(List<Pig> pigs) {
    if (pigs.isEmpty) {
      final searching = _query.trim().isNotEmpty;
      return EmptyState(
        title: searching
            ? 'No matching hogs'
            : (_typeFilters.contains(_filter)
                  ? 'No matching hogs'
                  : _filter == 'all'
                  ? 'No hogs recorded'
                  : 'No active hogs'),
        message: searching
            ? 'Try a different tag, name, breed, or pen.'
            : _typeFilters.contains(_filter)
            ? 'No active hogs in this category. Switch to "All" or add one.'
            : (_filter == 'all'
                  ? 'Tap "Add hog" or "Bulk add" to record hogs.'
                  : 'Switch to "All" to see sold or other hogs.'),
        iconWidget: const HogIcon(size: 48),
      );
    }

    final groups = <String, List<Pig>>{
      'fattening': [],
      'breeder': [],
      'piglet': [],
    };
    final other = <Pig>[];
    for (final p in pigs) {
      final key = p.pigType.trim().toLowerCase();
      (groups[key] ?? other).add(p);
    }

    final children = <Widget>[];
    void addSection(String key, String label) {
      final items = groups[key] ?? const <Pig>[];
      if (items.isEmpty) return;
      children.add(_sectionHeader(key, label, items.length));
      for (final p in items) {
        children.add(_pigCard(p));
      }
      children.add(const SizedBox(height: 8));
    }

    addSection('fattening', 'Fattening');
    addSection('breeder', 'Breeder');
    addSection('piglet', 'Piglet');
    if (other.isNotEmpty) {
      children.add(_sectionHeader('other', 'Other', other.length));
      for (final p in other) {
        children.add(_pigCard(p));
      }
    }

    return RefreshIndicator(
      onRefresh: () async => setState(() {
        _future = _load();
      }),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: children,
      ),
    );
  }

  Widget _sectionHeader(String key, String label, int count) {
    final icon = switch (key) {
      'piglet' => const PigletIcon(size: 20),
      'breeder' => const Icon(Icons.favorite, size: 19, color: kPinkHogColor),
      _ => const HogIcon(size: 20),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
      child: Row(
        children: [
          icon,
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: kSeedColor.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: kSeedColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pigCard(Pig p) {
    final isSick = p.status == 'sick';
    final pigType = p.pigType.trim().toLowerCase();
    // Same card layout for every status; only the accent colour changes.
    final accent = isSick ? const Color(0xFFD84315) : kSeedColor;
    final accentSoft = kSeedColor.withValues(alpha: .12);
    final accentChip = isSick
        ? const Color(0xFFFFE6D5)
        : kSeedColor.withValues(alpha: .12);
    final Widget typeIcon = switch (pigType) {
      'piglet' => const PigletIcon(size: 24),
      _ => const HogIcon(size: 24),
    };
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      color: _cardColorFor(p),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: accentSoft,
          child: typeIcon,
        ),
        title: Text(
          p.displayName,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${titleCase(p.pigType)}'
            '${p.breed.isNotEmpty ? ' • ${p.breed}' : ''}'
            '${p.pen.isNotEmpty ? ' • Pen ${p.pen}' : ''}'
            '${p.initialWeight != null ? ' • ${kg(p.initialWeight!)}' : ''}',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade800,
              height: 1.3,
            ),
          ),
        ),
        trailing: Container(
          margin: const EdgeInsets.only(left: 8, top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: accentChip,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            titleCase(p.status.isEmpty ? 'active' : p.status),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
        ),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PigDetailScreen(pig: p)),
          );
          if (mounted) {
            setState(() {
              _future = _load();
            });
          }
        },
      ),
    );
  }

  Color _cardColorFor(Pig p) {
    final s = p.status.trim().toLowerCase();
    return switch (s) {
      'died' => Colors.red.shade50,
      'sold' => Colors.yellow.shade50,
      // Light orange tint (not yellow): peach/orange hue with visible border/text cues.
      'sick' => const Color(0xFFFFF1E8),
      _ => Colors.green.shade50,
    };
  }

  Future<void> _addPig() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const HogIcon(size: 24),
              title: const Text('Add one hog'),
              subtitle: const Text('Record a single hog'),
              onTap: () => Navigator.pop(ctx, 'single'),
            ),
            ListTile(
              leading: const Icon(Icons.library_add_outlined),
              title: const Text('Bulk add hogs'),
              subtitle: const Text('Buy piglets / record a batch at once'),
              onTap: () => Navigator.pop(ctx, 'bulk'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    final created = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => action == 'bulk'
            ? const BulkPigFormScreen()
            : const PigFormScreen(),
      ),
    );
    if (created == true || (created is int && created > 0)) {
      if (mounted) {
        setState(() {
          _future = _load();
        });
      }
    }
  }

  Future<void> _bulkAdd() async {
    final created = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const BulkPigFormScreen()),
    );
    if ((created ?? 0) > 0 && mounted) {
      setState(() {
        _future = _load();
      });
    }
  }
}
