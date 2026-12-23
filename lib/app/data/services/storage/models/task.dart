import 'package:equatable/equatable.dart';

import 'todo.dart';

/// A list of todos, shown as a card on the home screen.
class Task extends Equatable {
  final String title;
  final int icon;
  final String color;
  final List<Todo> todos;

  const Task({
    required this.title,
    required this.icon,
    required this.color,
    this.todos = const [],
  });

  int get doneCount => todos.where((todo) => todo.done).length;

  bool hasTodo(String title) => todos.any((todo) => todo.title == title);

  Task copyWith({String? title, int? icon, String? color, List<Todo>? todos}) {
    return Task(
      title: title ?? this.title,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      todos: todos ?? this.todos,
    );
  }

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      title: json['title'],
      icon: json['icon'],
      color: json['color'],
      todos: [
        for (final todo in json['todos'] ?? const []) Todo.fromJson(todo),
      ],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'icon': icon,
      'color': color,
      'todos': [for (final todo in todos) todo.toJson()],
    };
  }

  /// A list is identified by how it looks, not by what is in it, so it can
  /// still be found after its todos change.
  @override
  List<Object?> get props => [title, icon, color];
}
