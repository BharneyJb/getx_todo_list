import 'package:equatable/equatable.dart';

import '../core/dates.dart';
import 'category.dart';
import 'todo.dart';

/// How much a task matters to the person, whatever its deadline. The app calls
/// these low, medium and high. The names are saved, so they can't change.
enum TaskPriority { relaxed, normal, urgent }

/// How pressing a task is right now, from its priority and deadline together.
enum Urgency { finished, calm, soon, urgent, late }

/// Something worth finishing that takes more than one step. The steps are its
/// [todos], and it is finished when they all are.
class Task extends Equatable {
  final int id;
  final String title;

  /// The id of a [TaskIcon].
  final int icon;

  /// An ARGB colour.
  final int color;
  final List<Todo> todos;

  /// The last day to finish it.
  final DateTime? deadline;
  final TaskPriority priority;
  final TaskCategory? category;

  const Task({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    this.todos = const [],
    this.deadline,
    this.priority = TaskPriority.normal,
    this.category,
  });

  /// How many todos are done, or done for now if they repeat.
  int doneCountOn(DateTime today) =>
      todos.where((todo) => todo.settledOn(today)).length;
  int leftCountOn(DateTime today) => todos.length - doneCountOn(today);

  /// Done for good, which a task with repeating todos never is.
  bool get finished => todos.isNotEmpty && todos.every((todo) => todo.done);

  /// Whether there is nothing left to do until a todo repeats.
  bool restingOn(DateTime today) =>
      todos.isNotEmpty && !finished && leftCountOn(today) == 0;

  Urgency urgencyOn(DateTime today) {
    if (finished) return Urgency.finished;
    final deadline = this.deadline;
    if (deadline != null && deadline.isBefore(today)) return Urgency.late;
    if (restingOn(today)) return Urgency.calm;
    if (priority == TaskPriority.urgent) return Urgency.urgent;
    if (deadline == null) return Urgency.calm;
    if (!deadline.isAfter(addDays(today, 2))) return Urgency.urgent;
    if (!deadline.isAfter(addDays(today, 7))) return Urgency.soon;
    return Urgency.calm;
  }

  /// Orders tasks with the most pressing first.
  static int Function(Task, Task) mostPressingFirst(DateTime today) => (a, b) {
    final urgency = b
        .urgencyOn(today)
        .index
        .compareTo(a.urgencyOn(today).index);
    if (urgency != 0) return urgency;
    final never = DateTime(9999);
    final deadline = (a.deadline ?? never).compareTo(b.deadline ?? never);
    if (deadline != 0) return deadline;
    return b.priority.index.compareTo(a.priority.index);
  };

  Task withTodos(List<Todo> todos) => Task(
    id: id,
    title: title,
    icon: icon,
    color: color,
    todos: todos,
    deadline: deadline,
    priority: priority,
    category: category,
  );

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] ?? newId(),
    title: json['title'],
    icon: json['icon'],
    color: int.parse(
      (json['color'] as String).replaceFirst('#', ''),
      radix: 16,
    ),
    todos: [for (final todo in json['todos'] ?? const []) Todo.fromJson(todo)],
    deadline: json['deadline'] == null
        ? null
        : DateTime.parse(json['deadline']),
    priority:
        TaskPriority.values.asNameMap()[json['priority']] ??
        TaskPriority.normal,
    category: TaskCategory.values.asNameMap()[json['category']],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'icon': icon,
    'color': '#${color.toRadixString(16).padLeft(8, '0')}',
    'todos': [for (final todo in todos) todo.toJson()],
    if (deadline != null) 'deadline': dayKey(deadline!),
    'priority': priority.name,
    if (category != null) 'category': category!.name,
  };

  @override
  List<Object?> get props => [
    id,
    title,
    icon,
    color,
    todos,
    deadline,
    priority,
    category,
  ];
}
