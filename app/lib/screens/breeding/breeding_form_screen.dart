import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/breeding_event.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../services/notifications.dart';
import '../../widgets/common.dart';

class BreedingFormScreen extends StatefulWidget {
  const BreedingFormScreen({super.key});

  @override
  State<BreedingFormScreen> createState() => _BreedingFormScreenState();
}

class _BreedingFormScreenState extends State<BreedingFormScreen> {
  final _form = GlobalKey<FormState>();
  late Future<List<Pig>> _pigsFuture;
  List<Pig> _sows = [];
  List<Pig> _boars = [];

  String? _sowId;
  String? _boarId;
  String _eventType = 'mating';
  String _outcome = 'planned';
  DateTime _date = DateTime.now();
  DateTime? _expected;
  final _notes = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _pigsFuture = _loadPigs();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<List<Pig>> _loadPigs() async {
    final pigs = await Api.instance.listPigs(all: true);
    _sows = pigs
        .where(
          (p) =>
              p.sex == 'female' &&
              p.pigType == 'breeder' &&
              p.status == 'active',
        )
        .toList();
    _boars = pigs
        .where((p) => p.sex == 'male' && p.status == 'active')
        .toList();
    return pigs;
  }

  DateTime? _expectedDateFor(String type, DateTime date) {
    switch (type) {
      case 'mating':
        return date.add(const Duration(days: kGestationDays));
      case 'farrowing':
        return date.add(const Duration(days: kWeaningDays));
      default:
        return null;
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    if (_sowId == null) {
      showAppSnack(context, 'Select the sow first');
      return;
    }
    setState(() => _busy = true);
    try {
      final event = BreedingEvent(
        id: '',
        sowPigId: _sowId!,
        boarPigId: _boarId,
        eventType: _eventType,
        date: _date,
        expectedDate: _expected ?? _expectedDateFor(_eventType, _date),
        outcome: _outcome,
        notes: _notes.text.trim(),
      );
      await Api.instance.saveBreeding(event, _sowId!, isNew: true);
      await NotificationService.instance.rescheduleAll();
      if (mounted) {
        showAppSnack(context, 'Event recorded');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, saveFailure('this record'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New breeding event')),
      body: FutureBuilder<List<Pig>>(
        future: _pigsFuture,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const PageLoader();
          }
          if (snap.hasError) {
            return ErrorRetry(
              message: loadFailure('hogs'),
              onRetry: () => setState(() {
                _pigsFuture = _loadPigs();
              }),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FieldLabel('Event type'),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'mating', label: Text('Mating')),
                      ButtonSegment(
                        value: 'farrowing',
                        label: Text('Farrowing'),
                      ),
                      ButtonSegment(value: 'weaning', label: Text('Weaning')),
                      ButtonSegment(value: 'heat', label: Text('Heat')),
                    ],
                    selected: {_eventType},
                    onSelectionChanged: (s) => setState(() {
                      _eventType = s.first;
                      _expected = _expectedDateFor(_eventType, _date);
                    }),
                  ),
                  const SizedBox(height: 16),
                  const FieldLabel('Sow (female)'),
                  DropdownButtonFormField<String>(
                    initialValue: _sowId,
                    items: _sows
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              '${p.displayName} ${p.breed.isNotEmpty ? '(${p.breed})' : ''}',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _sows.isEmpty
                        ? null
                        : (v) => setState(() => _sowId = v),
                    decoration: InputDecoration(
                      hintText: 'Select sow',
                      helperText: _sows.isEmpty
                          ? 'No active breeder females. Add one under Livestock.'
                          : null,
                    ),
                  ),
                  if (_boars.isNotEmpty) ...[
                    const FieldLabel('Boar (male, optional)'),
                    DropdownButtonFormField<String>(
                      initialValue: _boarId,
                      items: [
                        const DropdownMenuItem(value: '', child: Text('None')),
                        ..._boars.map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.displayName),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(
                        () => _boarId = (v == null || v.isEmpty) ? null : v,
                      ),
                    ),
                  ],
                  DatePickerRow(
                    label: 'Date',
                    value: _date,
                    onChanged: (d) => setState(() {
                      if (d != null) {
                        _date = d;
                        _expected = _expectedDateFor(_eventType, _date);
                      }
                    }),
                  ),
                  DatePickerRow(
                    label: 'Expected due date',
                    value: _expected,
                    onChanged: (d) => setState(() => _expected = d),
                    allowNull: true,
                  ),
                  const FieldLabel('Outcome'),
                  DropdownButtonFormField<String>(
                    initialValue: _outcome,
                    items: kBreedingOutcomes
                        .map(
                          (o) => DropdownMenuItem(
                            value: o,
                            child: Text(titleCase(o)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _outcome = v);
                    },
                  ),
                  const FieldLabel('Notes'),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'e.g. natural mating, litter size, etc.',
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
          );
        },
      ),
    );
  }
}
