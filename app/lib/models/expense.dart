import 'package:pocketbase/pocketbase.dart';

import '../core/format.dart';
import 'record_utils.dart';

class Expense {
  final String id;
  final DateTime date;
  final String category;
  final double amount;
  final String description;

  Expense({
    required this.id,
    required this.date,
    required this.category,
    required this.amount,
    this.description = '',
  });

  factory Expense.fromRecord(RecordModel r) => Expense(
    id: r.id,
    date: parsePbDate(r.getStringValue('date')) ?? DateTime.now(),
    category: r.getStringValue('category'),
    amount: recNum0(r, 'amount'),
    description: r.getStringValue('description'),
  );

  Map<String, dynamic> toBody(String farmId) => {
    'farm': farmId,
    'date': toPbDate(date),
    'category': category,
    'amount': amount,
    'description': description,
  };
}
