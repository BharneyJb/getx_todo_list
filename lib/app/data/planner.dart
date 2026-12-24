import 'dart:math';

import '../core/dates.dart';
import 'profile.dart';
import 'task.dart';
import 'todo.dart';

/// A todo and the moment picked for it.
typedef PlannedTodo = ({Task task, Todo todo, DateTime time});

/// Picks days and times for todos.
///
/// The choices are random, within limits that keep them useful: inside the
/// person's hours, before each task's deadline, spread out so that no day goes
/// over their daily goal unless a deadline forces it, and in the order the
/// todos were written. Pressing tasks choose first and land sooner.
class Planner {
  static const _step = 15;
  static const _gap = 45;

  final DateTime now;
  final Profile profile;
  final Random _random;

  /// What is already on each day, in minutes after midnight. Todos with a day
  /// but no time count towards the day's total only.
  final _times = <DateTime, List<int>>{};
  final _load = <DateTime, int>{};

  Planner({
    required this.now,
    required this.profile,
    required List<Task> tasks,
    Random? random,
  }) : _random = random ?? Random() {
    for (final task in tasks) {
      for (final todo in task.todos) {
        if (!todo.done && !needsPlan(todo, _today)) {
          _take(todo.due!, todo.remindAt);
        }
      }
    }
  }

  DateTime get _today => dayOf(now);

  /// Whether a todo has no day yet, or has missed it. Repeating todos already
  /// have a plan.
  static bool needsPlan(Todo todo, DateTime today) =>
      !todo.done &&
      todo.repeat == null &&
      (todo.due == null || todo.due!.isBefore(today));

  /// Plans every todo in [tasks] that needs it, soonest first.
  List<PlannedTodo> plan(List<Task> tasks) {
    final sorted = [...tasks]..sort(Task.mostPressingFirst(_today));
    return [
      for (final task in sorted)
        ...planTodos(task, [
          for (final todo in task.todos)
            if (needsPlan(todo, _today)) todo,
        ]),
    ]..sort((a, b) => a.time.compareTo(b.time));
  }

  /// Plans [todos], which belong to [task].
  List<PlannedTodo> planTodos(Task task, List<Todo> todos) {
    final times = [for (final _ in todos) _pick(task)]..sort();
    return [
      for (final (i, todo) in todos.indexed)
        (task: task, todo: todo, time: times[i]),
    ];
  }

  /// Picks a deadline for a task that doesn't have one.
  DateTime pickDeadline(TaskPriority priority) {
    final (soonest, latest) = switch (priority) {
      TaskPriority.urgent => (2, 5),
      TaskPriority.normal => (5, 21),
      TaskPriority.relaxed => (14, 42),
    };
    return addDays(_today, soonest + _random.nextInt(latest - soonest + 1));
  }

  DateTime _pick(Task task) {
    final days = _daysFor(task);
    final day = switch (task.urgencyOn(_today)) {
      // The earlier of two picks leans towards sooner without being fixed.
      Urgency.urgent || Urgency.late =>
        days[min(_random.nextInt(days.length), _random.nextInt(days.length))],
      _ => days[_random.nextInt(days.length)],
    };
    final slots = _slotsOn(day);
    final taken = _times[day] ?? const [];
    final free = [
      for (final slot in slots)
        if (taken.every((other) => (other - slot).abs() >= _gap)) slot,
    ];
    final choices = free.isEmpty ? slots : free;
    final minutes = choices[_random.nextInt(choices.length)];
    _take(day, minutes);
    return DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
  }

  /// The days a todo of [task] could go on. Never empty.
  List<DateTime> _daysFor(Task task) {
    final first = _slotsOn(_today).isEmpty ? addDays(_today, 1) : _today;
    final deadline = task.deadline;
    var last = switch (deadline) {
      null => addDays(first, switch (task.priority) {
        TaskPriority.urgent => 3,
        TaskPriority.normal => 6,
        TaskPriority.relaxed => 13,
      }),
      // Too late to make it, so as soon as possible.
      _ when deadline.isBefore(first) => addDays(first, 1),
      _ => deadline,
    };
    while (true) {
      final all = [
        for (var day = first; !day.isAfter(last); day = addDays(day, 1)) day,
      ];
      final allowed = [
        for (final day in all)
          if (profile.planWeekends || day.weekday < DateTime.saturday) day,
      ];
      final days = allowed.isEmpty ? all : allowed;
      final open = [
        for (final day in days)
          if ((_load[day] ?? 0) < profile.dailyGoal) day,
      ];
      if (open.isNotEmpty) return open;
      if (deadline != null) {
        // Everything has to fit by then, so share the extra out evenly.
        final least = days.map((day) => _load[day] ?? 0).reduce(min);
        return [
          for (final day in days)
            if ((_load[day] ?? 0) == least) day,
        ];
      }
      last = addDays(last, 7);
    }
  }

  List<int> _slotsOn(DateTime day) {
    // Leaves half an hour's notice.
    final soonest = day == _today ? now.hour * 60 + now.minute + 30 : 0;
    return [
      for (var slot = profile.planFrom; slot <= profile.planTo; slot += _step)
        if (slot >= soonest) slot,
    ];
  }

  void _take(DateTime day, int? minutes) {
    _load.update(day, (n) => n + 1, ifAbsent: () => 1);
    if (minutes != null) (_times[day] ??= []).add(minutes);
  }
}
