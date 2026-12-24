import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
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
  }
}
