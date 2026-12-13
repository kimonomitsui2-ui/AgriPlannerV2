import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class Sale {
  final String id;
  final String pigId;
  final DateTime date;
  final double salePrice;
  final double? weightKg;
  final String buyer;
  final String notes;

  Sale({
    required this.id,
    required this.pigId,
    required this.date,
    required this.salePrice,
    this.weightKg,
    this.buyer = '',
    this.notes = '',
  });

  factory Sale.fromRecord(RecordModel r) => Sale(
    id: r.id,
    pigId: r.getStringValue('pig'),
    date: parsePbDate(r.getStringValue('date')) ?? DateTime.now(),
    salePrice: recNum0(r, 'salePrice'),
    weightKg: recNum(r, 'weightKg'),
    buyer: r.getStringValue('buyer'),
    notes: r.getStringValue('notes'),
  );

  Map<String, dynamic> toBody(String farmId, String pigId) => {
    'farm': farmId,
    'pig': pigId,
    'date': toPbDate(date),
    'salePrice': salePrice,
    'weightKg': weightKg,
    'buyer': buyer,
    'notes': notes,
  };
}
