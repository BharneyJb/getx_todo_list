import 'package:get/get.dart';

import '../core/dates.dart';
import '../data/planner.dart';
import '../data/profile.dart';
import '../data/reminders.dart';
import '../data/storage.dart';
import '../data/task.dart';
import '../data/todo.dart';
import 'profile_controller.dart';

/// A todo together with the task it belongs to.
typedef TodoItem = ({Task task, Todo todo});

class TaskController extends GetxController {
  TaskController({DateTime Function()? now}) : now = now ?? DateTime.now;

  /// The current time. Tests replace it.
  final DateTime Function() now;

  final _storage = Get.find<StorageService>();
  final _reminders = Get.find<ReminderService>();
  final _profile = Get.find<ProfileController>();

  final tasks = <Task>[].obs;

  /// How many todos were completed on each day. It is kept apart from the
  /// tasks so that deleting one doesn't erase a streak.
  final activity = <String, int>{}.obs;

  DateTime get today => dayOf(now());

  @override
  void onInit() {
    super.onInit();
    tasks.assignAll([
      for (final task in _storage.readJson(tasksKey) ?? const [])
        Task.fromJson(task),
    ]);
    activity.assignAll(
      Map<String, int>.from(_storage.readJson(activityKey) ?? const {}),
    );
    syncReminders();
    ever(tasks, (_) => _storage.writeJson(tasksKey, tasks));
    ever(activity, (_) => _storage.writeJson(activityKey, activity));
  }

  // Reminders

  bool rings(Task task) => switch (_profile.value.reminderStyle) {
    ReminderStyle.ringAlways => true,
    ReminderStyle.ringUrgent =>
      task.urgencyOn(today).index >= Urgency.urgent.index,
    ReminderStyle.chime => false,
  };

  void _remind(Todo todo, Task task) =>
      _reminders.update(todo, task, ring: rings(task));

  /// Schedules every reminder again, after something that affects them all.
  /// Skips past ones, because one of them may be ringing right now.
  void syncReminders() {
    for (final (:task, :todo) in _items) {
      final time = todo.reminderTime;
      if (!todo.done && time != null && time.isAfter(now())) {
        _remind(todo, task);
      }
    }
  }

  /// The next todo with a reminder still to come.
  TodoItem? get nextReminder {
    TodoItem? next;
    for (final item in _items) {
      final time = item.todo.reminderTime;
      if (item.todo.done || time == null || !time.isAfter(now())) continue;
      if (next == null || time.isBefore(next.todo.reminderTime!)) next = item;
    }
    return next;
  }

  TodoItem? itemById(int todoId) =>
      _items.firstWhereOrNull((item) => item.todo.id == todoId);

  /// Moves a todo's reminder to [minutes] from now and returns the new time.
  DateTime snooze(TodoItem item, {int minutes = 10}) {
    final time = now().add(Duration(minutes: minutes));
    final snoozed = item.todo.plannedFor(time);
    _replaceTodo(item.task.id, snoozed);
    _remind(snoozed, item.task);
    return snoozed.reminderTime!;
  }

  // Planning

  /// How many todos have no day, or have missed it.
  int get unplannedCount =>
      _items.where((item) => Planner.needsPlan(item.todo, today)).length;

  Planner planner() =>
      Planner(now: now(), profile: _profile.value, tasks: tasks);

  /// Gives todos their planned times and returns a function that undoes it.
  void Function() applyPlan(List<PlannedTodo> plan) {
    final before = [for (final item in plan) (item.task.id, item.todo)];
    for (final (:task, :todo, :time) in plan) {
      final planned = todo.plannedFor(time);
      _replaceTodo(task.id, planned);
      _remind(planned, task);
    }
    return () {
      for (final (taskId, todo) in before) {
        final task = taskById(taskId);
        // Leaves alone anything done or deleted since.
        final current = itemById(todo.id)?.todo;
        if (task == null || current == null || current.done) continue;
        _replaceTodo(taskId, todo);
        _remind(todo, task);
      }
    };
  }

  // Tasks

  Task? taskById(int id) => tasks.firstWhereOrNull((task) => task.id == id);

  Task addTask({
    required String title,
    required int icon,
    required int color,
    List<Todo> todos = const [],
    DateTime? deadline,
    TaskPriority priority = TaskPriority.normal,
  }) {
    final task = Task(
      id: newId(),
      title: title,
      icon: icon,
      color: color,
      todos: todos,
      deadline: deadline,
      priority: priority,
    );
    tasks.add(task);
    return task;
  }

  void editTask(
    int id, {
    required String title,
    required int icon,
    required int color,
    required DateTime? deadline,
    required TaskPriority priority,
  }) {
    _change(
      id,
      (task) => Task(
        id: id,
        title: title,
        icon: icon,
        color: color,
        todos: task.todos,
        deadline: deadline,
        priority: priority,
      ),
    );
    // Reminders show the task's name and may ring differently now.
    syncReminders();
  }

  /// Deletes a task and returns a function that brings it back.
  void Function() deleteTask(int id) {
    final index = tasks.indexWhere((task) => task.id == id);
    if (index == -1) return () {};
    final task = tasks.removeAt(index);
    for (final todo in task.todos) {
      _reminders.cancel(todo.id);
    }
    return () {
      tasks.insert(index.clamp(0, tasks.length), task);
      for (final todo in task.todos) {
        _remind(todo, task);
      }
    };
  }

