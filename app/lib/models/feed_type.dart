import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class FeedType {
  final String id;
  final String name;
  final String unit;
  final double? unitWeightKg;
  final double? unitCost;
  final String notes;

  /// Shared internet-price provenance. Farmer-entered farm records can leave
  /// these empty; `unitCost` remains valid without internet metadata.
  final String source;
  final String sourceUrl;
  final DateTime? observedAt;
  final bool shared;
  final bool verified;
  final bool isManual;

  FeedType({
    required this.id,
    required this.name,
    this.unit = 'kg',
    this.unitWeightKg,
    this.unitCost,
    this.notes = '',
    this.source = '',
    this.sourceUrl = '',
    this.observedAt,
    this.shared = false,
    this.verified = true,
    this.isManual = false,
  });

  factory FeedType.fromRecord(RecordModel r, {bool shared = false}) => FeedType(
    id: r.id,
    name: r.getStringValue('name'),
    unit: r.getStringValue('unit').isEmpty ? 'kg' : r.getStringValue('unit'),
    unitWeightKg: recNum(r, 'unitWeightKg'),
    unitCost: recNum(r, 'unitCost'),
    notes: r.getStringValue('notes'),
    source: r.getStringValue('source'),
    sourceUrl: r.getStringValue('sourceUrl'),
    observedAt: parsePbDate(r.getStringValue('observedAt')),
    shared: shared,
    verified: recBool(r, 'priceVerified') ?? recBool(r, 'verified') ?? true,
    isManual: recBool(r, 'isManual') ?? false,
  );

  Map<String, dynamic> toBody(String farmId) => {
    'farm': farmId,
    'name': name,
    'unit': unit,
    'unitWeightKg': unitWeightKg,
    'unitCost': unitCost,
    'notes': notes,
  };

  double get costPerKg {
    if (unit == 'kg') return unitCost ?? 0;
    final perUnit = unitWeightKg ?? 0;
    return perUnit <= 0 ? 0 : (unitCost ?? 0) / perUnit;
  }
}
