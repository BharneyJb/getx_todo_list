import 'package:intl/intl.dart';

DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// Moves by whole calendar days, so daylight saving changes can't skew it.
DateTime addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

String dayKey(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

String describeDay(DateTime day, DateTime today) {
  if (day == addDays(today, -1)) return 'Yesterday';
  if (day == today) return 'Today';
  if (day == addDays(today, 1)) return 'Tomorrow';
  if (day.isAfter(today) && day.isBefore(addDays(today, 7))) {
    return DateFormat.EEEE().format(day);
  }
  if (day.year == today.year) return DateFormat('d MMM').format(day);
  return DateFormat('d MMM yyyy').format(day);
}

String describeTime(int minutes) =>
    DateFormat.jm().format(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60));

String count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';
