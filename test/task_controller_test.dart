import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/controllers/profile_controller.dart';
import 'package:getx_todo_list/app/controllers/task_controller.dart';
import 'package:getx_todo_list/app/core/dates.dart';
import 'package:getx_todo_list/app/core/icons.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/data/category.dart';
import 'package:getx_todo_list/app/data/profile.dart';
import 'package:getx_todo_list/app/data/repeat.dart';
import 'package:getx_todo_list/app/data/storage.dart';
import 'package:getx_todo_list/app/data/task.dart';
import 'package:getx_todo_list/app/data/todo.dart';
import 'package:getx_todo_list/app/widgets/stone_stack.dart';

import 'support.dart';

void main() {
  late FakeStorage storage;
  late FakeReminders reminders;
  late TaskController tasks;

  Task newTask([String title = 'Move house']) =>
      tasks.addTask(title: title, icon: 1, color: 0xFFFF6B4A);

  /// The task as it is now, rather than when it was created.
  Task fresh(Task task) => tasks.taskById(task.id)!;

  setUp(() {
    storage = FakeStorage();
    reminders = FakeReminders();
    tasks = launch(storage, reminders: reminders);
  });

  tearDown(Get.reset);

  group('saving', () {
    test('every change survives a restart', () {
      final task = newTask();
      final todo = Todo.create('Book a van', due: testToday, remindAt: 600);
      tasks.addTodo(task.id, todo);
      tasks = launch(storage);
      expect(tasks.tasks.single.title, 'Move house');
      expect(tasks.tasks.single.todos, [todo]);

      tasks.toggleTodo(task.id, todo);
      tasks = launch(storage);
      expect(tasks.tasks.single.todos.single.doneAt, testNow);
      expect(tasks.streak, 1);
    });

    test('reads lists saved by the first version', () {
      storage.values[tasksKey] = legacyTasks;
      tasks = launch(storage);
      expect(tasks.tasks.first.todos, isEmpty);
      final films = tasks.tasks.last;
      expect(films.todos.map((todo) => todo.done), [true, false]);
      expect(iconFor(films.icon), Icons.movie_rounded);
      expect(tasks.doneToday, isEmpty);

      // Reopening one of those old todos must not break the counts.
      tasks.toggleTodo(films.id, films.todos.first);
      expect(tasks.totalDone, 0);
    });

    test('opens empty after the first version was never used', () {
      storage.values[tasksKey] = <dynamic>[];
      expect(launch(storage).tasks, isEmpty);
    });
  });

  group('todos', () {
    test('cannot be waiting twice on one task, but can be done again', () {
      final task = newTask();
      final todo = Todo.create('Pack a box');
      expect(tasks.addTodo(task.id, todo), isTrue);
      expect(tasks.addTodo(task.id, Todo.create('Pack a box')), isFalse);
      tasks.toggleTodo(task.id, todo);
      expect(tasks.addTodo(task.id, Todo.create('Pack a box')), isTrue);
    });

    test('can be edited and moved to another task', () {
      final from = newTask(), to = newTask('Get fit');
      final todo = Todo.create('Run');
      tasks.addTodo(from.id, todo);
      final edited = todo.edited(
        title: 'Run 5k',
        notes: '',
        due: testToday,
        times: const [],
        repeat: null,
      );
      expect(tasks.editTodo(to.id, edited), isTrue);
      expect(fresh(from).todos, isEmpty);
      expect(fresh(to).todos, [edited]);
    });

    test('come back in the same place after undoing a delete', () {
      final task = newTask();
      final todos = [for (final t in 'ABC'.split('')) Todo.create(t)];
      for (final todo in todos) {
        tasks.addTodo(task.id, todo);
      }
      final undo = tasks.deleteTodo(task.id, todos[1]);
      expect(fresh(task).todos, [todos[0], todos[2]]);
      undo();
      expect(fresh(task).todos, todos);
    });

    test('are grouped by when they are due', () {
      final task = newTask();
      final due = {
        'late': addDays(testToday, -2),
        'now': testToday,
        'later': addDays(testToday, 3),
        'whenever': null,
      };
      due.forEach(
        (title, day) => tasks.addTodo(task.id, Todo.create(title, due: day)),
      );
      String only(List<TodoItem> items) => items.single.todo.title;
      expect(only(tasks.overdue), 'late');
      expect(only(tasks.dueToday), 'now');
      expect(only(tasks.upcoming), 'later');
      expect(only(tasks.anytime), 'whenever');
    });
  });

  test('a deleted task can be brought back with its todos', () {
    final task = newTask();
    newTask('Get fit');
    tasks.addTodo(task.id, Todo.create('Book a van'));
    final undo = tasks.deleteTask(task.id);
    expect(tasks.tasks.single.title, 'Get fit');
    undo();
    expect(tasks.tasks.first.todos.single.title, 'Book a van');
  });

  test('reminders follow their todo', () {
    final task = newTask();
    final todo = Todo.create('Call Mum', due: testToday, remindAt: 18 * 60);
    tasks.addTodo(task.id, todo);
    expect(reminders.scheduled.keys, [todo.id]);

    tasks.toggleTodo(task.id, todo);
    expect(reminders.scheduled, isEmpty);
    tasks.toggleTodo(task.id, fresh(task).todos.single);
    expect(reminders.scheduled.keys, [todo.id]);

    final undo = tasks.deleteTask(task.id);
    expect(reminders.scheduled, isEmpty);
    undo();
    expect(reminders.scheduled.keys, [todo.id]);

    tasks.eraseEverything();
    expect(reminders.scheduled, isEmpty);
  });

  test('which reminders ring follows the chosen style', () {
    final calm = newTask();
    final urgent = tasks.addTask(
      title: 'Tax return',
      icon: 1,
      color: 0xFFFF6B4A,
      deadline: addDays(testToday, 1),
    );
    final a = Todo.create('A', due: testToday, remindAt: 900);
    final b = Todo.create('B', due: testToday, remindAt: 900);
    tasks.addTodo(calm.id, a);
    tasks.addTodo(urgent.id, b);
    final profile = Get.find<ProfileController>();
    for (final (style, rings) in [
      (ReminderStyle.ringAlways, (true, true)),
      (ReminderStyle.ringUrgent, (false, true)),
      (ReminderStyle.chime, (false, false)),
    ]) {
      profile.save(Profile(reminderStyle: style));
      tasks.syncReminders();
      expect(
        (reminders.scheduled[a.id], reminders.scheduled[b.id]),
        rings,
        reason: style.name,
      );
    }
  });

  test('snoozing past midnight moves the todo to the next day', () {
    tasks = launch(
      storage,
      reminders: reminders,
      now: DateTime(2026, 12, 23, 23, 55),
    );
    final task = newTask();
    final todo = Todo.create('Sleep', due: testToday, remindAt: 1435);
    tasks.addTodo(task.id, todo);
    expect(
      tasks.snooze(tasks.itemById(todo.id)!),
      DateTime(2026, 12, 24, 0, 5),
    );
    expect(reminders.scheduled.keys, [todo.id]);
  });

  test('syncing leaves a reminder that is ringing alone', () {
    final task = newTask();
    // Due a minute ago, so its notification is on screen.
    tasks.addTodo(
      task.id,
      Todo.create('Call Mum', due: testToday, remindAt: 599),
    );
    reminders.cancelled.clear();
    tasks.syncReminders();
    expect(reminders.cancelled, isEmpty);
  });

  group('urgency', () {
    Task due(int? days, [TaskPriority priority = TaskPriority.normal]) => Task(
      id: newId(),
      title: '$days ${priority.name}',
      icon: 1,
      color: 0,
      deadline: days == null ? null : addDays(testToday, days),
      priority: priority,
    );

    test('comes from the deadline and the priority', () {
      expect(due(-1).urgencyOn(testToday), Urgency.late);
      expect(due(2).urgencyOn(testToday), Urgency.urgent);
      expect(due(7).urgencyOn(testToday), Urgency.soon);
      expect(due(8).urgencyOn(testToday), Urgency.calm);
      expect(
        due(null, TaskPriority.urgent).urgencyOn(testToday),
        Urgency.urgent,
      );
      final finished = due(-1).withTodos([Todo.create('A').completed(testNow)]);
      expect(finished.urgencyOn(testToday), Urgency.finished);
    });

    test('puts the most pressing task first', () {
      final late = due(-1), tomorrow = due(1), soon = due(5);
      final urgent = due(20, TaskPriority.urgent);
      final calm = due(null), relaxed = due(null, TaskPriority.relaxed);
      expect(
        [relaxed, soon, calm, urgent, tomorrow, late]
          ..sort(Task.mostPressingFirst(testToday)),
        [late, tomorrow, urgent, soon, calm, relaxed],
      );
    });

    test('deadlines are saved', () {
      final task = tasks.addTask(
        title: 'Tax return',
        icon: 1,
        color: 0xFFFF6B4A,
        deadline: addDays(testToday, 3),
        priority: TaskPriority.urgent,
      );
      expect(launch(storage).tasks.single, task);
    });
  });

  test('applying a plan sets reminders, and undo removes them', () {
    final task = newTask();
    final todos = [Todo.create('A'), Todo.create('B')];
    for (final todo in todos) {
      tasks.addTodo(task.id, todo);
    }
    expect(tasks.unplannedCount, 2);
    final undo = tasks.applyPlan(tasks.planner().plan(tasks.tasks));
    expect(tasks.unplannedCount, 0);
    expect(reminders.scheduled, hasLength(2));
    // A todo done in the meantime stays done.
    tasks.toggleTodo(task.id, fresh(task).todos.first);
    undo();
    expect(fresh(task).todos.first.done, isTrue);
    expect(fresh(task).todos.last, todos.last);
    expect(reminders.scheduled, isEmpty);
  });

  group('a repeating todo', () {
    late Task task;
    late Todo todo;
    Todo now() => tasks.itemById(todo.id)!.todo;

    setUp(() {
      task = newTask('Get fit');
      todo = Todo.create(
        'Walk',
        due: testToday,
        times: [540, 1080],
        repeat: const Repeat.daily(),
      );
      tasks.addTodo(task.id, todo);
    });

    test('moves on when done, and back when undone', () {
      tasks.toggleTodo(task.id, todo);
      expect(now().done, isFalse);
      expect(now().due, addDays(testToday, 1));
      expect(now().settledOn(testToday), isTrue);
      expect(now().settledOn(addDays(testToday, 1)), isFalse);
      expect(tasks.doneToday.single.todo.id, todo.id);
      expect(tasks.upcoming, isEmpty);
      expect(tasks.streak, 1);
      expect(fresh(task).finished, isFalse);
      expect(fresh(task).restingOn(testToday), isTrue);
      expect(launch(storage).tasks.single.todos.single, now());

      tasks = launch(storage, reminders: reminders);
      tasks.toggleTodo(task.id, now());
      expect(now(), todo);
      expect(tasks.totalDone, 0);
    });

    test('counts from today when done late', () {
      tasks.moveTo(tasks.itemById(todo.id)!, addDays(testToday, -4));
      expect(tasks.overdue, hasLength(1));
      tasks.toggleTodo(task.id, now());
      expect(now().due, addDays(testToday, 1));
    });

    test('is still to do after being moved to tomorrow', () {
      tasks.moveTo(tasks.itemById(todo.id)!, addDays(testToday, 1));
      expect(now().settledOn(testToday), isFalse);
      expect(tasks.upcoming, hasLength(1));
    });

    test('keeps its times when snoozed', () {
      final until = tasks.snooze(tasks.itemById(todo.id)!, minutes: 60);
      expect(until, DateTime(2026, 12, 23, 11));
      expect(now().times, todo.times);
      expect(now().due, testToday);
      final alarms = reminders.alarms[todo.id]!;
      expect(alarms.first.time, until);
      expect(alarms.first.ask, isFalse);
    });
  });

  test('categories add up to everything that was done', () {
    final fit = tasks.addTask(
      title: 'Get fit',
      icon: 6,
      color: 0,
      category: TaskCategory.fitness,
    );
    final other = newTask();
    for (final (task, title) in [(fit, 'A'), (fit, 'B'), (other, 'C')]) {
      final todo = Todo.create(title);
      tasks.addTodo(task.id, todo);
      tasks.toggleTodo(task.id, todo);
    }
    expect(tasks.categoriesBetween(testToday, testToday), {
      TaskCategory.fitness: 2,
      null: 1,
    });
    expect(
      tasks.categoriesBetween(addDays(testToday, -7), addDays(testToday, -1)),
      isEmpty,
    );
    expect(launch(storage).tasks.first.category, TaskCategory.fitness);
  });

  group('progress', () {
    test('a streak survives until a whole day is missed', () {
      storage.writeJson(activityKey, {'2026-12-21': 2, '2026-12-22': 1});
      expect(launch(storage).streak, 2);
      expect(launch(storage, now: DateTime(2026, 12, 24, 9)).streak, 0);
    });

    test('unticking takes back the credit, deleting does not', () {
      final task = newTask();
      final todo = Todo.create('Pack a box');
      tasks.addTodo(task.id, todo);
      tasks.toggleTodo(task.id, todo);
      expect(tasks.doneOn(testToday), 1);
      tasks.deleteTodo(task.id, fresh(task).todos.single);
      expect(tasks.doneOn(testToday), 1);

      final other = Todo.create('Pack another');
      tasks.addTodo(task.id, other);
      tasks.toggleTodo(task.id, other);
      tasks.toggleTodo(task.id, fresh(task).todos.single);
      expect(tasks.doneOn(testToday), 1);
    });

    test('a stack is only empty or full when the task is', () {
      expect(StoneStack.filled(0, 20, 6), 0);
      expect(StoneStack.filled(1, 20, 6), 1);
      expect(StoneStack.filled(19, 20, 6), 5);
      expect(StoneStack.filled(20, 20, 6), 6);
      expect(StoneStack.filled(1, 1, 1), 1);
      expect(StoneStack.filled(0, 0, 1), 0);
    });
  });

  test('days are described the way people say them', () {
    String describe(int days) =>
        describeDay(addDays(testToday, days), testToday);
    expect(describe(-1), 'Yesterday');
    expect(describe(0), 'Today');
    expect(describe(1), 'Tomorrow');
    expect(describe(3), 'Saturday');
    expect(describe(8), '31 Dec');
    expect(describe(9), '1 Jan 2027');
  });
}
