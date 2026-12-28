import 'package:get/get.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/device.dart';
import '../data/import_item.dart';
import '../data/plan_reader.dart';
import '../data/todo.dart';
import '../pages/task_page.dart';
import 'form_sheet.dart';
import 'messages.dart';
import 'reminder_setup.dart';
import 'task_picker.dart';

/// Lets someone choose what to bring in from a file.
Future<void> importFile(BuildContext context, PickedFile file) async {
  final text = textFrom(file.bytes);
  if (text == null) {
    showMessage(
      context,
      'I can only read calendar (.ics), CSV and text files. Try saving it as '
      'one of those.',
    );
    return;
  }
  await importText(context, text, name: _nameOf(file.name));
}

/// A file's name without its ending.
String _nameOf(String file) =>
    file.replaceFirst(RegExp(r'\.\w{1,5}$'), '').replaceAll('_', ' ').trim();

/// Lets someone choose what to bring in from a plan they wrote or copied.
Future<void> importText(
  BuildContext context,
  String text, {
  String? name,
}) async {
  final found = readPlan(text, now: Get.find<TaskController>().now());
  if (found.items.isEmpty) {
    showMessage(context, 'I couldn’t find any todos in that');
    return;
  }
  final taskId = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ImportSheet(found.items, found.name ?? name ?? 'My plan'),
  );
  if (taskId != null) Get.to(() => TaskPage(taskId: taskId));
}

class _ImportSheet extends StatefulWidget {
  final List<ImportItem> items;
  final String name;
  const _ImportSheet(this.items, this.name);

  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  final _tasks = Get.find<TaskController>();
  late final _target = TaskTarget(_tasks, widget.name);
  late final _known = {
    for (final task in _tasks.tasks)
      for (final todo in task.todos) (todo.title, todo.due),
  };
  late final _chosen = {
    for (final item in widget.items)
      if (_reason(item) == null) item,
  };
  int _dayTime = CalendarController.wholeDayAt;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  /// Why something isn't chosen to begin with.
  String? _reason(ImportItem item) {
    final todo = item.toTodo();
    if (_known.contains((todo.title, todo.due))) return 'Already here';
    if (_passed(item)) return 'Passed';
    return null;
  }

  bool _passed(ImportItem item) {
    final due = item.due;
    final now = _tasks.now();
    if (due == null || item.repeat != null) return false;
    return due.isBefore(_tasks.today) ||
        due == _tasks.today &&
            item.times.isNotEmpty &&
            item.times.last < now.hour * 60 + now.minute;
  }

  Future<void> _save() async {
    if (_saving || _chosen.isEmpty) return;
    if (!_target.valid) {
      setState(() => _error = 'Give your task a name');
      return;
    }
    final todos = <Todo>[
      for (final item in widget.items)
        if (_chosen.contains(item)) item.toTodo(remindAt: _dayTime),
    ];
    // The sheet is about to close, so the message goes on the page below.
    final page = Navigator.of(context).context;
    setState(() => _saving = true);
    // Without permission, the todos are still worth having.
    if (todos.any((todo) => todo.times.isNotEmpty)) {
      await prepareReminders(context);
    }
    if (!mounted) return;
    final existing = _target.taskId;
    final taskId = existing ?? _target.create(todos: todos);
    if (existing != null) _tasks.changeTodos(existing, add: todos);
    Navigator.pop(context, taskId);
    if (!page.mounted) return;
    showMessage(
      page,
      '${count(todos.length, 'todo')} added',
      undo: () {
        if (existing != null) {
          _tasks.changeTodos(existing, remove: todos);
          return;
        }
        _tasks.deleteTask(taskId);
      },
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _dayTime ~/ 60, minute: _dayTime % 60),
      helpText: 'Remind me at',
    );
    if (picked != null && mounted) {
      setState(() => _dayTime = picked.hour * 60 + picked.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final all = _chosen.length == items.length;
    final untimed = _chosen.any(
      (item) => item.due != null && item.times.isEmpty,
    );
    return FormSheet(
      fields: [
        Text(
          '${count(items.length, 'todo')} found',
          style: context.text.headlineMedium,
        ),
        const SizedBox(height: 16),
        TaskPicker(
          target: _target,
          error: _error,
          onChanged: () => setState(() => _error = null),
        ),
        if (untimed) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _pickTime,
            icon: const Icon(Icons.notifications_rounded),
            label: Text(
              'Days without a time: remind me at ${describeTime(_dayTime)}',
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                '${_chosen.length} chosen',
                style: context.text.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                all ? _chosen.clear() : _chosen.addAll(items);
              }),
              child: Text(all ? 'Choose none' : 'Choose all'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: CheckboxListTile(
                value: _chosen.contains(item),
                onChanged: (on) => setState(
                  () => on! ? _chosen.add(item) : _chosen.remove(item),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
                title: Text(
                  item.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyLarge,
                ),
                subtitle: _details(item),
              ),
            ),
          ),
      ],
      button: FilledButton(
        onPressed: _chosen.isEmpty || _saving ? null : _save,
        child: Text(
          _chosen.isEmpty
              ? 'Choose what to add'
              : 'Add ${count(_chosen.length, 'todo')}',
        ),
      ),
    );
  }

  Widget? _details(ImportItem item) {
    final details = [
      ?_reason(item),
      if (item.due != null) describeDay(item.due!, _tasks.today),
      if (item.times.isNotEmpty) item.times.map(describeTime).join(', '),
      ?item.repeat?.label,
      if (item.onlyOnce) 'Only this day, not its repeats',
      if (item.notes.isNotEmpty) 'With notes',
    ];
    if (details.isEmpty) return null;
    return Text(
      details.join(' · '),
      style: context.text.labelMedium!.copyWith(color: context.colors.muted),
    );
  }
}
