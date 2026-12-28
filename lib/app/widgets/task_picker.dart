import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';
import '../data/todo.dart';
import 'choice.dart';

/// Where todos from somewhere else will go: a new task, or one that's there.
class TaskTarget {
  static const _bookIcon = 7;

  final TaskController _tasks;
  final TextEditingController name;

  /// The chosen task, or null for a new one called [name].
  int? taskId;

  /// Starts on the task that has this name already, if there is one.
  TaskTarget(this._tasks, String name)
    : name = TextEditingController(text: name),
      taskId = _tasks.tasks.firstWhereOrNull((task) => task.title == name)?.id;

  List<Task> get tasks => _tasks.tasks;

  bool get valid => taskId != null || name.text.trim().isNotEmpty;

  /// Adds the new task and returns its id.
  int create({List<Todo> todos = const []}) => _tasks
      .addTask(
        title: name.text.trim(),
        icon: _bookIcon,
        color: stoneColors[(_tasks.tasks.length + 1) % stoneColors.length]
            .toARGB32(),
        todos: todos,
      )
      .id;

  void dispose() => name.dispose();
}

class TaskPicker extends StatelessWidget {
  final TaskTarget target;
  final String? error;
  final VoidCallback onChanged;
  const TaskPicker({
    super.key,
    required this.target,
    required this.onChanged,
    this.error,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Add them to which task?', style: context.text.titleMedium),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          Choice(
            label: 'New task',
            icon: Icons.add_rounded,
            selected: target.taskId == null,
            onTap: () {
              target.taskId = null;
              onChanged();
            },
          ),
          for (final task in target.tasks)
            Choice(
              label: task.title,
              icon: iconFor(task.icon),
              color: Color(task.color),
              selected: task.id == target.taskId,
              onTap: () {
                target.taskId = task.id;
                onChanged();
              },
            ),
        ],
      ),
      if (target.taskId == null) ...[
        const SizedBox(height: 20),
        TextField(
          controller: target.name,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: 'Name of the new task',
            counterText: '',
            errorText: error,
          ),
        ),
      ],
    ],
  );
}
