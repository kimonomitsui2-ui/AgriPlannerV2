import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class HealthEvent {
  final String id;
  final String pigId;
  final DateTime date;
  final String eventType;
  final String symptom;
  final String medication;
  final double cost;

  /// Whether `cost` is an explicitly recorded PHP amount, rather than an
  /// unknown optional field saved numerically as `0`.
  final bool costKnown;

  /// What an explicitly recorded `cost` covers. `per_pig_treatment`, `package`,
  /// `course`, `event_total`, or `unknown`. Never infer per-pig per-treatment
  /// from `costKnown` alone.
  final String costScope;

  /// Optional verified prescribed schedule for projected medication.
  final String schedule; // unknown|one_time_to_target|actual_log|weekly|monthly|prescribed_frequency
  final double? frequencyPerMonth;
  final String outcome;
  final String notes;

  HealthEvent({
    required this.id,
    required this.pigId,
    required this.date,
    required this.eventType,
    this.symptom = '',
    this.medication = '',
    this.cost = 0,
    this.costKnown = false,
    this.costScope = 'unknown',
    this.schedule = 'unknown',
    this.frequencyPerMonth,
    this.outcome = '',
    this.notes = '',
  });

  factory HealthEvent.fromRecord(RecordModel r) => HealthEvent(
    id: r.id,
    pigId: r.getStringValue('pig'),
    date: parsePbDate(r.getStringValue('date')) ?? DateTime.now(),
    eventType: r.getStringValue('eventType'),
    symptom: r.getStringValue('symptom'),
    medication: r.getStringValue('medication'),
    cost: recNum0(r, 'cost'),
    costKnown: recBool(r, 'costKnown') ?? recNum0(r, 'cost') > 0,
    costScope: r.getStringValue('costScope').isEmpty
        ? 'unknown'
        : r.getStringValue('costScope'),
    schedule: r.getStringValue('schedule').isEmpty
        ? 'unknown'
        : r.getStringValue('schedule'),
    frequencyPerMonth: recNum(r, 'frequencyPerMonth'),
    outcome: r.getStringValue('outcome'),
    notes: r.getStringValue('notes'),
  );

  Map<String, dynamic> toBody(String farmId) => {
    'farm': farmId,
    'date': toPbDate(date),
    'eventType': eventType,
    'symptom': symptom,
    'medication': medication,
    'cost': cost,
    'costKnown': costKnown,
    'costScope': costScope,
    'schedule': schedule,
    'frequencyPerMonth': frequencyPerMonth,
    'outcome': outcome,
    'notes': notes,
  };
}
