import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../controllers/voice_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/repeat.dart';
import '../data/task.dart';
import '../data/todo.dart';
import '../pages/note_page.dart';
import 'choice.dart';
import 'form_sheet.dart';
import 'messages.dart';
import 'reminder_setup.dart';
import 'repeat_picker.dart';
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
  late final _notes = TextEditingController(text: widget.todo?.notes);
  late int? _taskId = widget.taskId ?? _tasks.tasks.firstOrNull?.id;
  late DateTime? _due = widget.todo == null ? widget.due : widget.todo!.due;
  late List<int> _times = widget.todo?.times ?? const [];
  late Repeat? _repeat = widget.todo?.repeat;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Returns whether it was saved.
  bool _save() {
    final title = _title.text.trim();
    final taskId = _taskId;
    if (title.isEmpty) {
      setState(() => _error = 'Write what needs doing');
      return false;
    }
    if (taskId == null) {
      setState(() => _error = 'Pick a task for this todo');
      return false;
    }
    // A voice note may have been written down since this opened.
    final before = widget.todo;
    final old = before == null
        ? null
        : _tasks.itemById(before.id)?.todo ?? before;
    final typed = _notes.text.trim();
    final notes = typed == before?.notes ? old!.notes : typed;
    // The first day has to be one that the todo repeats on.
    final due = _repeat?.from(_due!) ?? _due;
    final saved = old == null
        ? _tasks.addTodo(
            taskId,
            Todo.create(
              title,
              notes: notes,
              due: due,
              times: _times,
              repeat: _repeat,
            ),
          )
        : _tasks.editTodo(
            taskId,
            old.edited(
              title: title,
              notes: notes,
              due: due,
              times: _times,
              repeat: _repeat,
            ),
          );
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _error = 'That todo is already on this task');
    }
    return saved;
  }

  /// Saves first, because the words end up in the notes.
  void _record() {
    if (!_save()) return;
    Get.to(() => NotePage(todoId: widget.todo!.id, record: true));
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
    if (day == null) {
      _times = const [];
      _repeat = null;
      return;
    }
    // Follows the day, unless several days were chosen.
    final repeat = _repeat;
    if (repeat?.unit == RepeatUnit.month) {
      _repeat = Repeat.monthly(day.day, every: repeat!.every);
    } else if (repeat?.weekdays.length == 1) {
      _repeat = Repeat.weekly([day.weekday], every: repeat!.every);
    }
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

  /// Picks a time to be reminded at, instead of [old] if it is given.
  Future<void> _pickTime([int? old]) async {
    // Another reminder is most likely wanted a few hours after the last.
    final now =
        old ?? (_times.isEmpty ? 9 * 60 : (_times.last + 180).clamp(0, 1439));
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
      helpText: 'Remind me at',
    );
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    setState(
      () => _times = {
        for (final time in _times)
          if (time != old) time,
        minutes,
      }.toList()..sort(),
    );
    await _checkAllowed();
  }

  /// Takes the reminder off again if the person won't allow notifications.
  Future<void> _checkAllowed() async {
    final allowed = await prepareReminders(context);
    if (allowed || !mounted) return;
    setState(() {
      _times = const [];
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
      _times = [time.hour * 60 + time.minute];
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
        const SizedBox(height: 10),
        TextField(
          controller: _notes,
          minLines: 1,
          maxLines: 8,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Notes (optional)'),
        ),
        if (widget.todo != null && Get.find<VoiceController>().supported)
          TextButton.icon(
            onPressed: _record,
            icon: const Icon(Icons.mic_rounded),
            label: const Text('Add a voice note'),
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
          ],
        ),
        if (due != null) ...[
          const _Label('Reminders'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final time in _times)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Choice(
                        label: describeTime(time),
                        icon: Icons.notifications_rounded,
                        selected: true,
                        onTap: () => _pickTime(time),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(
                        () => _times = [
                          for (final other in _times)
                            if (other != time) other,
                        ],
                      ),
                      tooltip: 'Remove the ${describeTime(time)} reminder',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              if (_times.length < 6)
                Choice(
                  label: _times.isEmpty ? 'Remind me' : 'Add another time',
                  icon: _times.isEmpty
                      ? Icons.notifications_rounded
                      : Icons.add_rounded,
                  selected: false,
                  onTap: _pickTime,
                ),
            ],
          ),
        ],
        const _Label('Repeat'),
        RepeatPicker(
          repeat: _repeat,
          day: due ?? today,
          onChanged: (repeat) => setState(() {
            _repeat = repeat;
            if (repeat != null) _due ??= today;
          }),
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
