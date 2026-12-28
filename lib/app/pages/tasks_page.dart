import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/category.dart';
import '../data/task.dart';
import '../widgets/choice.dart';
import '../widgets/stone_stack.dart';
import '../widgets/urgency_badge.dart';
import 'import_page.dart';
import 'task_page.dart';

/// Every task, each shown as the stack of stones its todos are building.
class TasksPage extends StatefulWidget {
  final VoidCallback onNewTask;
  const TasksPage({super.key, required this.onNewTask});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  /// Shows only this category, or all of them if null.
  TaskCategory? _category;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<TaskController>();
    // Taller cards leave room for large text.
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayFor(context.colors.ground),
      child: SafeArea(
        bottom: false,
        child: Obx(() {
          final tasks = [...controller.tasks]
            ..sort(Task.mostPressingFirst(controller.today));
          final used = {for (final task in tasks) ?task.category};
          // The last task of a category can be deleted while it's picked.
          final category = used.contains(_category) ? _category : null;
          if (category != null) {
            tasks.removeWhere((task) => task.category != category);
          }
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Tasks',
                              style: context.text.displaySmall,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => Get.to(() => const ImportPage()),
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('Import'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tasks.isEmpty
                            ? 'A task is something bigger you want to finish. '
                                  'Each todo you do adds a stone to its stack.'
                            : 'The most pressing come first.',
                        style: context.text.bodyLarge!.copyWith(
                          color: context.colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (used.isNotEmpty)
                SliverToBoxAdapter(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Row(
                      spacing: 8,
                      children: [
                        Choice(
                          label: 'All',
                          selected: category == null,
                          onTap: () => setState(() => _category = null),
                        ),
                        for (final option in TaskCategory.values)
                          if (used.contains(option))
                            Choice(
                              label: option.label,
                              icon: iconFor(option.icon),
                              selected: category == option,
                              onTap: () => setState(() => _category = option),
                            ),
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    mainAxisExtent: 150 + 122 * scale,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  delegate: SliverChildListDelegate([
                    for (final task in tasks)
                      TaskCard(key: ValueKey(task.id), task: task),
                    _NewTaskCard(onTap: widget.onNewTask),
                  ]),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class TaskCard extends StatelessWidget {
  final Task task;
  const TaskCard({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    final color = Color(task.color);
    final today = Get.find<TaskController>().today;
    final badge = UrgencyBadge.of(task, today);
    final status = task.todos.isEmpty
        ? 'No todos yet'
        : task.finished
        ? 'Finished'
        : task.restingOn(today)
        ? 'Done for now'
        : '${task.doneCountOn(today)} of ${count(task.todos.length, 'todo')}';
    return Material(
      color: context.soften(color),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Get.to(() => TaskPage(taskId: task.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium!.copyWith(fontSize: 17),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(iconFor(task.icon), size: 22),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                status,
                style: context.text.labelMedium!.copyWith(
                  color: context.colors.ink.withValues(alpha: 0.75),
                ),
              ),
              if (badge != null) ...[const SizedBox(height: 8), badge],
              const SizedBox(height: 12),
              Expanded(
                child: StoneStack(
                  done: task.doneCountOn(today),
                  total: task.todos.length,
                  color: color,
                  outline: context.colors.ink.withValues(alpha: 0.32),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewTaskCard extends StatelessWidget {
  final VoidCallback onTap;
  const _NewTaskCard({required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(28),
      side: BorderSide(color: context.colors.line, width: 2),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_rounded, size: 32, color: context.colors.muted),
          const SizedBox(height: 6),
          Text(
            'New task',
            style: context.text.labelLarge!.copyWith(
              color: context.colors.muted,
            ),
          ),
        ],
      ),
    ),
  );
}
