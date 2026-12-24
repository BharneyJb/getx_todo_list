import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/category.dart';
import '../data/task.dart';
import 'choice.dart';
import 'color_picker.dart';
import 'form_sheet.dart';

/// Creates a task, or edits [task] if it is given. Returns the task's id, or
/// null if the sheet was closed without saving.
Future<int?> showTaskSheet(BuildContext context, {Task? task}) =>
    showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TaskSheet(task: task),
    );

class _TaskSheet extends StatefulWidget {
  final Task? task;
  const _TaskSheet({this.task});

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  final _tasks = Get.find<TaskController>();
  late final _title = TextEditingController(text: widget.task?.title);
  late int _icon = widget.task?.icon ?? taskIcons.keys.first;
  // New tasks start with the next colour along, so neighbours differ.
  late Color _color = widget.task == null
      ? stoneColors[(_tasks.tasks.length + 1) % stoneColors.length]
      : Color(widget.task!.color);
  late DateTime? _deadline = widget.task?.deadline;
  late TaskPriority _priority = widget.task?.priority ?? TaskPriority.normal;
  late TaskCategory? _category = widget.task?.category;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give your task a name');
      return;
    }
    final color = _color.toARGB32();
    final task = widget.task;
    final int id;
    if (task == null) {
      id = _tasks
          .addTask(
            title: title,
            icon: _icon,
            color: color,
            deadline: _deadline,
            priority: _priority,
            category: _category,
          )
          .id;
    } else {
      id = task.id;
      _tasks.editTask(
        id,
        title: title,
        icon: _icon,
        color: color,
        deadline: _deadline,
        priority: _priority,
        category: _category,
      );
    }
    Navigator.pop(context, id);
  }

  /// Picks a category, or none if it was picked already. A new task also gets
  /// its icon.
  void _pickCategory(TaskCategory category) => setState(() {
    _category = _category == category ? null : category;
    if (widget.task == null && _category != null) _icon = category.icon;
  });

  Future<void> _pickDeadline() async {
    final today = _tasks.today;
    final initial = _deadline ?? addDays(today, 7);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(today) ? initial : today,
      lastDate: DateTime(today.year + 10),
      helpText: 'Finish by',
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  @override
  Widget build(BuildContext context) {
    final deadline = _deadline;
    return FormSheet(
      fields: [
        Text(
          widget.task == null ? 'New task' : 'Edit task',
          style: context.text.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Something bigger you want to finish. You’ll break it into todos '
          'next.',
          style: context.text.bodyMedium!.copyWith(color: context.colors.muted),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: widget.task == null,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          decoration: InputDecoration(
            hintText: 'Like “Plan the wedding”',
            counterText: '',
            errorText: _error,
            prefixIcon: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _color,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(iconFor(_icon), color: onColor(_color)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Category', style: context.text.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in TaskCategory.values)
              Choice(
                label: category.label,
                icon: iconFor(category.icon),
                selected: _category == category,
                onTap: () => _pickCategory(category),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Finish by', style: context.text.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Choice(
              label: 'No deadline',
              selected: deadline == null,
              onTap: () => setState(() => _deadline = null),
            ),
            Choice(
              label: deadline == null
                  ? 'Pick a day'
                  : describeDay(deadline, _tasks.today),
              icon: Icons.calendar_today_rounded,
              selected: deadline != null,
              onTap: _pickDeadline,
            ),
            Choice(
              label: 'Pick for me',
              icon: Icons.shuffle_rounded,
              selected: false,
              onTap: () => setState(
                () => _deadline = _tasks.planner().pickDeadline(_priority),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Priority', style: context.text.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (priority, label) in const [
              (TaskPriority.relaxed, 'Low'),
              (TaskPriority.normal, 'Medium'),
              (TaskPriority.urgent, 'High'),
            ])
              Choice(
                label: label,
                selected: _priority == priority,
                onTap: () => setState(() => _priority = priority),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Colour', style: context.text.titleMedium),
        const SizedBox(height: 6),
        StoneColorPicker(
          selected: _color,
          onChanged: (i) => setState(() => _color = stoneColors[i]),
        ),
        const SizedBox(height: 20),
        Text('Icon', style: context.text.titleMedium),
        const SizedBox(height: 6),
        Wrap(
          children: [
            for (final MapEntry(:key, :value) in taskIcons.entries)
              IconButton(
                onPressed: () => setState(() => _icon = key),
                isSelected: _icon == key,
                style: IconButton.styleFrom(
                  fixedSize: const Size(52, 52),
                  backgroundColor: _icon == key ? _color : null,
                  foregroundColor: _icon == key
                      ? onColor(_color)
                      : context.colors.muted,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: Icon(value),
              ),
          ],
        ),
      ],
      button: FilledButton(
        onPressed: _save,
        child: Text(widget.task == null ? 'Create task' : 'Save task'),
      ),
    );
  }
}
