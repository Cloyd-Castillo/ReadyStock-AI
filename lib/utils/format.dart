// Pure-Dart formatting helpers (no Flutter imports).

import 'strings.dart';

/// Short month name in the current language, [month] from 1 to 12.
String _month(int month) => tr('month.$month');

String _time(DateTime d) {
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final suffix = d.hour >= 12 ? 'PM' : 'AM';
  return '$hour12:$minute $suffix';
}

/// "Today, 10:33 AM", "Yesterday, 4:00 PM", "Nov 23, 8:00 AM",
/// or "Aug 08, 2025, 8:30 PM" when the year differs from [now].
String formatTimestamp(DateTime local, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final day = DateTime(local.year, local.month, local.day);
  final todayDate = DateTime(current.year, current.month, current.day);
  final diff = todayDate.difference(day).inDays;

  if (diff == 0) return tr('time.today', {'time': _time(local)});
  if (diff == 1) return tr('time.yesterday', {'time': _time(local)});

  final d = local.day.toString().padLeft(2, '0');
  final base = '${_month(local.month)} $d';
  if (local.year == current.year) return '$base, ${_time(local)}';
  return '$base, ${local.year}, ${_time(local)}';
}

/// yyyy-MM-dd, the format used to store expiry dates.
String toApiDate(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-$m-$day';
}

/// dd/mm/yyyy for display in forms.
String toDisplayDate(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$day/$m/${d.year}';
}

DateTime? parseApiDate(String? value) {
  if (value == null) return null;
  final parts = value.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// "Jan 15, 2027" from a yyyy-MM-dd string.
String formatLongDate(String isoDate) {
  final parts = isoDate.split('-').map(int.parse).toList();
  return '${_month(parts[1])} ${parts[2]}, ${parts[0]}';
}

/// "Jan 2027" from a yyyy-MM-dd string.
String formatMonthYear(String isoDate) {
  final parts = isoDate.split('-').map(int.parse).toList();
  return '${_month(parts[1])} ${parts[0]}';
}
