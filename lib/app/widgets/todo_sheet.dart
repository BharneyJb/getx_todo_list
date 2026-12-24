import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';
import '../data/todo.dart';
import 'choice.dart';
import 'form_sheet.dart';
import 'messages.dart';
import 'reminder_setup.dart';
import 'task_sheet.dart';

/// Adds a todo, or edits [todo] if it is given.
Future<void> showTodoSheet(
  BuildContext context, {
  int? taskId,
  Todo? todo,
  DateTime? due,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _TodoSheet(taskId: taskId, todo: todo, due: due),
);

class _TodoSheet extends StatefulWidget {
  final int? taskId;
  final Todo? todo;
  final DateTime? due;
  const _TodoSheet({this.taskId, this.todo, this.due});

  @override
  State<_TodoSheet> createState() => _TodoSheetState();
}

class _TodoSheetState extends State<_TodoSheet> {
  final _tasks = Get.find<TaskController>();
  late final _title = TextEditingController(text: widget.todo?.title);
  late int? _taskId = widget.taskId ?? _tasks.tasks.firstOrNull?.id;
  late DateTime? _due = widget.todo == null ? widget.due : widget.todo!.due;
  late int? _remindAt = widget.todo?.remindAt;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    final taskId = _taskId;
    if (title.isEmpty) {
      setState(() => _error = 'Write what needs doing');
      return;
    }
    if (taskId == null) {
      setState(() => _error = 'Pick a task for this todo');
      return;
    }
    final old = widget.todo;
    final saved = old == null
        ? _tasks.addTodo(
            taskId,
            Todo.create(title, due: _due, remindAt: _remindAt),
          )
        : _tasks.editTodo(
            taskId,
            old.edited(title: title, due: _due, remindAt: _remindAt),
          );
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _error = 'That todo is already on this task');
    }
  }

  void _delete() {
    // The sheet is about to close, so the message goes on the page below.
    final page = Navigator.of(context).context;
    final undo = _tasks.deleteTodo(widget.taskId!, widget.todo!);
    Navigator.pop(context);
    showMessage(page, 'Todo deleted', undo: undo);
  }

  void _setDue(DateTime? day) => setState(() {
    _due = day;
    if (day == null) _remindAt = null;
  });

  Future<void> _pickDate() async {
    final today = _tasks.today;
    final initial = _due ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(today) ? initial : today,
      lastDate: DateTime(today.year + 5),
    );
    if (picked != null) _setDue(picked);
  }

  Future<void> _pickTime() async {
    final now = _remindAt ?? 9 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
      helpText: 'Remind me at',
    );
    if (picked == null || !mounted) return;
    setState(() => _remindAt = picked.hour * 60 + picked.minute);
    await _checkAllowed();
  }

  /// Takes the reminder off again if the person won't allow notifications.
  Future<void> _checkAllowed() async {
    final allowed = await prepareReminders(context);
    if (allowed || !mounted) return;
    setState(() {
      _remindAt = null;
      _error =
          'Reminders need notifications. Turn them on for this app in your '
          'phone’s settings.';
    });
  }

  /// Picks a free day and time that suits the task.
  Future<void> _pickForMe(Task task) async {
    final todo = widget.todo ?? Todo.create('');
    final time = _tasks.planner().planTodos(task, [todo]).single.time;
    setState(() {
      _due = dayOf(time);
      _remindAt = time.hour * 60 + time.minute;
    });
    await _checkAllowed();
  }

  Future<void> _newTask() async {
    final id = await showTaskSheet(context);
    if (id != null && mounted) setState(() => _taskId = id);
  }

  @override
  Widget build(BuildContext context) {
    final today = _tasks.today;
    final tomorrow = addDays(today, 1);
    final due = _due;
    final custom = due != null && due != today && due != tomorrow;
    final task = _taskId == null ? null : _tasks.taskById(_taskId!);
    return FormSheet(
      fields: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.todo == null ? 'New todo' : 'Edit todo',
                style: context.text.headlineMedium,
              ),
            ),
            if (widget.todo != null)
              IconButton(
                onPressed: _delete,
                tooltip: 'Delete todo',
                icon: const Icon(Icons.delete_outline_rounded),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: widget.todo == null,
          minLines: 1,
          maxLines: 4,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          decoration: InputDecoration(
            hintText: 'One small step, like “Email Ada”',
            counterText: '',
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        const _Label('Part of which task?'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in _tasks.tasks)
              Choice(
                label: option.title,
                icon: iconFor(option.icon),
                color: Color(option.color),
                selected: option.id == task?.id,
                onTap: () => setState(() {
                  _taskId = option.id;
                  _error = null;
                }),
              ),
            Choice(
              label: 'New task',
              icon: Icons.add_rounded,
              selected: false,
              onTap: _newTask,
            ),
          ],
        ),
        const _Label('When?'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Choice(
              label: 'Anytime',
              selected: due == null,
              onTap: () => _setDue(null),
            ),
            Choice(
              label: 'Today',
              selected: due == today,
              onTap: () => _setDue(today),
            ),
            Choice(
              label: 'Tomorrow',
              selected: due == tomorrow,
              onTap: () => _setDue(tomorrow),
            ),
            if (task != null)
              Choice(
                label: 'Pick for me',
                icon: Icons.shuffle_rounded,
                selected: false,
                onTap: () => _pickForMe(task),
              ),
            Choice(
              label: custom ? describeDay(due, today) : 'Pick a day',
              icon: Icons.calendar_today_rounded,
              selected: custom,
              onTap: _pickDate,
            ),
            if (due != null)
              Choice(
                label: _remindAt == null
                    ? 'Remind me'
                    : 'Remind me at ${describeTime(_remindAt!)}',
                icon: Icons.notifications_rounded,
                selected: _remindAt != null,
                onTap: _pickTime,
              ),
            if (_remindAt != null)
              IconButton(
                onPressed: () => setState(() => _remindAt = null),
                tooltip: 'Remove reminder',
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
        if (due != null &&
            task?.deadline != null &&
            due.isAfter(task!.deadline!))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'That’s after the task’s deadline, '
              '${describeDay(task.deadline!, today)}.',
              style: context.text.bodyMedium!.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
      button: FilledButton(
        onPressed: _save,
        child: Text(widget.todo == null ? 'Add todo' : 'Save todo'),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(text, style: context.text.titleMedium),
  );
}
