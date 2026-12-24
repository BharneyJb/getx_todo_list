import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import 'choice.dart';
import 'complete.dart';
import 'messages.dart';

/// Goes through todos that were missed, or are still left today, and finds
/// each one a new day.
Future<void> showCatchUpSheet(BuildContext context) async {
  final navigator = Navigator.of(context);
  final dropped = <VoidCallback>[];
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CatchUpSheet(dropped),
  );
  if (dropped.isEmpty || !navigator.mounted) return;
  showMessage(
    navigator.context,
    '${count(dropped.length, 'todo')} deleted',
    undo: () {
      for (final undo in dropped.reversed) {
        undo();
      }
    },
  );
}

class _CatchUpSheet extends StatefulWidget {
  /// Ways to bring back todos that were deleted here.
  final List<VoidCallback> dropped;
  const _CatchUpSheet(this.dropped);

  @override
  State<_CatchUpSheet> createState() => _CatchUpSheetState();
}

class _CatchUpSheetState extends State<_CatchUpSheet> {
  final _tasks = Get.find<TaskController>();

  /// The todos to go through. Fixed, so that answered ones don't come back.
  late final _ids = [for (final item in _tasks.unfinished) item.todo.id];

  List<TodoItem> get _items => [for (final id in _ids) ?_tasks.itemById(id)];

  void _answered(int id, VoidCallback action) {
    // Closes first, because finishing a task opens a dialog of its own.
    if (_ids.length == 1) Navigator.pop(context);
    action();
    if (mounted) setState(() => _ids.remove(id));
  }

  void _move(TodoItem item, DateTime day) =>
      _answered(item.todo.id, () => _tasks.moveTo(item, day));

  Future<void> _pickDay(TodoItem item) async {
    final today = _tasks.today;
    final day = await showDatePicker(
      context: context,
      initialDate: addDays(today, 1),
      firstDate: today,
      lastDate: DateTime(today.year + 5),
    );
    if (day != null && mounted) _move(item, day);
  }

  @override
  Widget build(BuildContext context) {
    final today = _tasks.today;
    final tomorrow = addDays(today, 1);
    final items = _items;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            children: [
              Text('Let’s catch up', style: context.text.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'Have you done these? If not, give each one a new day.',
                style: context.text.bodyLarge!.copyWith(
                  color: context.colors.muted,
                ),
              ),
              const SizedBox(height: 16),
              for (final item in items) _card(context, item, today, tomorrow),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                for (final item in items) {
                  _tasks.moveTo(item, tomorrow);
                }
                Navigator.pop(context);
              },
              child: Text(
                items.length == 1
                    ? 'Move it to tomorrow'
                    : 'Move all ${items.length} to tomorrow',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(
    BuildContext context,
    TodoItem item,
    DateTime today,
    DateTime tomorrow,
  ) {
    final (:task, :todo) = item;
    final navigator = Navigator.of(context);
    final muted = context.text.labelMedium!.copyWith(
      color: context.colors.muted,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(todo.title, style: context.text.titleMedium),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    iconFor(task.icon),
                    size: 15,
                    color: context.colors.muted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${task.title} · ${describeDay(todo.due!, today)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Choice(
                    label: 'Done',
                    icon: Icons.check_rounded,
                    color: Color(task.color),
                    selected: true,
                    onTap: () => _answered(
                      todo.id,
                      () => completeTodo(navigator, task.id, todo),
                    ),
                  ),
                  if (todo.isMissed(today))
                    Choice(
                      label: 'Today',
                      selected: false,
                      onPanel: true,
                      onTap: () => _move(item, today),
                    ),
                  Choice(
                    label: 'Tomorrow',
                    selected: false,
                    onPanel: true,
                    onTap: () => _move(item, tomorrow),
                  ),
                  Choice(
                    label: 'Pick a day',
                    icon: Icons.calendar_today_rounded,
                    selected: false,
                    onPanel: true,
                    onTap: () => _pickDay(item),
                  ),
                  Choice(
                    label: 'Delete',
                    selected: false,
                    onPanel: true,
                    onTap: () => _answered(
                      todo.id,
                      () =>
                          widget.dropped.add(_tasks.deleteTodo(task.id, todo)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
