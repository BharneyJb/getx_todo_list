import 'package:equatable/equatable.dart';

/// A single item in a list.
class Todo extends Equatable {
  final String title;
  final bool done;

  const Todo({required this.title, this.done = false});

  Todo copyWith({String? title, bool? done}) =>
      Todo(title: title ?? this.title, done: done ?? this.done);

  factory Todo.fromJson(Map<String, dynamic> json) =>
      Todo(title: json['title'], done: json['done'] == true);

  Map<String, dynamic> toJson() => {'title': title, 'done': done};

  @override
  List<Object?> get props => [title, done];
}
