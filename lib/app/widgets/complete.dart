import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../data/todo.dart';
import 'burst.dart';
import 'finished_dialog.dart';
import 'messages.dart';

/// Marks a todo as done and celebrates if that finished its task or reached
/// the day's goal.
void completeTodo(NavigatorState navigator, int taskId, Todo todo) {
  final tasks = Get.find<TaskController>()..toggleTodo(taskId, todo);
  if (!navigator.mounted) return;
  final task = tasks.taskById(taskId);
  final goal = Get.find<ProfileController>().value.dailyGoal;
  if (task != null && task.finished) {
    showBurst(navigator.overlay!);
    showFinishedDialog(navigator.context, task);
  } else if (tasks.doneOn(tasks.today) == goal) {
    showBurst(navigator.overlay!);
    showMessage(navigator.context, 'That’s your goal for today. Lovely work.');
  } else if (todo.repeat != null) {
    final next = tasks.itemById(todo.id)?.todo;
    if (next == null) return;
    showMessage(
      navigator.context,
      'Done. Next: ${describeDay(next.due!, tasks.today)}',
      undo: () => tasks.toggleTodo(taskId, next),
    );
  }
}

/// Reminds someone of a todo again in [minutes], and says when that is.
void snoozeTodo(NavigatorState navigator, TodoItem item, {int minutes = 10}) {
  final time = Get.find<TaskController>().snooze(item, minutes: minutes);
  if (!navigator.mounted) return;
  showMessage(
    navigator.context,
    'I’ll remind you again at ${describeTime(time.hour * 60 + time.minute)}',
  );
}

/// Moves a todo to tomorrow, with a way back.
void moveToTomorrow(NavigatorState navigator, TodoItem item) {
  final tasks = Get.find<TaskController>();
  final before = item.todo.due;
  tasks.moveTo(item, addDays(tasks.today, 1));
  if (!navigator.mounted) return;
  showMessage(
    navigator.context,
    'Moved to tomorrow',
    undo: before == null ? null : () => tasks.moveTo(item, before),
  );
}
