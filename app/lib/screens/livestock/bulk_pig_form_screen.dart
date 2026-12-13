import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/pig.dart';
import '../../services/api.dart';
import '../../widgets/common.dart';

class BulkPigFormScreen extends StatefulWidget {
  final String initialType;
  final DateTime? initialBirthDate;
  final DateTime? initialAcquisitionDate;
  final String? initialPen;
  final String? initialBreed;
  final String? sourceLabel;

  const BulkPigFormScreen({
    super.key,
    this.initialType = 'piglet',
    this.initialBirthDate,
    this.initialAcquisitionDate,
    this.initialPen,
    this.initialBreed,
    this.sourceLabel,
  });

  @override
  State<BulkPigFormScreen> createState() => _BulkPigFormScreenState();
}

class _BulkPigFormScreenState extends State<BulkPigFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _count = TextEditingController(text: '5');
  late final _tagPrefix = TextEditingController(text: 'P-');
  late final _tagStart = TextEditingController(text: '1');
  late final _breed = TextEditingController(text: widget.initialBreed ?? '');
  late final _pen = TextEditingController(text: widget.initialPen ?? '');
  late final _initialWeight = TextEditingController();
  late final _targetWeight = TextEditingController();
  late final _notes = TextEditingController(
    text: widget.sourceLabel == null ? '' : 'From ${widget.sourceLabel}',
  );

  late String _pigType = widget.initialType;
  String _sexMode = 'mixed'; // female|male|mixed
  late DateTime? _birthDate = widget.initialBirthDate;
  late DateTime? _acqDate =
      widget.initialAcquisitionDate ??
      (widget.initialBirthDate == null ? DateTime.now() : null);
  bool _busy = false;
  int _total = 0;
  int _processed = 0;
  int _created = 0;
  int _failed = 0;

  @override
  void dispose() {
    _count.dispose();
    _tagPrefix.dispose();
    _tagStart.dispose();
    _breed.dispose();
    _pen.dispose();
    _initialWeight.dispose();
    _targetWeight.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _tagFor(int index) {
    final prefix = _tagPrefix.text.trim();
    final start = int.tryParse(_tagStart.text.trim()) ?? 1;
    final n = start + index;
    final width = (_tagStart.text.trim().length).clamp(2, 6);
    return '$prefix${n.toString().padLeft(width, '0')}';
  }

  List<String> _previewTags(int count) {
    final safeCount = count.clamp(0, 200);
    return List.generate(safeCount, _tagFor);
  }

  String _cleanError(Object e) {
    var text = e.toString().replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
    if (text.isEmpty) text = e.runtimeType.toString();
    if (text.length > 300) text = '${text.substring(0, 300)}...';
    return text;
  }

  Future<void> _showPartialFailureSummary(
    int created,
    int count,
    List<String> errors,
  ) async {
    if (!mounted) return;
    final failed = count - created;
    final shown = errors.take(5).toList();
    final remaining = errors.length - shown.length;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Added $created of $count hogs'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                created == 0
                    ? 'No hogs were added. $failed failed.'
                    : 'Partial success: $created created, $failed failed.',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              const Text(
                'Failed records:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              if (shown.isEmpty)
                const Text('No per-record error details were returned.')
              else
                for (final err in shown) ...[
                  Text(
                    '• $err',
                    style: const TextStyle(fontSize: 12, height: 1.35),
                  ),
                  const SizedBox(height: 4),
                ],
              if (remaining > 0)
                Text(
                  '...and $remaining more failure(s).',
                  style: const TextStyle(fontSize: 12),
                ),
              const SizedBox(height: 8),
              Text(
                created == 0 ? 'No records were lost; nothing was created.' : 'Created hogs remain saved. Review tags and retry only the failed ones.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    final count = int.parse(_count.text.trim());
    final tags = _previewTags(count);
    final tagSet = tags.map((t) => t.toLowerCase()).toSet();
    if (tagSet.length != tags.length) {
      showAppSnack(
        context,
        'Generated tags must be unique. Adjust prefix/start.',
      );
      return;
    }
    if (tags.any((t) => t.trim().isEmpty || t.trim().length > 50)) {
      showAppSnack(
        context,
        'Generated tags must be non-empty and 50 characters or fewer.',
      );
      return;
    }

    // Best-effort pre-check against existing hogs; per-record failures are
    // still collected below so a partial batch is never silently hidden.
    final reservedTags = <String>{};
    try {
      final existing = await Api.instance.listPigs(all: true);
      reservedTags.addAll(
        existing
            .map((p) => p.tag.trim().toLowerCase())
            .where((t) => t.isNotEmpty),
      );
    } catch (_) {
      // Keep going: save attempts + per-record failures are still reported.
    }
    if (!mounted) return;
    final existingConflicts = tags
        .where((t) => reservedTags.contains(t.trim().toLowerCase()))
        .toList();
    if (existingConflicts.isNotEmpty) {
      showAppSnack(
        context,
        'Tags already in use: ${existingConflicts.take(3).join(', ')}'
        '${existingConflicts.length > 3 ? '...' : ''}. Adjust prefix/start.',
      );
      return;
    }
    if (!mounted) return;

    final ok = await showConfirmDialog(
      context,
      title: 'Bulk add $count hogs?',
      message:
          'This will create $count ${titleCase(_pigType).toLowerCase()} hogs '
          '(${tags.first}${count > 1 ? ' to ${tags.last}' : ''}).',
      confirmLabel: 'Create $count hogs',
      danger: false,
    );
    if (ok != true || !mounted) return;

    setState(() {
      _busy = true;
      _total = count;
      _processed = 0;
      _created = 0;
      _failed = 0;
    });
    var created = 0;
    final errors = <String>[];
    try {
      for (var i = 0; i < count; i++) {
        final sex = switch (_sexMode) {
          'female' => 'female',
          'male' => 'male',
          _ => i.isEven ? 'female' : 'male',
        };
        final pig = Pig(
          id: '',
          tag: tags[i],
          name: '',
          breed: _breed.text.trim(),
          sex: sex,
          pigType: _pigType,
          status: 'active',
          pen: _pen.text.trim(),
          birthDate: _birthDate,
          acquisitionDate: _acqDate,
          initialWeight: double.tryParse(_initialWeight.text.trim()),
          targetWeight: double.tryParse(_targetWeight.text.trim()),
          notes: _notes.text.trim(),
        );
        try {
          await Api.instance.savePig(pig, isNew: true);
          created++;
          if (mounted) setState(() => _created = created);
        } catch (e) {
          errors.add('${tags[i]}: ${_cleanError(e)}');
          if (mounted) setState(() => _failed = errors.length);
        } finally {
          if (mounted) setState(() => _processed = i + 1);
        }
      }
      if (!mounted) return;
      if (errors.isEmpty) {
        showAppSnack(context, 'Added $created hogs.');
      } else {
        showAppSnack(
          context,
          'Added $created of $count hogs; ${count - created} failed.',
        );
        await _showPartialFailureSummary(created, count, errors);
        if (!mounted) return;
      }
      Navigator.pop(context, created);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = int.tryParse(_count.text.trim()) ?? 0;
    final preview = _previewTags(count.clamp(0, 5));
    final progressValue = _total == 0 ? 0.0 : _processed / _total;
    return Scaffold(
      appBar: AppBar(title: const Text('Bulk add hogs')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.sourceLabel != null)
                SectionCard(
                  child: Text(
                    'Source: ${widget.sourceLabel}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              const FieldLabel('How many hogs?'),
              TextFormField(
                controller: _count,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: 'e.g. 10'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  if (n == null || n < 1) return 'Enter a number (1 or more)';
                  if (n > 200) return 'Use 200 or less per batch';
                  return null;
                },
                onChanged: (_) => setState(() {}),
                enabled: !_busy,
              ),
              const FieldLabel('Type'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'piglet', label: Text('Piglet')),
                  ButtonSegment(value: 'fattening', label: Text('Fattening')),
                  ButtonSegment(value: 'breeder', label: Text('Breeder')),
                ],
                selected: {_pigType},
                onSelectionChanged: _busy
                    ? null
                    : (s) => setState(() => _pigType = s.first),
              ),
              const FieldLabel('Sex'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'mixed', label: Text('Mixed')),
                  ButtonSegment(value: 'female', label: Text('Female')),
                  ButtonSegment(value: 'male', label: Text('Male')),
                ],
                selected: {_sexMode},
                onSelectionChanged: _busy
                    ? null
                    : (s) => setState(() => _sexMode = s.first),
              ),
              const FieldLabel('Tag prefix'),
              TextFormField(
                controller: _tagPrefix,
                decoration: const InputDecoration(hintText: 'e.g. PIG-'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Tag prefix is required'
                    : null,
                onChanged: (_) => setState(() {}),
                enabled: !_busy,
              ),
              const FieldLabel('Starting number'),
              TextFormField(
                controller: _tagStart,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: 'e.g. 001'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  if (n == null || n < 0) return 'Enter a valid number';
                  return null;
                },
                onChanged: (_) => setState(() {}),
                enabled: !_busy,
              ),
              if (preview.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Tags: ${preview.join(', ')}${count > preview.length ? ', ...' : ''}',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                  ),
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
                onChanged: _busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _breed.text = v);
                      },
                decoration: const InputDecoration(hintText: 'Select breed'),
              ),
              const FieldLabel('Pen'),
              TextFormField(
                controller: _pen,
                decoration: const InputDecoration(hintText: 'e.g. Pen A1'),
                enabled: !_busy,
              ),
              DatePickerRow(
                label: 'Birth date',
                value: _birthDate,
                onChanged: _busy
                    ? (_) {}
                    : (d) => setState(() => _birthDate = d),
                allowNull: true,
              ),
              DatePickerRow(
                label: 'Acquisition date',
                value: _acqDate,
                onChanged: _busy ? (_) {} : (d) => setState(() => _acqDate = d),
                allowNull: true,
              ),
              const FieldLabel('Initial weight (kg) - optional'),
              TextFormField(
                controller: _initialWeight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(hintText: 'e.g. 8'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = double.tryParse(v.trim());
                  if (n == null || n < 0) return 'Enter a valid weight';
                  return null;
                },
                enabled: !_busy,
              ),
              const FieldLabel('Target weight (kg) - optional'),
              TextFormField(
                controller: _targetWeight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(hintText: 'e.g. 90'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = double.tryParse(v.trim());
                  if (n == null || n < 0) return 'Enter a valid weight';
                  return null;
                },
                enabled: !_busy,
              ),
              const FieldLabel('Notes'),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(hintText: 'Batch notes'),
                enabled: !_busy,
              ),
              const SizedBox(height: 16),
              if (_busy) ...[
                LinearProgressIndicator(value: progressValue),
                const SizedBox(height: 8),
                Text(
                  'Processed $_processed/$_total · Created $_created · Failed $_failed',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.library_add_outlined),
                label: Text(
                  _busy
                      ? 'Adding hogs... $_processed/$_total'
                      : 'Create $count hogs',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
