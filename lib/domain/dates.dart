/// Calendar-day arithmetic. Deadlines at a repair counter are counted in
/// days, so time of day and daylight-saving shifts must not move them.
library;

DateTime dateOnly(DateTime t) => DateTime.utc(t.year, t.month, t.day);

/// Whole calendar days from [from] to [to] (negative if [to] is earlier).
int daysBetween(DateTime from, DateTime to) =>
    dateOnly(to).difference(dateOnly(from)).inDays;

DateTime addDays(DateTime day, int days) {
  final d = dateOnly(day);
  return DateTime.utc(d.year, d.month, d.day + days);
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `7 Dec 2026`.
String formatDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

/// `7 Dec 2026, 14:05`.
String formatDateTime(DateTime t) =>
    '${formatDate(t)}, ${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';
