import 'package:get/get.dart';

import '../core/dates.dart';
import '../data/planner.dart';
import '../data/profile.dart';
import '../core/theme.dart';
import '../data/alarms.dart';
import '../data/category.dart';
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
    ever(tasks, (_) {
      _storage.writeJson(tasksKey, tasks);
      _updateMessages();
    });
    ever(activity, (_) {
      _storage.writeJson(activityKey, activity);
      _updateMessages();
    });
    // Reminders depend on the settings people choose.
    ever(_profile.profile, (_) => syncReminders());
  }

  // Reminders

  bool rings(Task task) => switch (_profile.value.reminderStyle) {
    ReminderStyle.ringAlways => true,
    ReminderStyle.ringUrgent =>
      task.urgencyOn(today).index >= Urgency.urgent.index,
    ReminderStyle.chime => false,
  };

  List<Alarm> _alarms(TodoItem item) => todoAlarms(
    item.todo,
    item.task,
    now: now(),
    checkIns: _profile.value.checkIns,
  );

  /// Sets a todo's reminders after it changed, silencing one that's ringing.
  void _remind(Todo todo, Task task) {
    _reminders.cancel(todo.id);
    _schedule((task: task, todo: todo));
  }

  void _schedule(TodoItem item) {
    final alarms = _alarms(item);
    if (alarms.isEmpty) return;
    _reminders.update(item.todo, item.task, alarms, ring: rings(item.task));
  }

  /// Writes the daily, evening and weekly messages again, because they talk
  /// about what is done and what is left.
  void _updateMessages() {
    final profile = _profile.value;
    final color = stoneColors[profile.stone];
    _reminders
      ..updateMessages(
        ReminderService.cheerId,
        profile.onboarded
            ? cheerAlarms(
                tasks,
                profile,
                now: now(),
                streak: streak,
                doneToday: doneOn(today) > 0,
              )
            : const [],
        color,
      )
      ..updateMessages(
        ReminderService.reviewId,
        reviewAlarms(tasks, profile, now: now()),
        color,
      )
      ..updateMessages(
        ReminderService.reportId,
        profile.onboarded
            ? reportAlarms(profile, now: now(), doneOn: doneOn)
            : const [],
        color,
      );
  }

  /// Schedules every reminder again, after something that affects them all.
  /// Leaves alone any that is ringing right now.
  void syncReminders() {
    _items.forEach(_schedule);
    _updateMessages();
  }

  /// The next reminder still to come, not counting questions.
  ({TodoItem item, DateTime time})? get nextReminder {
    ({TodoItem item, DateTime time})? next;
    for (final item in _items) {
      final alarm = _alarms(item).firstWhereOrNull((alarm) => !alarm.ask);
      if (alarm == null) continue;
      if (next == null || alarm.time.isBefore(next.time)) {
        next = (item: item, time: alarm.time);
      }
    }
    return next;
  }

  TodoItem? itemById(int todoId) =>
      _items.firstWhereOrNull((item) => item.todo.id == todoId);

  /// Reminds someone again [minutes] from now, and returns when that is.
  DateTime snooze(TodoItem item, {int minutes = 10}) {
    final later = now().add(Duration(minutes: minutes));
    final time = dayOf(later)
        .add(Duration(hours: later.hour, minutes: later.minute));
    _save(item.task, item.todo.snoozed(time));
    return time;
  }

  /// Moves a todo to another day, keeping the times of its reminders.
  void moveTo(TodoItem item, DateTime day) =>
      _save(item.task, item.todo.movedTo(day));

  void _save(Task task, Todo todo) {
    _replaceTodo(task.id, todo);
    _remind(todo, task);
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
      _save(task, todo.plannedFor(time));
    }
    return () {
      for (final (taskId, todo) in before) {
        final task = taskById(taskId);
        // Leaves alone anything done or deleted since.
        final current = itemById(todo.id)?.todo;
        if (task == null || current == null || current.done) continue;
        _save(task, todo);
      }
    };
  }

  // Tasks

  Task? taskById(int id) => tasks.firstWhereOrNull((task) => task.id == id);

  /// The next colour along, so that neighbours differ.
  int get nextColor =>
      stoneColors[(tasks.length + 1) % stoneColors.length].toARGB32();

  Task addTask({
    required String title,
    required int icon,
    required int color,
    List<Todo> todos = const [],
    DateTime? deadline,
    TaskPriority priority = TaskPriority.normal,
    TaskCategory? category,
  }) {
    final task = Task(
      id: newId(),
      title: title,
      icon: icon,
      color: color,
      todos: todos,
      deadline: deadline,
      priority: priority,
      category: category,
    );
    tasks.add(task);
    for (final todo in todos) {
      _remind(todo, task);
    }
    return task;
  }

  void editTask(
    int id, {
    required String title,
    required int icon,
    required int color,
    required DateTime? deadline,
    required TaskPriority priority,
    required TaskCategory? category,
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
        category: category,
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

  /// Adds, changes and removes several todos of one task at once.
  void changeTodos(
    int taskId, {
    List<Todo> add = const [],
    List<Todo> change = const [],
    List<Todo> remove = const [],
  }) {
    final task = taskById(taskId);
    if (task == null || (add.isEmpty && change.isEmpty && remove.isEmpty)) {
      return;
    }
    final changed = {for (final todo in change) todo.id: todo};
    final removed = {for (final todo in remove) todo.id};
    _change(
      taskId,
      (task) => task.withTodos([
        for (final todo in task.todos)
          if (!removed.contains(todo.id)) changed[todo.id] ?? todo,
        ...add,
      ]),
    );
    removed.forEach(_reminders.cancel);
    for (final todo in [...change, ...add]) {
      _remind(todo, task);
    }
  }

  /// Saves an edited todo, moving it if [taskId] is a different task. Returns
  /// false if that task already has the same todo waiting to be done.
  bool editTodo(int taskId, Todo todo) {
    final target = taskById(taskId);
    final source = tasks.firstWhereOrNull(
      (task) => task.todos.any((other) => other.id == todo.id),
    );
    if (target == null || source == null) return false;
    // A plan can hold the same todo for several days. That's fine until one is
    // given another's name.
    final old = source.todos.firstWhere((other) => other.id == todo.id);
    if ((source.id != target.id || old.title != todo.title) &&
        _hasOpen(target, todo)) {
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

  /// Marks a todo as done, or as not done if it was. A repeating todo moves on
  /// to its next day, or back.
  void toggleTodo(int taskId, Todo todo) {
    final task = taskById(taskId);
    if (task == null) return;
    if (todo.settledOn(today)) {
      _count(dayKey(todo.doneAt ?? todo.doneDays.last), -1);
      _save(task, todo.done ? todo.completed(null) : todo.movedBack());
    } else {
      _count(dayKey(now()), 1);
      _save(
        task,
        todo.repeat == null ? todo.completed(now()) : todo.movedOn(now()),
      );
    }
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
        .where((item) => !item.todo.settledOn(today) && test(item.todo.due))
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

  /// Missed todos, and the ones still left today.
  List<TodoItem> get unfinished => [...overdue, ...dueToday];
  List<TodoItem> get dueToday => _open((due) => due == today);
  List<TodoItem> get upcoming =>
      _open((due) => due != null && due.isAfter(today));
  List<TodoItem> get anytime => _open((due) => due == null);

  List<TodoItem> get doneToday => _items
      .where((item) => item.todo.settledOn(today) && item.todo.wasDoneOn(today))
      .toList();

  /// Every todo that repeats.
  List<TodoItem> get habits =>
      _items.where((item) => item.todo.repeat != null).toList();

  // Progress

  int doneOn(DateTime day) => activity[dayKey(day)] ?? 0;

  int doneBetween(DateTime first, DateTime last) {
    var total = 0;
    for (var day = first; !day.isAfter(last); day = addDays(day, 1)) {
      total += doneOn(day);
    }
    return total;
  }

  /// How many todos were done in each category between two days. Todos whose
  /// task has since been deleted, or never had a category, are under null.
  Map<TaskCategory?, int> categoriesBetween(DateTime first, DateTime last) {
    bool within(DateTime day) => !day.isBefore(first) && !day.isAfter(last);
    final totals = <TaskCategory?, int>{};
    for (final (:task, :todo) in _items) {
      final days = [
        if (todo.doneAt != null) dayOf(todo.doneAt!),
        ...todo.doneDays,
      ].where(within).length;
      if (days > 0 && task.category != null) {
        totals.update(task.category, (n) => n + days, ifAbsent: () => days);
      }
    }
    final rest =
        doneBetween(first, last) -
        totals.values.fold<int>(0, (sum, n) => sum + n);
    if (rest > 0) totals[null] = rest;
    return totals;
  }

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