  // Todos

  /// Adds a todo. Returns false if the same one is already waiting to be done.
  bool addTodo(int taskId, Todo todo) {
    final task = taskById(taskId);
    if (task == null || _hasOpen(task, todo)) return false;
    _change(taskId, (task) => task.withTodos([...task.todos, todo]));
    _remind(todo, task);
    return true;
  }

  /// Saves an edited todo, moving it if [taskId] is a different task. Returns
  /// false if that task already has the same todo waiting to be done.
  bool editTodo(int taskId, Todo todo) {
    final target = taskById(taskId);
    final source = tasks.firstWhereOrNull(
      (task) => task.todos.any((other) => other.id == todo.id),
    );
    if (target == null || source == null || _hasOpen(target, todo)) {
      return false;
    }
    if (source.id == target.id) {
      _replaceTodo(source.id, todo);
    } else {
      _removeTodo(source.id, todo.id);
      _change(target.id, (task) => task.withTodos([...task.todos, todo]));
    }
    _remind(todo, target);
    return true;
  }

  void toggleTodo(int taskId, Todo todo) {
    final task = taskById(taskId);
    if (task == null) return;
    final toggled = todo.completed(todo.done ? null : now());
    _count(dayKey(toggled.doneAt ?? todo.doneAt!), toggled.done ? 1 : -1);
    _replaceTodo(taskId, toggled);
    _remind(toggled, task);
  }

  /// Deletes a todo and returns a function that brings it back.
  void Function() deleteTodo(int taskId, Todo todo) {
    final index = _removeTodo(taskId, todo.id);
    if (index == -1) return () {};
    _reminders.cancel(todo.id);
    return () {
      _change(taskId, (task) {
        _remind(todo, task);
        return task.withTodos(
          [...task.todos]..insert(index.clamp(0, task.todos.length), todo),
        );
      });
    };
  }

  // Views across every task

  List<TodoItem> get _items => [
    for (final task in tasks)
      for (final todo in task.todos) (task: task, todo: todo),
  ];

  List<TodoItem> _open(bool Function(DateTime? due) test) {
    final pressing = Task.mostPressingFirst(today);
    return _items
        .where((item) => !item.todo.done && test(item.todo.due))
        .toList()
      ..sort((a, b) {
        final byDay = (a.todo.due ?? today).compareTo(b.todo.due ?? today);
        if (byDay != 0) return byDay;
        final byTime = (a.todo.remindAt ?? 1440).compareTo(
          b.todo.remindAt ?? 1440,
        );
        return byTime != 0 ? byTime : pressing(a.task, b.task);
      });
  }

  List<TodoItem> get overdue =>
      _open((due) => due != null && due.isBefore(today));
  List<TodoItem> get dueToday => _open((due) => due == today);
  List<TodoItem> get upcoming =>
      _open((due) => due != null && due.isAfter(today));
  List<TodoItem> get anytime => _open((due) => due == null);

  List<TodoItem> get doneToday => _items.where((item) {
    final doneAt = item.todo.doneAt;
    return doneAt != null && dayOf(doneAt) == today;
  }).toList();

  // Progress

  int doneOn(DateTime day) => activity[dayKey(day)] ?? 0;

  int get totalDone => activity.values.fold(0, (sum, n) => sum + n);

  /// Days in a row with at least one todo done. Today only counts once
  /// something is done, but doesn't break the streak before then.
  int get streak {
    var day = doneOn(today) > 0 ? today : addDays(today, -1);
    var days = 0;
    while (doneOn(day) > 0) {
      days++;
      day = addDays(day, -1);
    }
    return days;
  }

  /// The weekday (1 is Monday) with the most todos done, once there is enough
  /// history to say.
  int? get bestWeekday {
    if (activity.length < 5) return null;
    final totals = <int, int>{};
    for (final MapEntry(:key, :value) in activity.entries) {
      totals.update(
        DateTime.parse(key).weekday,
        (n) => n + value,
        ifAbsent: () => value,
      );
    }
    return totals.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  void eraseEverything() {
    _reminders.cancelAll();
    tasks.clear();
    activity.clear();
  }

  bool _hasOpen(Task task, Todo todo) => task.todos.any(
    (other) => other.id != todo.id && !other.done && other.title == todo.title,
  );

  void _change(int id, Task Function(Task) change) {
    final index = tasks.indexWhere((task) => task.id == id);
    if (index != -1) tasks[index] = change(tasks[index]);
  }

  void _replaceTodo(int taskId, Todo todo) => _change(
    taskId,
    (task) => task.withTodos([
      for (final old in task.todos) old.id == todo.id ? todo : old,
    ]),
  );

  int _removeTodo(int taskId, int todoId) {
    final task = taskById(taskId);
    final index = task?.todos.indexWhere((todo) => todo.id == todoId) ?? -1;
    if (index != -1) {
      _change(
        taskId,
        (task) => task.withTodos([...task.todos]..removeAt(index)),
      );
    }
    return index;
  }

  void _count(String day, int change) {
    final total = (activity[day] ?? 0) + change;
    if (total > 0) {
      activity[day] = total;
    } else {
      activity.remove(day);
    }
  }
}
