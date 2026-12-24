import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';
import '../data/planner.dart';
import '../data/todo.dart';
import '../widgets/hero_header.dart';
import '../widgets/messages.dart';
import '../widgets/plan_sheet.dart';
import '../widgets/stone_stack.dart';
import '../widgets/task_sheet.dart';
import '../widgets/todo_row.dart';
import '../widgets/urgency_badge.dart';

/// One task and the todos that will finish it.
class TaskPage extends StatefulWidget {
  final int taskId;
  const TaskPage({super.key, required this.taskId});

  @override
  State<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends State<TaskPage> {
  final _tasks = Get.find<TaskController>();
  final _newTodo = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _newTodo.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final title = _newTodo.text.trim();
    if (title.isEmpty) {
      _focus.requestFocus();
      return;
    }
    if (_tasks.addTodo(widget.taskId, Todo.create(title))) {
      _newTodo.clear();
    } else {
      showMessage(context, 'That todo is already on this task');
    }
    // Stay ready for the next one.
    _focus.requestFocus();
  }

  void _delete() {
    // The message belongs to the page underneath, which is about to show.
    final messenger = Navigator.of(context).context;
    final undo = _tasks.deleteTask(widget.taskId);
    Navigator.pop(context);
    showMessage(messenger, 'Task deleted', undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Obx(() {
        final task = _tasks.taskById(widget.taskId);
        // Only while the page closes after its task is deleted.
        if (task == null) return const SizedBox.shrink();
        final open = task.todos.where((todo) => !todo.settledOn(_tasks.today));
        final done = task.todos.where((todo) => todo.settledOn(_tasks.today));
        final unplanned = task.todos.where(
          (todo) => Planner.needsPlan(todo, _tasks.today),
        );
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 20),
                children: [
                  _header(context, task),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (task.todos.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(6),
                                child: Text(
                                  'What’s the first small step? Add it below. '
                                  'Most tasks need three to six todos.',
                                  style: context.text.bodyLarge!.copyWith(
                                    color: context.colors.muted,
                                  ),
                                ),
                              ),
                            for (final todo in open)
                              TodoRow(
                                key: ValueKey((todo.id, todo.due, todo.done)),
                                task: task,
                                todo: todo,
                              ),
                            if (unplanned.isNotEmpty)
                              TextButton.icon(
                                onPressed: () =>
                                    showPlanSheet(context, taskId: task.id),
                                icon: const Icon(Icons.shuffle_rounded),
                                label: Text(
                                  'Pick times for '
                                  '${count(unplanned.length, 'todo')}',
                                ),
                              ),
                            if (done.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
                                child: Text(
                                  '${done.length} done',
                                  style: context.text.titleMedium,
                                ),
                              ),
                            for (final todo in done)
                              TodoRow(
                                key: ValueKey((todo.id, todo.due, todo.done)),
                                task: task,
                                todo: todo,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _composer(context, task),
          ],
        );
      }),
    );
  }

  Widget _header(BuildContext context, Task task) {
    final color = Color(task.color);
    final ink = onColor(color);
    final badge = UrgencyBadge.of(task, _tasks.today);
    return HeroHeader(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: 'Back',
                color: ink,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => showTaskSheet(context, task: task),
                tooltip: 'Edit task',
                color: ink,
                icon: const Icon(Icons.edit_rounded),
              ),
              IconButton(
                onPressed: _delete,
                tooltip: 'Delete task',
                color: ink,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(iconFor(task.icon), color: ink, size: 30),
                    if (task.category != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        task.category!.label,
                        style: context.text.labelMedium!.copyWith(color: ink),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      task.title,
                      style: context.text.displaySmall!.copyWith(
                        color: ink,
                        fontSize: 30,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      task.todos.isEmpty
                          ? 'No todos yet'
                          : task.finished
                          ? 'Finished'
                          : task.restingOn(_tasks.today)
                          ? 'Done for now'
                          : '${count(task.leftCountOn(_tasks.today), 'todo')} '
                                'to go',
                      style: context.text.bodyLarge!.copyWith(color: ink),
                    ),
                    if (badge != null) ...[const SizedBox(height: 10), badge],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: SizedBox(
                  height: 190,
                  child: StoneStack(
                    done: task.doneCountOn(_tasks.today),
                    total: task.todos.length,
                    color: paler(color),
                    outline: ink.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _composer(BuildContext context, Task task) {
    final color = Color(task.color);
    return Material(
      color: context.colors.surface,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newTodo,
                      focusNode: _focus,
                      maxLength: 200,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      decoration: InputDecoration(
                        hintText: 'Add a todo',
                        counterText: '',
                        fillColor: context.colors.ground,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: _add,
                    tooltip: 'Add todo',
                    style: IconButton.styleFrom(
                      fixedSize: const Size(54, 54),
                      backgroundColor: color,
                      foregroundColor: onColor(color),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
