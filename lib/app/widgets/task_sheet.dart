import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';
import 'color_picker.dart';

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
      id = _tasks.addTask(title: title, icon: _icon, color: color).id;
    } else {
      id = task.id;
      _tasks.editTask(id, title: title, icon: _icon, color: color);
    }
    Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.task == null ? 'New task' : 'Edit task',
            style: context.text.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Something bigger you want to finish. You’ll break it into todos '
            'next.',
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.muted,
            ),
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
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _save,
              child: Text(widget.task == null ? 'Create task' : 'Save task'),
            ),
          ),
        ],
      ),
    );
  }
}
