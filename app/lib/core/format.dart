import 'package:intl/intl.dart';

final NumberFormat _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
final NumberFormat _num = NumberFormat('#,##0.##');
final DateFormat _date = DateFormat('MMM d, yyyy');
final DateFormat _dateShort = DateFormat('MMM d');
final DateFormat _dateTime = DateFormat('MMM d, yyyy h:mm a');

String peso(num? value) => value == null ? '—' : _peso.format(value);

String numFmt(num? value) {
  if (value == null) return '—';
  if (value == value.roundToDouble()) return _num.format(value.toInt());
  return _num.format(value);
}

String kg(num? value) => '${numFmt(value)} kg';

String fmtDate(DateTime? d) => d == null ? '—' : _date.format(d);

String fmtDateShort(DateTime? d) => d == null ? '—' : _dateShort.format(d);

String fmtRange(DateTime? start, DateTime? end) {
  if (start == null || end == null) return '—';
  if (start.year == end.year && start.month == end.month) {
    return DateFormat('MMMM yyyy').format(start);
  }
  return '${_dateShort.format(start)} – ${_date.format(end)}';
}

String fmtDateTime(DateTime? d) => d == null ? '—' : _dateTime.format(d);

DateTime? parsePbDate(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final t = DateTime.tryParse(raw);
  if (t == null) return null;
  return t.toLocal();
}

String toPbDate(DateTime date) {
  final l = date.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final off = l.timeZoneOffset;
  final sign = off.isNegative ? '-' : '+';
  final h = off.inHours.abs();
  final m = (off.inMinutes.abs() % 60).toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}T${two(l.hour)}:${two(l.minute)}:${two(l.second)}$sign${two(h)}:$m';
}
