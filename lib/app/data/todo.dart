import 'dart:math';

import 'package:equatable/equatable.dart';

import '../core/dates.dart';

final _random = Random();

/// Ids double as Android notification ids, which must fit in 31 bits.
int newId() => _random.nextInt(0x7fffffff);

/// One small step towards finishing a [Task].
class Todo extends Equatable {
  final int id;
  final String title;

  /// The day it is due, with no time of day.
  final DateTime? due;

  /// When to send a reminder on the due day, in minutes after midnight.
  final int? remindAt;

  /// When it was completed, or null while it is still to do.
  final DateTime? doneAt;

  const Todo({
    required this.id,
    required this.title,
    this.due,
    this.remindAt,
    this.doneAt,
  });

  factory Todo.create(String title, {DateTime? due, int? remindAt}) =>
      Todo(id: newId(), title: title, due: due, remindAt: remindAt);

  bool get done => doneAt != null;

  DateTime? get reminderTime {
    final day = due, minutes = remindAt;
    if (day == null || minutes == null) return null;
    return DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
  }

  Todo completed(DateTime? when) =>
      Todo(id: id, title: title, due: due, remindAt: remindAt, doneAt: when);

  Todo edited({
    required String title,
    required DateTime? due,
    required int? remindAt,
  }) =>
      Todo(id: id, title: title, due: due, remindAt: remindAt, doneAt: doneAt);

  /// The same todo, to be reminded of at [time].
  Todo plannedFor(DateTime time) => edited(
    title: title,
    due: dayOf(time),
    remindAt: time.hour * 60 + time.minute,
  );

  factory Todo.fromJson(Map<String, dynamic> json) {
    final due = json['due'];
    final doneAt = json['doneAt'];
    return Todo(
      id: json['id'] ?? newId(),
      title: json['title'],
      due: due == null ? null : DateTime.parse(due),
      remindAt: json['remindAt'],
      // The first version of the app only saved whether a todo was done.
      doneAt: json['done'] == true
          ? (doneAt == null ? DateTime(2000) : DateTime.parse(doneAt))
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'done': done,
    if (due != null) 'due': dayKey(due!),
    if (remindAt != null) 'remindAt': remindAt,
    if (done) 'doneAt': doneAt!.toIso8601String(),
  };

  @override
  List<Object?> get props => [id, title, due, remindAt, doneAt];
}
