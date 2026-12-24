import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:getx_todo_list/app/core/dates.dart';
import 'package:getx_todo_list/app/data/planner.dart';
import 'package:getx_todo_list/app/data/profile.dart';
import 'package:getx_todo_list/app/data/task.dart';
import 'package:getx_todo_list/app/data/todo.dart';

import 'support.dart';

void main() {
  Task task(
    int todos, {
    int? deadline,
    TaskPriority priority = TaskPriority.normal,
  }) => Task(
    id: newId(),
    title: 'Task',
    icon: 1,
    color: 0,
    deadline: deadline == null ? null : addDays(testToday, deadline),
    priority: priority,
    todos: [for (var i = 0; i < todos; i++) Todo.create('$i')],
  );

  /// Plans with many different seeds, so a rule can't pass by luck.
  void everyPlan(
    List<Task> tasks,
    void Function(List<PlannedTodo> plan) check, {
    Profile profile = const Profile(),
    DateTime? now,
  }) {
    for (var seed = 0; seed < 200; seed++) {
      check(
        Planner(
          now: now ?? testNow,
          profile: profile,
          tasks: tasks,
          random: Random(seed),
        ).plan(tasks),
      );
    }
  }

  Map<DateTime, int> perDay(List<PlannedTodo> plan) {
    final days = <DateTime, int>{};
    for (final item in plan) {
      days.update(dayOf(item.time), (n) => n + 1, ifAbsent: () => 1);
    }
    return days;
  }

  test('stays in the future, inside the chosen hours', () {
    everyPlan([task(6), task(4)], (plan) {
      expect(plan, hasLength(10));
      for (final (task: _, todo: _, :time) in plan) {
        expect(time.isAfter(testNow), isTrue);
        final minutes = time.hour * 60 + time.minute;
        expect(minutes, inInclusiveRange(9 * 60, 20 * 60));
      }
    });
  });

  test('keeps to the daily goal when there is no deadline', () {
    everyPlan([task(25)], (plan) {
      expect(perDay(plan).values.reduce(max), lessThanOrEqualTo(3));
    });
  });

  test('never misses a deadline, and shares out the extra', () {
    everyPlan([task(12, deadline: 2)], (plan) {
      expect(perDay(plan), {
        for (var i = 0; i < 3; i++) addDays(testToday, i): 4,
      });
    });
  });

  test('puts late tasks today or tomorrow', () {
    everyPlan([task(2, deadline: -3)], (plan) {
      for (final item in plan) {
        expect(item.time.isBefore(addDays(testToday, 2)), isTrue);
      }
    });
  });

  test('keeps the todos of a task in order, and apart', () {
    everyPlan([task(5)], (plan) {
      expect(plan.map((item) => item.todo.title), ['0', '1', '2', '3', '4']);
      for (var i = 1; i < plan.length; i++) {
        final gap = plan[i].time.difference(plan[i - 1].time);
        expect(gap.inMinutes, greaterThanOrEqualTo(45));
      }
    });
  });

  test('skips weekends if asked', () {
    everyPlan([task(8)], (plan) {
      for (final item in plan) {
        expect(item.time.weekday, lessThan(DateTime.saturday));
      }
    }, profile: const Profile(planWeekends: false));
  });

  test('uses the weekend when the deadline leaves nothing else', () {
    final saturday = DateTime(2026, 12, 26, 10);
    final due = Task(
      id: 1,
      title: 'Task',
      icon: 1,
      color: 0,
      deadline: DateTime(2026, 12, 27),
      todos: [Todo.create('A')],
    );
    everyPlan(
      [due],
      (plan) => expect(plan, hasLength(1)),
      profile: const Profile(planWeekends: false),
      now: saturday,
    );
  });

  test('starts tomorrow once the day is over', () {
    everyPlan(
      [task(3)],
      (plan) => expect(dayOf(plan.first.time).isAfter(testToday), isTrue),
      now: DateTime(2026, 12, 23, 21),
    );
  });

  test('works around what is already planned', () {
    final busy = task(0).withTodos([
      for (var i = 0; i < 3; i++)
        Todo.create('Busy $i', due: testToday, remindAt: 720),
    ]);
    everyPlan([busy, task(4)], (plan) {
      expect(plan, hasLength(4));
      expect(perDay(plan).containsKey(testToday), isFalse);
    });
  });

  test('plans missed todos again but leaves finished ones', () {
    final late = Todo.create('Late', due: addDays(testToday, -1));
    final done = Todo.create('Done').completed(testNow);
    everyPlan([
      task(0).withTodos([late, done]),
    ], (plan) => expect(plan.single.todo, late));
  });

  test('picks deadlines that suit the priority', () {
    for (var seed = 0; seed < 100; seed++) {
      int days(TaskPriority priority) => Planner(
        now: testNow,
        profile: const Profile(),
        tasks: const [],
        random: Random(seed),
      ).pickDeadline(priority).difference(testToday).inDays;
      expect(days(TaskPriority.urgent), inInclusiveRange(2, 5));
      expect(days(TaskPriority.normal), inInclusiveRange(5, 21));
      expect(days(TaskPriority.relaxed), inInclusiveRange(14, 42));
    }
  });
}
