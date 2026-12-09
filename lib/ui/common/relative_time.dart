/// "Today", "3 days ago", or a date.
library;

/// Describes [time] relative to [now] by calendar day.
String relativeDay(DateTime time, DateTime now) {
  final a = time.toLocal();
  final b = now.toLocal();
  // Counted in UTC so a daylight saving change can't shift the result.
  final days = DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 14) return '$days days ago';
  String two(int n) => '$n'.padLeft(2, '0');
  return '${a.year}-${two(a.month)}-${two(a.day)}';
}
