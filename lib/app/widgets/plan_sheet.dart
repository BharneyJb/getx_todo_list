import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/planner.dart';
import 'choice.dart';
import 'messages.dart';
import 'reminder_setup.dart';
import 'stone_stack.dart';
import 'urgency_badge.dart';

/// Suggests a day and time for every todo without one, or only those of
/// [taskId]. Nothing changes until the person accepts.
Future<void> showPlanSheet(BuildContext context, {int? taskId}) async {
  final navigator = Navigator.of(context);
  final plan = await showModalBottomSheet<List<PlannedTodo>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PlanSheet(taskId: taskId),
  );
  if (plan == null || plan.isEmpty || !navigator.mounted) return;
  final undo = Get.find<TaskController>().applyPlan(plan);
  final allowed = await prepareReminders(navigator.context);
  if (!navigator.mounted) return;
  showMessage(
    navigator.context,
    allowed
        ? '${count(plan.length, 'todo')} planned. I’ll remind you.'
        : '${count(plan.length, 'todo')} planned. Turn on notifications to be '
              'reminded.',
    undo: undo,
  );
}

class _PlanSheet extends StatefulWidget {
  final int? taskId;
  const _PlanSheet({this.taskId});

  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  final _tasks = Get.find<TaskController>();
  final _profile = Get.find<ProfileController>();
  late List<PlannedTodo> _plan;
  final _skipped = <int>{};

  @override
  void initState() {
    super.initState();
    _shuffle();
  }

  void _shuffle() {
    final task = widget.taskId == null ? null : _tasks.taskById(widget.taskId!);
    _plan = _tasks.planner().plan(task == null ? _tasks.tasks : [task]);
  }

  Future<void> _editTime(PlannedTodo item) async {
    final today = _tasks.today;
    final day = await showDatePicker(
      context: context,
      initialDate: dayOf(item.time),
      firstDate: today,
      lastDate: DateTime(today.year + 5),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(item.time),
    );
    if (time == null || !mounted) return;
    setState(() {
      _plan = [
        for (final other in _plan)
          other.todo.id == item.todo.id
              ? (
                  task: item.task,
                  todo: item.todo,
                  time: DateTime(
                    day.year,
                    day.month,
                    day.day,
                    time.hour,
                    time.minute,
                  ),
                )
              : other,
      ]..sort((a, b) => a.time.compareTo(b.time));
    });
  }

  Future<void> _editHours({required bool start}) async {
    final profile = _profile.value;
    final now = start ? profile.planFrom : profile.planTo;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
      helpText: start ? 'Plan todos from' : 'Plan todos until',
    );
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    // There has to be at least an hour to plan in.
    if (start
        ? minutes > profile.planTo - 60
        : minutes < profile.planFrom + 60) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('That’s too short'),
          content: const Text('Leave at least an hour between the two times.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    _profile.save(
      start
          ? profile.copyWith(planFrom: minutes)
          : profile.copyWith(planTo: minutes),
    );
    setState(_shuffle);
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile.value;
    final chosen = [
      for (final item in _plan)
        if (!_skipped.contains(item.todo.id)) item,
    ];
    final days = <DateTime, List<PlannedTodo>>{};
    for (final item in _plan) {
      (days[dayOf(item.time)] ??= []).add(item);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            children: [
              Text('Here’s a plan', style: context.text.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'High priority goes first and deadlines are kept. Tap a time to '
                'change it, or untick what you don’t want.',
                style: context.text.bodyLarge!.copyWith(
                  color: context.colors.muted,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Choice(
                    label: 'From ${describeTime(profile.planFrom)}',
                    selected: false,
                    onTap: () => _editHours(start: true),
                  ),
                  Choice(
                    label: 'Until ${describeTime(profile.planTo)}',
                    selected: false,
                    onTap: () => _editHours(start: false),
                  ),
                  Choice(
                    label: 'Weekends',
                    icon: profile.planWeekends
                        ? Icons.check_rounded
                        : Icons.close_rounded,
                    selected: profile.planWeekends,
                    onTap: () {
                      _profile.save(
                        profile.copyWith(planWeekends: !profile.planWeekends),
                      );
                      setState(_shuffle);
                    },
                  ),
                ],
              ),
              for (final MapEntry(key: day, value: items) in days.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                  child: Text(
                    describeDay(day, _tasks.today),
                    style: context.text.titleMedium,
                  ),
                ),
                for (final item in items) _row(context, item),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(_shuffle),
                tooltip: 'Shuffle',
                style: IconButton.styleFrom(
                  fixedSize: const Size(56, 56),
                  backgroundColor: context.colors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                icon: const Icon(Icons.shuffle_rounded),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: chosen.isEmpty
                      ? null
                      : () => Navigator.pop(context, chosen),
                  child: Text('Plan ${count(chosen.length, 'todo')}'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, PlannedTodo item) {
    final id = item.todo.id;
    final skipped = _skipped.contains(id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            const SizedBox(width: 6),
            StoneCheck(
              checked: !skipped,
              color: Color(item.task.color),
              label: 'Include ${item.todo.title}',
              onTap: () => setState(
                () => skipped ? _skipped.remove(id) : _skipped.add(id),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.todo.title,
                      style: context.text.bodyLarge!.copyWith(
                        color: skipped
                            ? context.colors.muted
                            : context.colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          item.task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelMedium!.copyWith(
                            color: context.colors.muted,
                          ),
                        ),
                        ?UrgencyBadge.of(
                          item.task,
                          _tasks.today,
                          onlyPressing: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            TextButton(
              onPressed: skipped ? null : () => _editTime(item),
              child: Text(describeTime(item.time.hour * 60 + item.time.minute)),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
