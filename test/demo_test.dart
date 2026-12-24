import 'package:flutter_test/flutter_test.dart';
import 'package:getx_todo_list/app/core/dates.dart';
import 'package:getx_todo_list/main_demo.dart';

void main() {
  test('the demo opens on a day with something in every section', () {
    final today = DateTime(2026, 3, 1);
    final tasks = sampleTasks(today);
    final todos = [for (final task in tasks) ...task.todos];
    final open = todos.where((todo) => !todo.done);

    expect(open.where((todo) => todo.due == addDays(today, -1)), isNotEmpty);
    expect(open.where((todo) => todo.due == today), isNotEmpty);
    expect(open.where((todo) => todo.due == null), isNotEmpty);
    expect(tasks.where((task) => task.finished), hasLength(1));
  });

  test('the demo’s activity matches the todos done today', () {
    final today = DateTime(2026, 3, 1);
    final doneToday = [for (final task in sampleTasks(today)) ...task.todos]
        .where((todo) => todo.doneAt == today);

    expect(sampleActivity(today)[dayKey(today)], doneToday.length);
  });
}
