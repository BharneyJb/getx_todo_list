import '../core/dates.dart';
import 'cheers.dart';
import 'profile.dart';
import 'task.dart';
import 'todo.dart';

/// A moment to tell someone something.
typedef Alarm = ({DateTime time, String title, String body, bool ask});

/// How long after the last reminder to ask whether a todo is done.
const checkInAfter = Duration(hours: 1);

/// Every reminder for [todo] from [now] on. A repeating todo's go on for as
/// long as the phone will hold, so they keep coming if the app isn't opened.
List<Alarm> todoAlarms(
  Todo todo,
  Task task, {
  required DateTime now,
  required bool checkIns,
}) {
  const most = 60;
  final due = todo.due;
  if (todo.done || due == null) return const [];
  final alarms = <Alarm>[];

  void add(DateTime time, {bool ask = false}) {
    if (!time.isAfter(now)) return;
    alarms.add((
      time: time,
      title: todo.title,
      body: ask ? 'Have you done this yet?' : 'A step towards ${task.title}',
      ask: ask,
    ));
  }

  void addDay(DateTime day) {
    for (final minutes in todo.times) {
      add(_at(day, minutes));
    }
    if (checkIns && todo.times.isNotEmpty) {
      add(_at(day, todo.times.last).add(checkInAfter), ask: true);
    }
  }

  final snoozedTo = todo.snoozedTo;
  if (snoozedTo != null) {
    add(snoozedTo);
    if (checkIns) add(snoozedTo.add(checkInAfter), ask: true);
  }
  addDay(due);
  final repeat = todo.repeat;
  if (repeat != null && todo.times.isNotEmpty) {
    var day = due;
    while (alarms.length < most) {
      day = repeat.after(day);
      addDay(day);
    }
  }
  alarms.sort((a, b) => a.time.compareTo(b.time));
  // There's no need to ask if another reminder is about to come.
  return [
    for (final alarm in alarms)
      if (!alarm.ask ||
          !alarms.any(
            (other) =>
                other.time.isAfter(alarm.time) &&
                other.time.difference(alarm.time) < checkInAfter,
          ))
        alarm,
  ].take(most).toList();
}

DateTime _at(DateTime day, int minutes) =>
    DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

/// A bit of encouragement every day for two weeks.
List<Alarm> cheerAlarms(
  List<Task> tasks,
  Profile profile, {
  required DateTime now,
  required int streak,
  required bool doneToday,
}) {
  if (!profile.cheers) return const [];
  final today = dayOf(now);
  return [
    for (var i = 0; i < 14; i++)
      if (_at(addDays(today, i), profile.cheerAt) case final time
          when time.isAfter(now))
        (
          time: time,
          title: cheerTitle(profile, i),
          body: cheerFor(
            addDays(today, i),
            tasks,
            // Only sure about the streak until the end of tomorrow.
            streak: i == 0 || (i == 1 && doneToday) ? streak : 0,
          ),
          ask: false,
        ),
  ];
}

/// An evening question on each day of the next week that has todos on it.
List<Alarm> reviewAlarms(
  List<Task> tasks,
  Profile profile, {
  required DateTime now,
}) {
  if (!profile.checkIns) return const [];
  final today = dayOf(now);
  return [
    for (var i = 0; i < 7; i++)
      if (_at(addDays(today, i), profile.reviewAt) case final time
          when time.isAfter(now))
        if (_leftOn(addDays(today, i), tasks) case final left when left > 0)
          (
            time: time,
            title: left == 1 ? 'One todo left today' : '$left todos left today',
            body: 'Did you finish, or should they move to tomorrow?'
                .replaceFirst('they', left == 1 ? 'it' : 'they'),
            ask: false,
          ),
  ];
}

/// How many todos will still be waiting at the end of [day] if nothing more
/// is done.
int _leftOn(DateTime day, List<Task> tasks) => [
  for (final task in tasks)
    for (final todo in task.todos)
      if (!todo.done && _fallsOn(todo, day)) todo,
].length;

bool _fallsOn(Todo todo, DateTime day) {
  final repeat = todo.repeat;
  var due = todo.due;
  while (repeat != null && due!.isBefore(day)) {
    due = repeat.after(due);
  }
  return due == day;
}

/// The week's report, on Sunday evening.
List<Alarm> reportAlarms(
  Profile profile, {
  required DateTime now,
  required int Function(DateTime day) doneOn,
}) {
  if (!profile.weeklyReport) return const [];
  final today = dayOf(now);
  final sunday = addDays(today, 7 - today.weekday);
  int week(DateTime last) =>
      [for (var i = 0; i < 7; i++) doneOn(addDays(last, -i))]
          .fold(0, (a, b) => a + b);
  final done = week(sunday);
  return [
    for (var i = 0; i < 4; i++)
      if (_at(addDays(sunday, 7 * i), 18 * 60) case final time
          when time.isAfter(now))
        (
          time: time,
          title: 'Your week in stones',
          body: i > 0 || done == 0
              ? 'See how your week went, and what’s next.'
              : reportLine(done, week(addDays(sunday, -7))),
          ask: false,
        ),
  ];
}

/// Compares a week with the one before.
String reportLine(int done, int before) {
  final start = '${count(done, 'todo')} done this week';
  if (before == 0) return '$start. That’s a start to build on.';
  if (done > before) return '$start, ${done - before} more than last week.';
  if (done == before) return '$start, the same as last week. Steady.';
  return '$start. Last week was $before, and next week is new.';
}
