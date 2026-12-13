import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/health_event.dart';
import '../../services/api.dart';
import '../../services/notifications.dart';
import '../../widgets/common.dart';

class HealthFormScreen extends StatefulWidget {
  final String pigId;
  final String pigLabel;

  const HealthFormScreen({
    super.key,
    required this.pigId,
    required this.pigLabel,
  });

  @override
  State<HealthFormScreen> createState() => _HealthFormScreenState();
}

class _HealthFormScreenState extends State<HealthFormScreen> {
  final _form = GlobalKey<FormState>();
  String _eventType = kHealthEventTypes.first;
  String _outcome = kHealthOutcomes.first;
  String _schedule = 'unknown';
  String _costScope = 'per_pig_treatment';
  DateTime _date = DateTime.now();
  late final _symptom = TextEditingController();
  late final _medication = TextEditingController();
  late final _cost = TextEditingController();
  late final _frequency = TextEditingController();
  late final _notes = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _symptom.dispose();
    _medication.dispose();
    _cost.dispose();
    _frequency.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_outcome == 'died') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Confirm Died'),
            content: Text(
              'Are you sure ${widget.pigLabel} has died? '
              'This cannot be changed back to active.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirm died'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      final costText = _cost.text.trim();
      final costKnown = costText.isNotEmpty;
      final frequencyText = _frequency.text.trim();
      final event = HealthEvent(
        id: '',
        pigId: widget.pigId,
        date: _date,
        eventType: _eventType,
        symptom: _symptom.text.trim(),
        medication: _medication.text.trim(),
        cost: costKnown ? double.parse(costText) : 0,
        costKnown: costKnown,
        costScope: costKnown ? _costScope : 'unknown',
        schedule: _schedule,
        frequencyPerMonth: frequencyText.isEmpty
            ? null
            : double.tryParse(frequencyText),
        outcome: _outcome,
        notes: _notes.text.trim(),
      );
      await Api.instance.saveHealth(event, widget.pigId, isNew: true);
      await NotificationService.instance.rescheduleAll();
      if (mounted) {
        showAppSnack(context, 'Health record added');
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
      appBar: AppBar(title: const Text('Add health record')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.pigLabel,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Event type',
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const FieldLabel('Event type'),
              DropdownButtonFormField<String>(
                initialValue: _eventType,
                items: kHealthEventTypes
                    .map(
                      (t) =>
                          DropdownMenuItem(value: t, child: Text(titleCase(t))),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _eventType = v);
                },
              ),
              DatePickerRow(
                label: 'Date',
                value: _date,
                onChanged: (d) => setState(() => _date = d ?? _date),
              ),
              const FieldLabel('Symptom / description — optional'),
              TextFormField(
                controller: _symptom,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'e.g. Coughing, off-feed',
                ),
              ),
              const FieldLabel('Medication / treatment — optional'),
              TextFormField(
                controller: _medication,
                decoration: const InputDecoration(
                  hintText: 'e.g. Oxytetracycline',
                ),
              ),
              const FieldLabel('Recorded cost (₱) — optional'),
              TextFormField(
                controller: _cost,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(prefixText: '₱ '),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = double.tryParse(v.trim());
                  if (n == null || n < 0) return 'Enter a valid amount';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const FieldLabel('Cost scope'),
              DropdownButtonFormField<String>(
                initialValue: _costScope,
                items: const [
                  DropdownMenuItem(
                    value: 'per_pig_treatment',
                    child: Text('Per pig per treatment'),
                  ),
                  DropdownMenuItem(value: 'package', child: Text('Package')),
                  DropdownMenuItem(value: 'course', child: Text('Course')),
                  DropdownMenuItem(
                    value: 'event_total',
                    child: Text('Event total'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _costScope = v);
                },
              ),
              const SizedBox(height: 12),
              const FieldLabel('Medication schedule — optional'),
              DropdownButtonFormField<String>(
                initialValue: _schedule,
                items: const [
                  DropdownMenuItem(value: 'unknown', child: Text('Unknown')),
                  DropdownMenuItem(
                    value: 'one_time_to_target',
                    child: Text('One-time to target'),
                  ),
                  DropdownMenuItem(
                    value: 'actual_log',
                    child: Text('Actual log'),
                  ),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  DropdownMenuItem(
                    value: 'prescribed_frequency',
                    child: Text('Prescribed frequency'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _schedule = v);
                },
              ),
              if (_schedule == 'weekly' ||
                  _schedule == 'monthly' ||
                  _schedule == 'prescribed_frequency' ||
                  _schedule == 'actual_log') ...[
                const SizedBox(height: 12),
                const FieldLabel('Frequency per month — optional'),
                TextFormField(
                  controller: _frequency,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = double.tryParse(v.trim());
                    if (n == null || n < 0) return 'Enter a valid frequency';
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 12),
              const FieldLabel('Outcome'),
              DropdownButtonFormField<String>(
                initialValue: _outcome,
                items: kHealthOutcomes
                    .map(
                      (o) =>
                          DropdownMenuItem(value: o, child: Text(titleCase(o))),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _outcome = v);
                },
              ),
              const FieldLabel('Notes — optional'),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Vet advice, follow-up',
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
