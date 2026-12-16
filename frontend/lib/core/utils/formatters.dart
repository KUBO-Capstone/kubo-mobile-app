import '../../l10n/l10n.dart';

/// "₱3,100" for whole amounts, "₱1,234.50" otherwise.
String formatPeso(num value) {
  final negative = value < 0;
  final cents = (value.abs() * 100).round();
  final whole = _groupThousands((cents ~/ 100).toString());
  final fraction = cents % 100;
  final amount = fraction == 0 ? whole : '$whole.${fraction.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}₱$amount';
}

String _groupThousands(String digits) {
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Parses a backend timestamp. SQLite's CURRENT_TIMESTAMP is UTC without a
/// zone ("2026-10-29 08:23:11"), so a bare value is read as UTC.
DateTime? parseServerTime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final text = raw.trim().replaceFirst(' ', 'T');
  final hasZone = RegExp(r'(?:[zZ]|[+-]\d{2}:?\d{2})$').hasMatch(text);
  return DateTime.tryParse(hasZone ? text : '${text}Z')?.toLocal();
}

const _monthNames = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Just now", "5m ago", "3h ago", "2d ago", "3w ago", then "Mar 2026".
String timeAgo(DateTime? date, {DateTime? now}) {
  if (date == null) return '';
  final elapsed = (now ?? DateTime.now()).difference(date);
  if (elapsed.inMinutes < 1) return tr('Just now');
  if (elapsed.inHours < 1) return tr('{n}m ago', {'n': elapsed.inMinutes});
  if (elapsed.inDays < 1) return tr('{n}h ago', {'n': elapsed.inHours});
  if (elapsed.inDays < 7) return tr('{n}d ago', {'n': elapsed.inDays});
  if (elapsed.inDays < 35) return tr('{n}w ago', {'n': elapsed.inDays ~/ 7});
  return monthYear(date);
}

/// "Mar 2026".
String monthYear(DateTime date) => '${_monthNames[date.month - 1]} ${date.year}';

const _weekdayNames = <String>['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// "3:05 PM", the clock as phones in the Philippines show it.
String clockTime(DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour:${time.minute.toString().padLeft(2, '0')} ${time.hour < 12 ? 'AM' : 'PM'}';
}

/// When a chat message was sent, in local time, the way messaging apps
/// show it on tap: "Today 3:05 PM", "Yesterday 3:05 PM", "Monday 3:05 PM"
/// within the week, "Mar 2, 3:05 PM" this year, "Mar 2, 2025, 3:05 PM"
/// before that. Empty when unknown.
String messageSentLabel(DateTime? sentAt, {DateTime? now}) {
  if (sentAt == null) return '';
  final local = sentAt.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final today = DateTime(current.year, current.month, current.day);
  final day = DateTime(local.year, local.month, local.day);
  // Whole calendar days back; DST-free in the Philippines, rounded anyway.
  final daysAgo = (today.difference(day).inHours / 24).round();
  final clock = clockTime(local);
  if (daysAgo == 0) return tr('Today {clock}', {'clock': clock});
  if (daysAgo == 1) return tr('Yesterday {clock}', {'clock': clock});
  if (daysAgo > 1 && daysAgo < 7) return '${tr(_weekdayNames[local.weekday - 1])} $clock';
  final date = '${_monthNames[local.month - 1]} ${local.day}';
  return local.year == current.year ? '$date, $clock' : '$date, ${local.year}, $clock';
}
