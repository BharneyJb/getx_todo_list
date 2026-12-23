import 'package:equatable/equatable.dart';

import 'todo.dart';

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

  const Task({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    this.todos = const [],
  });

  int get doneCount => todos.where((todo) => todo.done).length;
  int get leftCount => todos.length - doneCount;
  bool get finished => todos.isNotEmpty && leftCount == 0;

  Task copyWith({String? title, int? icon, int? color, List<Todo>? todos}) =>
      Task(
        id: id,
        title: title ?? this.title,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        todos: todos ?? this.todos,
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
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'icon': icon,
    'color': '#${color.toRadixString(16).padLeft(8, '0')}',
    'todos': [for (final todo in todos) todo.toJson()],
  };

  @override
  List<Object?> get props => [id, title, icon, color, todos];
}
