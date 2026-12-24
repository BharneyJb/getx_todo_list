import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

import '../core/dates.dart';

enum RepeatUnit { day, week, month }

/// How often a todo comes back.
class Repeat extends Equatable {
  final RepeatUnit unit;

  /// Every how many days, weeks or months.
  final int every;

  /// For weeks: which days, where 1 is Monday. Sorted, and never empty.
  final List<int> weekdays;

  /// For months: which day, or the last one in months that are too short.
  final int monthDay;

  const Repeat._(this.unit, this.every, this.weekdays, this.monthDay);

  const Repeat.daily({int every = 1})
    : this._(RepeatUnit.day, every, const [], 1);

  Repeat.weekly(Iterable<int> weekdays, {int every = 1})
    : this._(RepeatUnit.week, every, weekdays.toSet().toList()..sort(), 1);

  const Repeat.monthly(int day, {int every = 1})
    : this._(RepeatUnit.month, every, const [], day);

  Repeat withEvery(int every) => Repeat._(unit, every, weekdays, monthDay);

  /// The next day after [day], which is itself one of the repeats.
  DateTime after(DateTime day) {
    switch (unit) {
      case RepeatUnit.day:
        return addDays(day, every);
      case RepeatUnit.week:
        for (final weekday in weekdays) {
          if (weekday > day.weekday) return addDays(day, weekday - day.weekday);
        }
        final monday = addDays(day, 1 - day.weekday + 7 * every);
        return addDays(monday, weekdays.first - 1);
      case RepeatUnit.month:
        return _inMonth(day.year, day.month + every);
    }
  }

  /// The first day it could fall on, starting from [day].
  DateTime from(DateTime day) {
    switch (unit) {
      case RepeatUnit.day:
        return day;
      case RepeatUnit.week:
        for (var i = 0; i < 7; i++) {
          final next = addDays(day, i);
          if (weekdays.contains(next.weekday)) return next;
        }
        return day;
      case RepeatUnit.month:
        final here = _inMonth(day.year, day.month);
        return here.isBefore(day) ? _inMonth(day.year, day.month + 1) : here;
    }
  }

  DateTime _inMonth(int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, monthDay > last ? last : monthDay);
  }

  /// Like "Every day" or "Mon, Wed and Fri".
  String get label {
    switch (unit) {
      case RepeatUnit.day:
        return every == 1 ? 'Every day' : 'Every $every days';
      case RepeatUnit.week:
        final days = switch (weekdays) {
          [1, 2, 3, 4, 5, 6, 7] => every == 1 ? 'Every day' : 'All week',
          [1, 2, 3, 4, 5] => 'Weekdays',
          [6, 7] => 'Weekends',
          [final day] when every == 1 => 'Every ${_name(day, long: true)}',
          _ => _join([for (final day in weekdays) _name(day)]),
        };
        return every == 1 ? days : '$days, every $every weeks';
      case RepeatUnit.month:
        final day = switch (monthDay) {
          1 || 21 || 31 => '${monthDay}st',
          2 || 22 => '${monthDay}nd',
          3 || 23 => '${monthDay}rd',
          _ => '${monthDay}th',
        };
        return every == 1
            ? 'Monthly on the $day'
            : 'The $day, every $every months';
    }
  }

  static String _name(int weekday, {bool long = false}) =>
      (long ? DateFormat.EEEE() : DateFormat.E()).format(
        DateTime(2024, 1, weekday),
      );

  static String _join(List<String> words) => words.length < 2
      ? words.join()
      : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';

  static Repeat? fromJson(Map<String, dynamic>? json) {
    final unit = RepeatUnit.values.asNameMap()[json?['unit']];
    if (json == null || unit == null) return null;
    return Repeat._(
      unit,
      json['every'] ?? 1,
      List<int>.from(json['weekdays'] ?? const []),
      json['monthDay'] ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
    'unit': unit.name,
    'every': every,
    if (unit == RepeatUnit.week) 'weekdays': weekdays,
    if (unit == RepeatUnit.month) 'monthDay': monthDay,
  };

  @override
  List<Object?> get props => [unit, every, weekdays, monthDay];
}
