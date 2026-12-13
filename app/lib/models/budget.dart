import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class Budget {
  final String id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final double amount;

  Budget({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.amount,
  });

  factory Budget.fromRecord(RecordModel r) => Budget(
    id: r.id,
    name: r.getStringValue('name'),
    startDate: parsePbDate(r.getStringValue('startDate')) ?? DateTime.now(),
    endDate: parsePbDate(r.getStringValue('endDate')) ?? DateTime.now(),
    amount: recNum0(r, 'amount'),
  );

  Map<String, dynamic> toBody(String farmId) => {
    'farm': farmId,
    'name': name,
    'startDate': toPbDate(startDate),
    'endDate': toPbDate(endDate),
    'amount': amount,
  };
}
