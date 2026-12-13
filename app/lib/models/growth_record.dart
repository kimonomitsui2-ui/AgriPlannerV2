import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';

class GrowthRecord {
  final String id;
  final String pigId;
  final DateTime date;
  final double weight;
  final String notes;

  GrowthRecord({
    required this.id,
    required this.pigId,
    required this.date,
    required this.weight,
    this.notes = '',
  });

  factory GrowthRecord.fromRecord(RecordModel r) {
    return GrowthRecord(
      id: r.id,
      pigId: r.getStringValue('pig'),
      date: parsePbDate(r.getStringValue('date')) ?? DateTime.now(),
      weight: r.getDoubleValue('weight'),
      notes: r.getStringValue('notes'),
    );
  }

  Map<String, dynamic> toBody(String farmId, String pigId) => {
    'farm': farmId,
    'pig': pigId,
    'date': toPbDate(date),
    'weight': weight,
    'notes': notes,
  };
}
