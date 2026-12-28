import 'package:equatable/equatable.dart';

import 'repeat.dart';
import 'todo.dart';

/// One thing found in a file, a pasted plan or a calendar, before it becomes a
/// [Todo].
class ImportItem extends Equatable {
  static const maxTitle = 200;

  final String title;
  final String notes;
  final DateTime? due;

  /// In minutes after midnight, sorted.
  final List<int> times;
  final Repeat? repeat;

  /// Whether it comes back in a way that a todo can't, so only one day of it
  /// comes across.
  final bool onlyOnce;

  const ImportItem(
    this.title, {
    this.notes = '',
    this.due,
    this.times = const [],
    this.repeat,
    this.onlyOnce = false,
  });

  /// The todo to add. One with a day but no time gets a reminder at [remindAt].
  Todo toTodo({int? remindAt}) => Todo.create(
    title.length > maxTitle ? '${title.substring(0, maxTitle - 1)}…' : title,
    notes: notes,
    due: due,
    times: times.isEmpty && due != null ? [?remindAt] : times,
    repeat: due == null ? null : repeat,
  );

  @override
  List<Object?> get props => [title, notes, due, times, repeat, onlyOnce];
}

/// Everything found in one place, and what that place was called.
typedef Import = ({String? name, List<ImportItem> items});
