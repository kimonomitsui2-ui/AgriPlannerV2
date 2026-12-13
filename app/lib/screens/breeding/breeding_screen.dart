import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/breeding_event.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../services/forecast.dart';
import '../../services/notifications.dart';
import '../../widgets/common.dart';
import '../../widgets/hog_icon.dart';
import '../livestock/bulk_pig_form_screen.dart';
import 'breeding_form_screen.dart';

class BreedingScreen extends StatefulWidget {
  const BreedingScreen({super.key});

  @override
  State<BreedingScreen> createState() => _BreedingScreenState();
}

class _BreedingScreenState extends State<BreedingScreen> {
  late Future<_BreedingData> _future;
  bool _addingEvent = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_BreedingData> _load() async {
    final results = await Future.wait([
      Api.instance.listPigs(all: true),
      Api.instance.listBreeding(),
    ]);
    final pigs = results[0] as List<Pig>;
    final events = results[1] as List<BreedingEvent>;
    final names = {for (final p in pigs) p.id: p.displayName};
    return _BreedingData._(
      events,
      upcomingBreeding(events: events, pigNames: names),
      names,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Breeding & Reproduction')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _addingEvent ? null : _addEvent,
        icon: const Icon(Icons.add),
        label: const Text('New event'),
      ),
      body: FutureBuilder<_BreedingData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('breeding data'),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }
          final data = snap.data!;
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _sectionTitle('Upcoming'),
                if (data.upcoming.isEmpty)
                  SectionCard(
                    child: Text(
                      'No upcoming farrowing or weaning events.',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  )
                else
                  ...data.upcoming.map(
                    (d) => Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primaryContainer,
                          child: _eventLeading(
                            d.kind,
                            Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          d.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${_kinds[d.kind] ?? d.kind} · ${d.subtitle}',
                        ),
                        trailing: _daysBadge(d.daysUntil),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                _sectionTitle('History'),
                if (data.events.isEmpty)
                  const SectionCard(
                    child: Text(
                      'No breeding events yet. Record your first mating or farrowing.',
                    ),
                  )
                else
                  ...data.events.map(
                    (e) => Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: _outcomeColor(e.outcome)
                              .withValues(alpha: .15),
                          child: _eventLeading(
                            e.eventType,
                            _outcomeColor(e.outcome),
                          ),
                        ),
                        title: Text(
                          '${data.names[e.sowPigId] ?? 'Sow'} · ${titleCase(e.eventType)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fmtDate(e.date)),
                            if (e.expectedDate != null)
                              Text('Expected ${fmtDate(e.expectedDate!)}'),
                            Text(titleCase(e.outcome)),
                          ],
                        ),
                        isThreeLine: true,
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            if (e.eventType == 'farrowing')
                              IconButton(
                                tooltip: 'Record birth (bulk add piglets)',
                                icon: const Icon(
                                  Icons.library_add_outlined,
                                  size: 20,
                                ),
                                onPressed: () async {
                                  final created = await Navigator.push<int>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => BulkPigFormScreen(
                                        initialType: 'piglet',
                                        initialBirthDate: e.date,
                                        sourceLabel:
                                            data.names[e.sowPigId] ??
                                            'Farrowing',
                                      ),
                                    ),
                                  );
                                  if (created != null &&
                                      created > 0 &&
                                      mounted) {
                                    setState(() {});
                                  }
                                },
                              ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: () async {
                                final ok = await showConfirmDialog(
                                  context,
                                  title: 'Delete event?',
                                  message: 'This cannot be undone.',
                                );
                                if (ok != true) return;
                                try {
                                  await Api.instance.deleteBreeding(e.id);
                                  await NotificationService.instance
                                      .rescheduleAll();
                                } catch (err) {
                                  if (!context.mounted) return;
                                  showAppSnack(
                                    context,
                                    'Failed to delete: $err',
                                  );
                                  return;
                                }
                                if (mounted) {
                                  setState(() {
                                    _future = _load();
                                  });
                                }
                              },
                            ),
                          ],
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

  static const _kinds = {
    'farrowing': 'Farrowing',
    'weaning': 'Weaning',
    'heat': 'Heat',
  };

  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  Widget _daysBadge(int days) {
    final color = days <= 7 ? Colors.red.shade700 : Colors.green.shade700;
    return Chip(
      label: Text(
        days <= 0
            ? 'Now'
            : days == 1
            ? '1 day'
            : '$days days',
      ),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.bold),
      backgroundColor: color.withValues(alpha: .1),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _eventLeading(String eventType, Color color) {
    final type = eventType.trim().toLowerCase();
    return switch (type) {
      'mating' => Icon(Icons.favorite, color: color),
      'heat' => Icon(Icons.local_fire_department, color: color),
      'farrowing' => PigletIcon(size: 22),
      'weaning' => Icon(Icons.child_care, color: color),
      _ => Icon(Icons.event, color: color),
    };
  }

  Color _outcomeColor(String o) {
    switch (o) {
      case 'successful':
        return Colors.green.shade700;
      case 'failed':
        return Colors.red.shade700;
      case 'completed':
        return Colors.blueGrey;
      default:
        return Colors.orange.shade800;
    }
  }

  Future<void> _addEvent() async {
    if (_addingEvent) return;
    _addingEvent = true;
    try {
      final result = await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BreedingFormScreen()),
      );
      if (result == true && mounted) {
        setState(() {
          _future = _load();
        });
      }
    } finally {
      _addingEvent = false;
      if (mounted) setState(() {});
    }
  }
}

class _BreedingData {
  _BreedingData._(this.events, this.upcoming, this.names);

  final List<BreedingEvent> events;
  final List<DueEvent> upcoming;
  final Map<String, String> names;
}
