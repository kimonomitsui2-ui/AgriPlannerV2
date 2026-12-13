import 'package:pocketbase/pocketbase.dart';

/// Reads an optional numeric field, returning null when absent.
double? recNum(RecordModel r, String key) {
  final v = r.data[key];
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final parsed = double.tryParse(v.toString());
  return parsed;
}

/// Reads a required numeric field (missing/zero → 0).
double recNum0(RecordModel r, String key) => recNum(r, key) ?? 0;

/// Reads an optional boolean field (missing → null).
bool? recBool(RecordModel r, String key) {
  final v = r.data[key];
  if (v == null) return null;
  return v is bool ? v : v.toString() == 'true';
}
