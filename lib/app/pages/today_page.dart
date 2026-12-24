import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/task.dart';
import '../widgets/catch_up_sheet.dart';
import '../widgets/hero_header.dart';
import '../widgets/pebble.dart';
import '../widgets/plan_sheet.dart';
import '../widgets/todo_row.dart';
import '../widgets/todo_sheet.dart';

/// Every todo that matters now, whichever task it belongs to.
class TodayPage extends StatelessWidget {
  final VoidCallback onNewTask;
  const TodayPage({super.key, required this.onNewTask});

  @override
  Widget build(BuildContext context) {
    final tasks = Get.find<TaskController>();
    final profile = Get.find<ProfileController>();
    return Obx(() {
      final sections = [
        ('Missed', tasks.overdue),
        ('Today', tasks.dueToday),
        ('Coming up', tasks.upcoming),
        ('Anytime', tasks.anytime),
        ('Done today', tasks.doneToday),
      ].where((section) => section.$2.isNotEmpty).toList();
      final hasOpen = sections.any((section) => section.$1 != 'Done today');
      return ListView(
        padding: const EdgeInsets.only(bottom: 104),
        children: [
          _Header(profile: profile.value, tasks: tasks),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!hasOpen)
                      _Empty(
                        hasTasks: tasks.tasks.isNotEmpty,
                        onNewTask: onNewTask,
                      ),
                    if (tasks.unplannedCount > 0)
                      _PlanCard(waiting: tasks.unplannedCount),
                    for (final (title, items) in sections) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 20, 6, 10),
                        child: title == 'Missed'
                            ? Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      style: context.text.titleLarge,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => showCatchUpSheet(context),
                                    child: const Text('Catch up'),
                                  ),
                                ],
                              )
                            : Text(title, style: context.text.titleLarge),
                      ),
                      for (final (:task, :todo) in items)
                        TodoRow(
                          key: ValueKey((todo.id, todo.due, todo.done)),
                          task: task,
                          todo: todo,
                          showTask: true,
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

class _Header extends StatelessWidget {
  final Profile profile;
  final TaskController tasks;
  const _Header({required this.profile, required this.tasks});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = colors.onAccent;
    final now = tasks.now();
    final done = tasks.doneOn(tasks.today);
    final met = done >= profile.dailyGoal;
    final sleepy = now.hour < 5 || now.hour >= 22;
    final hello = switch (now.hour) {
      < 5 => 'Still up',
      < 12 => 'Morning',
      < 17 => 'Afternoon',
      _ => 'Evening',
    };
    // A pebble in the header's own colour would vanish into it.
    final buddy = paler(colors.accent);
    return HeroHeader(
      color: colors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat('EEEE, d MMMM').format(now),
            style: context.text.labelLarge!.copyWith(
              color: ink,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name.isEmpty ? hello : '$hello, ${profile.name}',
                      style: context.text.displaySmall!.copyWith(color: ink),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _line(met: met, sleepy: sleepy),
                      style: context.text.bodyLarge!.copyWith(color: ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              PebbleBuddy(
                color: buddy,
                face: profile.face,
                size: 124,
                mood: met
                    ? PebbleMood.happy
                    : sleepy
                    ? PebbleMood.sleepy
                    : PebbleMood.calm,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Semantics(
            label: '$done of ${profile.dailyGoal} todos done today',
            excludeSemantics: true,
            child: Row(
              children: [
                Flexible(
                  child: Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (var i = 0; i < profile.dailyGoal; i++)
                        CustomPaint(
                          size: const Size(25, 20),
                          painter: _GoalStone(ink, i < done, i),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  met ? '$done done today' : '$done of ${profile.dailyGoal}',
                  style: context.text.labelLarge!.copyWith(color: ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _line({required bool met, required bool sleepy}) {
    final late = tasks.overdue.length;
    final due = tasks.dueToday.length;
    if (met) return 'You hit your goal. Anything else is a bonus.';
    if (sleepy) return 'It’s late. This can wait for tomorrow.';
    final pressing = tasks.tasks.where((task) {
      final urgency = task.urgencyOn(tasks.today);
      return task.deadline != null && urgency.index >= Urgency.urgent.index;
    }).toList()..sort(Task.mostPressingFirst(tasks.today));
    if (pressing.isNotEmpty) {
      final task = pressing.first;
      final due = describeDeadline(task.deadline!, tasks.today);
      return '${task.title} is ${due.toLowerCase()}.';
    }
    if (late > 0) return '${count(late, 'todo')} slipped. Pick one to rescue.';
    if (due > 0) return '${count(due, 'todo')} for today. Start small.';
    if (tasks.anytime.isNotEmpty) return 'Nothing due today. Pick any stone.';
    return 'A clear day.';
  }
}

class _GoalStone extends CustomPainter {
  final Color color;
  final bool filled;
  final int seed;
  _GoalStone(this.color, this.filled, this.seed);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    stonePath((Offset.zero & size).deflate(1), seed),
    Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = 1.8,
  );

  @override
  bool shouldRepaint(_GoalStone old) =>
      old.color != color || old.filled != filled;
}

/// Offers to find times for todos that have none.
class _PlanCard extends StatelessWidget {
  final int waiting;
  const _PlanCard({required this.waiting});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Material(
      color: context.soften(context.colors.accent),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showPlanSheet(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Plan it for me', style: context.text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      waiting == 1
                          ? '1 todo needs a time. I’ll pick one.'
                          : '$waiting todos need a time. I’ll pick them.',
                      style: context.text.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.shuffle_rounded),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  final bool hasTasks;
  final VoidCallback onNewTask;
  const _Empty({required this.hasTasks, required this.onNewTask});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 28, 6, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hasTasks ? 'No todos waiting' : 'Start with a task',
            style: context.text.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            hasTasks
                ? 'What’s the next small step on one of your tasks?'
                : 'Pick something you want to finish, then break it into '
                      'todos. They’ll show up here.',
            style: context.text.bodyLarge!.copyWith(
              color: context.colors.muted,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: hasTasks
                ? () => showTodoSheet(
                    context,
                    due: Get.find<TaskController>().today,
                  )
                : onNewTask,
            child: Text(hasTasks ? 'Add a todo' : 'Create a task'),
          ),
        ],
      ),
    );
  }
}
