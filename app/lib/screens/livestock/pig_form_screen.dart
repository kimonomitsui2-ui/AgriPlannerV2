import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';

class PigFormScreen extends StatefulWidget {
  final Pig? pig;
  const PigFormScreen({super.key, this.pig});

  @override
  State<PigFormScreen> createState() => _PigFormScreenState();
}

class _PigFormScreenState extends State<PigFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _tag = TextEditingController(text: widget.pig?.tag ?? '');
  late final _name = TextEditingController(text: widget.pig?.name ?? '');
  late final _breed = TextEditingController(text: widget.pig?.breed ?? '');
  late final _pen = TextEditingController(text: widget.pig?.pen ?? '');
  late final _initialWeight = TextEditingController(
    text: widget.pig?.initialWeight?.toString() ?? '',
  );
  late final _targetWeight = TextEditingController(
    text: widget.pig?.targetWeight?.toString() ?? '',
  );
  late final _notes = TextEditingController(text: widget.pig?.notes ?? '');

  late String _sex = widget.pig?.sex ?? 'female';
  late String _pigType = widget.pig?.pigType ?? 'fattening';
  late String _status = widget.pig?.status ?? 'active';
  late DateTime? _birthDate = widget.pig?.birthDate;
  late DateTime? _acqDate = widget.pig?.acquisitionDate;
  bool _busy = false;

  bool get _editing => widget.pig != null;
  bool get _wasDied => widget.pig?.status == 'died';

  @override
  void dispose() {
    _tag.dispose();
    _name.dispose();
    _breed.dispose();
    _pen.dispose();
    _initialWeight.dispose();
    _targetWeight.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    if (_wasDied && _status != 'died') {
      showAppSnack(context, 'Died hogs cannot have their status changed.');
      return;
    }
    setState(() => _busy = true);
    try {
      final pig = Pig(
        id: widget.pig?.id ?? '',
        tag: _tag.text.trim(),
        name: _name.text.trim(),
        breed: _breed.text.trim(),
        sex: _sex,
        pigType: _pigType,
        status: _status,
        pen: _pen.text.trim(),
        birthDate: _birthDate,
        acquisitionDate: _acqDate,
        initialWeight: double.tryParse(_initialWeight.text.trim()),
        targetWeight: double.tryParse(_targetWeight.text.trim()),
        notes: _notes.text.trim(),
      );
      await Api.instance.savePig(pig, isNew: !_editing);
      if (mounted) {
        showAppSnack(context, _editing ? 'Hog updated' : 'Hog added');
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('Hog save failed: $e');
      if (mounted) {
        // Surface the real PocketBase/validation error; a generic failure
        // leaves a new account with no actionable reason for rejected hogs.
        showAppSnack(
          context,
          'Could not ${_editing ? 'update' : 'add'} hog: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit hog' : 'Add hog')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editing)
                const FieldLabel('Status')
              else ...[
                FieldLabel('Type'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'fattening', label: Text('Fattening')),
                    ButtonSegment(value: 'breeder', label: Text('Breeder')),
                    ButtonSegment(value: 'piglet', label: Text('Piglet')),
                  ],
                  selected: {_pigType},
                  onSelectionChanged: (s) => setState(() => _pigType = s.first),
                ),
              ],
              if (_editing)
                SegmentedButton<String>(
                  segments: [
                    for (final st in kPigStatuses)
                      if (!_wasDied || st == 'died')
                        ButtonSegment(value: st, label: Text(titleCase(st))),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) {
                    final next = s.first;
                    if (_wasDied && next != 'died') return;
                    setState(() => _status = next);
                  },
                )
              else ...[
                FieldLabel('Sex'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'female', label: Text('Female')),
                    ButtonSegment(value: 'male', label: Text('Male')),
                  ],
                  selected: {_sex},
                  onSelectionChanged: (s) => setState(() => _sex = s.first),
                ),
              ],
              const FieldLabel('Ear tag / ID'),
              TextFormField(
                controller: _tag,
                decoration: const InputDecoration(hintText: 'e.g. P-001'),
                validator: (v) =>
                    v != null && v.trim().isNotEmpty ? null : 'Tag is required',
              ),
              const FieldLabel('Name (optional)'),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(hintText: 'e.g. Duroc 1'),
              ),
              const FieldLabel('Breed'),
              DropdownButtonFormField<String>(
                initialValue: _breed.text.isEmpty ? null : _breed.text,
                items: [
                  ...kPigBreeds.map(
                    (b) => DropdownMenuItem(value: b, child: Text(b)),
                  ),
                  if (_breed.text.isNotEmpty &&
                      !kPigBreeds.contains(_breed.text))
                    DropdownMenuItem(
                      value: _breed.text,
                      child: Text(_breed.text),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    _breed.text = v;
                    setState(() {});
                  }
                },
                decoration: const InputDecoration(hintText: 'Select breed'),
              ),
              FieldLabel('Pen'),
              TextFormField(
                controller: _pen,
                decoration: const InputDecoration(hintText: 'e.g. Pen A1'),
              ),
              DatePickerRow(
                label: 'Birth date',
                value: _birthDate,
                onChanged: (d) => setState(() => _birthDate = d),
                allowNull: true,
              ),
              DatePickerRow(
                label: 'Acquisition date',
                value: _acqDate,
                onChanged: (d) => setState(() => _acqDate = d),
                allowNull: true,
              ),
              const FieldLabel('Initial weight (kg)'),
              TextFormField(
                controller: _initialWeight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(hintText: 'e.g. 20'),
              ),
              FieldLabel('Target weight (kg)'),
              TextFormField(
                controller: _targetWeight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  hintText: 'e.g. 90 (market weight)',
                ),
              ),
              const FieldLabel('Notes'),
              TextFormField(
                controller: _notes,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Vaccination, history, etc.',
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
