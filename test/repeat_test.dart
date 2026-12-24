import 'package:flutter_test/flutter_test.dart';
import 'package:getx_todo_list/app/data/alarms.dart';
import 'package:getx_todo_list/app/data/category.dart';
import 'package:getx_todo_list/app/data/cheers.dart';
import 'package:getx_todo_list/app/data/profile.dart';
import 'package:getx_todo_list/app/data/repeat.dart';
import 'package:getx_todo_list/app/data/task.dart';
import 'package:getx_todo_list/app/data/todo.dart';

import 'support.dart';

void main() {
  DateTime dec(int day, [int hour = 0, int minute = 0]) =>
      DateTime(2026, 12, day, hour, minute);

  group('repeats', () {
    /// The first [n] days, starting from the first possible one.
    List<DateTime> days(Repeat repeat, DateTime start, int n) {
      final days = [repeat.from(start)];
      while (days.length < n) {
        days.add(repeat.after(days.last));
      }
      return days;
    }

    test('every few days', () {
      expect(days(const Repeat.daily(every: 3), dec(23), 3), [
        dec(23),
        dec(26),
        dec(29),
      ]);
    });

    test('on chosen weekdays', () {
      expect(days(Repeat.weekly([5, 1]), dec(23), 4), [
        dec(25),
        dec(28),
        DateTime(2027),
        DateTime(2027, 1, 4),
      ]);
      expect(days(Repeat.weekly([1, 3], every: 2), dec(21), 4), [
        dec(21),
        dec(23),
        DateTime(2027, 1, 4),
        DateTime(2027, 1, 6),
      ]);
    });

    test('monthly, without drifting after a short month', () {
      expect(days(const Repeat.monthly(31), DateTime(2027, 1, 31), 4), [
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 31),
        DateTime(2027, 4, 30),
      ]);
      expect(const Repeat.monthly(5).from(testToday), DateTime(2027, 1, 5));
    });

    test('are described and saved', () {
      for (final (repeat, label) in [
        (const Repeat.daily(), 'Every day'),
        (const Repeat.daily(every: 2), 'Every 2 days'),
        (Repeat.weekly([1, 2, 3, 4, 5]), 'Weekdays'),
        (Repeat.weekly([3]), 'Every Wednesday'),
        (Repeat.weekly([5, 1, 3]), 'Mon, Wed and Fri'),
        (Repeat.weekly([2], every: 2), 'Tue, every 2 weeks'),
        (const Repeat.monthly(31), 'Monthly on the 31st'),
      ]) {
        expect(repeat.label, label);
        expect(Repeat.fromJson(repeat.toJson()), repeat);
      }
    });
  });

  group('alarms', () {
    const task = Task(id: 1, title: 'Get fit', icon: 6, color: 0);
    List<Alarm> alarms(Todo todo, {bool checkIns = true}) =>
        todoAlarms(todo, task, now: testNow, checkIns: checkIns);

    test('ask an hour after the last reminder of the day', () {
      final found = alarms(
        Todo.create('Walk', due: testToday, times: [540, 720, 1080]),
      );
      expect(
        [for (final alarm in found) (alarm.time, alarm.ask)],
        [(dec(23, 12), false), (dec(23, 18), false), (dec(23, 19), true)],
      );
    });

    test('keep coming for a missed habit', () {
      final found = alarms(
        Todo.create(
          'Walk',
          due: dec(20),
          remindAt: 540,
          repeat: const Repeat.daily(),
        ),
        checkIns: false,
      );
      expect(found.first.time, dec(24, 9));
      expect(found, hasLength(60));
    });

    test('do not ask when another reminder is close', () {
      final found = alarms(
        Todo.create('Walk', due: testToday, times: [630]).snoozed(dec(23, 11)),
      );
      expect(
        [for (final alarm in found) (alarm.time, alarm.ask)],
        [(dec(23, 10, 30), false), (dec(23, 11), false), (dec(23, 12), true)],
      );
    });

    test('are empty without a time, or once done', () {
      expect(alarms(Todo.create('Walk', due: testToday)), isEmpty);
      final done = Todo.create('Walk', due: testToday, remindAt: 900);
      expect(alarms(done.completed(testNow)), isEmpty);
    });

    test('review each evening that still has todos', () {
      final found = reviewAlarms(
        [
          task.withTodos([
            Todo.create('A', due: testToday),
            Todo.create('B', due: testToday),
            Todo.create(
              'C',
              due: dec(25),
              repeat: const Repeat.daily(every: 2),
            ),
          ]),
        ],
        const Profile(),
        now: testNow,
      );
      expect(
        [for (final alarm in found) (alarm.time, alarm.title)],
        [
          (dec(23, 20), '2 todos left today'),
          (dec(25, 20), 'One todo left today'),
          (dec(27, 20), 'One todo left today'),
          (dec(29, 20), 'One todo left today'),
        ],
      );
    });

    test('report on Sundays, with numbers only for this week', () {
      final found = reportAlarms(
        const Profile(),
        now: testNow,
        doneOn: (day) => day == testToday ? 5 : (day == dec(15) ? 2 : 0),
      );
      expect(found, hasLength(4));
      expect(found.first.time, dec(27, 18));
      expect(
        found.first.body,
        '5 todos done this week, 3 more than last week.',
      );
      expect(found.last.body, isNot(contains('5')));
    });

    test('can all be turned off', () {
      const off = Profile(cheers: false, checkIns: false, weeklyReport: false);
      expect(
        cheerAlarms([], off, now: testNow, streak: 0, doneToday: false),
        isEmpty,
      );
      expect(reviewAlarms([task], off, now: testNow), isEmpty);
      expect(reportAlarms(off, now: testNow, doneOn: (_) => 1), isEmpty);
    });
  });

  test('encouragement varies, and only promises a streak it is sure of', () {
    final tasks = [
      for (final category in TaskCategory.values)
        Task(
          id: category.index,
          title: category.label,
          icon: 1,
          color: 0,
          category: category,
        ),
    ];
    final found = cheerAlarms(
      tasks,
      const Profile(name: 'Ada'),
      now: testNow,
      streak: 4,
      doneToday: true,
    );
    // Today's time has passed.
    expect(found.first.time, dec(24, 8));
    expect(found.first.body, startsWith('4 days in a row'));
    final rest = [for (final alarm in found.skip(1)) alarm.body];
    expect(rest.where((body) => body.contains('in a row')), isEmpty);
    for (var i = 1; i < rest.length; i++) {
      expect(rest[i], isNot(rest[i - 1]));
    }
    expect(cheerFor(testToday, const [], streak: 0), isNotEmpty);
  });
}
