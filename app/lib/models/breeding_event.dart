import 'package:pocketbase/pocketbase.dart';

import '../core/constants.dart';
import '../core/format.dart';

class BreedingEvent {
  final String id;
  final String sowPigId;
  final String? boarPigId;
  final String eventType; // mating | farrowing | weaning | heat
  final DateTime date;
  final DateTime? expectedDate;
  final String outcome; // planned | successful | failed | completed
  final String notes;

  BreedingEvent({
    required this.id,
    required this.sowPigId,
    this.boarPigId,
    required this.eventType,
    required this.date,
    this.expectedDate,
    this.outcome = 'planned',
    this.notes = '',
  });

  factory BreedingEvent.fromRecord(RecordModel r) => BreedingEvent(
    id: r.id,
    sowPigId: r.getStringValue('sowPig'),
    boarPigId: r.getStringValue('boarPig').isEmpty
        ? null
        : r.getStringValue('boarPig'),
    eventType: r.getStringValue('eventType'),
    date: parsePbDate(r.getStringValue('date')) ?? DateTime.now(),
    expectedDate: parsePbDate(r.getStringValue('expectedDate')),
    outcome: r.getStringValue('outcome'),
    notes: r.getStringValue('notes'),
  );

  Map<String, dynamic> toBody(String farmId, String sowPigId) => {
    'farm': farmId,
    'sowPig': sowPigId,
    'boarPig': boarPigId,
    'eventType': eventType,
    'date': toPbDate(date),
    'expectedDate': expectedDate == null ? '' : toPbDate(expectedDate!),
    'outcome': outcome,
    'notes': notes,
  };

  /// Computes the expected next milestone date based on rules, or honours a
  /// user-provided expected date when one was saved.
  DateTime? get milestoneDate {
    switch (eventType) {
      case 'mating':
        return expectedDate ?? date.add(const Duration(days: kGestationDays));
      case 'farrowing':
        return expectedDate ?? date.add(const Duration(days: kWeaningDays));
      default:
        return expectedDate;
    }
  }
}
