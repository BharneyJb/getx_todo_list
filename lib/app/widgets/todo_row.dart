import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';
import '../data/todo.dart';
import '../pages/note_page.dart';
import 'complete.dart';
import 'messages.dart';
import 'stone_stack.dart';
import 'todo_sheet.dart';
import 'urgency_badge.dart';

/// One todo. Tap the stone to complete it, the text to edit it or read its
/// notes, or swipe to delete it.
class TodoRow extends StatefulWidget {
  final Task task;
  final Todo todo;

  /// Whether to say which task the todo belongs to.
  final bool showTask;

  const TodoRow({
    super.key,
    required this.task,
    required this.todo,
    this.showTask = false,
  });

  @override
  State<TodoRow> createState() => _TodoRowState();
}

class _TodoRowState extends State<TodoRow> {
  final _tasks = Get.find<TaskController>();

  /// True for the moment between tapping the stone and the todo moving away,
  /// so that the tick can be seen.
  bool _toggling = false;

  Future<void> _toggle() async {
    if (_toggling) return;
    setState(() => _toggling = true);
    HapticFeedback.mediumImpact();
    final completing = !widget.todo.settledOn(_tasks.today);
    // Taken now because this row may be gone by the time they are used.
    final navigator = Navigator.of(context);
    await Future<void>.delayed(const Duration(milliseconds: 320));
    if (completing) {
      completeTodo(navigator, widget.task.id, widget.todo);
    } else {
      _tasks.toggleTodo(widget.task.id, widget.todo);
    }
    if (mounted) setState(() => _toggling = false);
  }

  void _delete() {
    final undo = _tasks.deleteTodo(widget.task.id, widget.todo);
    showMessage(context, 'Todo deleted', undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final todo = widget.todo;
    final checked = todo.settledOn(_tasks.today) != _toggling;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Dismissible(
          key: ValueKey(todo.id),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => _delete(),
          background: Container(
            color: const Color(0xFFD63B2F),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: const Icon(Icons.delete_rounded, color: Colors.white),
          ),
          child: Material(
            color: context.colors.surface,
            child: Row(
              children: [
                const SizedBox(width: 6),
                StoneCheck(
                  checked: checked,
                  color: Color(widget.task.color),
                  label: checked
                      ? 'Mark ${todo.title} as not done'
                      : 'Mark ${todo.title} as done',
                  onTap: _toggle,
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => todo.notes.isEmpty && todo.voiceNotes.isEmpty
                        ? showTodoSheet(
                            context,
                            taskId: widget.task.id,
                            todo: todo,
                          )
                        : Get.to(() => NotePage(todoId: todo.id)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 60),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 10, 16, 10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              todo.title,
                              style: context.text.bodyLarge!.copyWith(
                                color: checked
                                    ? context.colors.muted
                                    : context.colors.ink,
                                decoration: checked
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            ..._details(context),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _details(BuildContext context) {
    final todo = widget.todo;
    final muted = context.colors.muted;
    final style = context.text.labelMedium!.copyWith(color: muted);
    final due = todo.due;
    final late = todo.isMissed(_tasks.today);
    final settled = todo.settledOn(_tasks.today);
    final snoozedTo = todo.snoozedTo;
    // The time still to come, if one was asked for.
    final times = snoozedTo != null && snoozedTo.isAfter(_tasks.now())
        ? [snoozedTo.hour * 60 + snoozedTo.minute]
        : todo.times;
    final dueStyle = !late
        ? style
        : style.copyWith(
            color: Theme.of(context).colorScheme.error,
            fontWeight: FontWeight.w600,
          );
    final details = [
      if (widget.showTask)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(iconFor(widget.task.icon), size: 15, color: muted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                widget.task.title,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      // On the Today screen, the section heading already says it's today.
      if (due != null &&
          !todo.done &&
          !(widget.showTask && due == _tasks.today))
        Text(
          settled
              ? 'Next: ${describeDay(due, _tasks.today)}'
              : describeDay(due, _tasks.today),
          style: dueStyle,
        ),
      if (todo.repeat != null)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.repeat_rounded, size: 15, color: muted),
            const SizedBox(width: 4),
            Flexible(child: Text(todo.repeat!.label, style: style)),
          ],
        ),
      if (times.isNotEmpty && !settled)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications_rounded, size: 14, color: muted),
            const SizedBox(width: 3),
            Flexible(
              child: Text(times.map(describeTime).join(', '), style: style),
            ),
          ],
        ),
      if (todo.notes.isNotEmpty)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notes_rounded, size: 15, color: muted),
            const SizedBox(width: 4),
            Flexible(child: Text('Notes', style: style)),
          ],
        ),
      if (todo.voiceNotes.isNotEmpty)
        Icon(
          Icons.mic_rounded,
          size: 15,
          color: muted,
          semanticLabel: 'Has a voice note',
        ),
      if (widget.showTask && !todo.done)
        ?UrgencyBadge.of(widget.task, _tasks.today, onlyPressing: true),
    ];
    if (details.isEmpty) return const [];
    return [
      const SizedBox(height: 4),
      Wrap(spacing: 12, runSpacing: 2, children: details),
    ];
  }
}
