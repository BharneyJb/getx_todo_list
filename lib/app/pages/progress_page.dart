import 'dart:math';

import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/category.dart';
import '../data/task.dart';
import '../widgets/catch_up_sheet.dart';
import '../widgets/choice.dart';
import '../widgets/pebble.dart';
import 'task_page.dart';

enum _Period {
  thisWeek('This week'),
  lastWeek('Last week'),
  thisMonth('This month'),
  lastMonth('Last month');

  final String label;
  const _Period(this.label);

  bool get isWeek => this == thisWeek || this == lastWeek;

  /// The first and last day, counted from [today].
  (DateTime, DateTime) around(DateTime today) {
    final monday = addDays(today, 1 - today.weekday);
    return switch (this) {
      thisWeek => (monday, addDays(monday, 6)),
      lastWeek => (addDays(monday, -7), addDays(monday, -1)),
      thisMonth => (
        DateTime(today.year, today.month),
        DateTime(today.year, today.month + 1, 0),
      ),
      lastMonth => (
        DateTime(today.year, today.month - 1),
        DateTime(today.year, today.month, 0),
      ),
    };
  }
}

/// How things are going: a report for a week or a month, and where every
/// habit and task stands.
class ProgressPage extends StatefulWidget {
  const ProgressPage({super.key});

  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  final _tasks = Get.find<TaskController>();
  final _profile = Get.find<ProfileController>();
  var _period = _Period.thisWeek;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayFor(colors.ground),
      child: SafeArea(
        bottom: false,
        child: Obx(() {
          final today = _tasks.today;
          final (first, last) = _period.around(today);
          final habits = _tasks.habits;
          final going = [
            for (final task in _tasks.tasks)
              if (task.todos.isNotEmpty) task,
          ]..sort(Task.mostPressingFirst(today));
          final missed = _tasks.overdue.length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
            children: [
              for (final child in [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('Progress', style: context.text.displaySmall),
                ),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      for (final period in _Period.values)
                        Choice(
                          label: period.label,
                          selected: _period == period,
                          onTap: () => setState(() => _period = period),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _report(context, first, last),
                if (missed > 0) ...[
                  const SizedBox(height: 12),
                  _Panel(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${count(missed, 'todo')} missed',
                            style: context.text.titleMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: () => showCatchUpSheet(context),
                          child: const Text('Catch up'),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_tasks.doneBetween(first, last) > 0) ...[
                  const _Heading('By category'),
                  _Panel(child: _categories(context, first, last)),
                ],
                if (habits.isNotEmpty) ...[
                  const _Heading('Habits'),
                  _Panel(
                    child: Column(
                      children: [
                        for (final (i, item) in habits.indexed) ...[
                          if (i > 0) const SizedBox(height: 18),
                          _Habit(item: item, today: today),
                        ],
                      ],
                    ),
                  ),
                ],
                if (going.isNotEmpty) ...[
                  const _Heading('Tasks'),
                  _Panel(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      children: [
                        for (final task in going)
                          _TaskProgress(task: task, today: today),
                      ],
                    ),
                  ),
                ],
              ])
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: SizedBox(width: double.infinity, child: child),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }

  Widget _report(BuildContext context, DateTime first, DateTime last) {
    final colors = context.colors;
    final today = _tasks.today;
    final days = [
      for (var day = first; !day.isAfter(last); day = addDays(day, 1)) day,
    ];
    final done = _tasks.doneBetween(first, last);
    final goal = _profile.value.dailyGoal;
    final active = days.where((day) => _tasks.doneOn(day) > 0).length;
    final good = days.where((day) => _tasks.doneOn(day) >= goal).length;
    // Compares with as many days of the one before, so that an unfinished
    // week isn't measured against a whole one.
    final passed = days.where((day) => !day.isAfter(today)).length;
    final before = _period.isWeek
        ? addDays(first, -7)
        : DateTime(first.year, first.month - 1);
    final earlier = _tasks.doneBetween(before, addDays(before, passed - 1));
    final best = _tasks.bestWeekday;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${count(done, 'todo')} done',
                      style: context.text.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _compare(done, earlier),
                      style: context.text.bodyMedium!.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              PebbleBuddy(
                color: colors.accent,
                face: _profile.value.face,
                size: 72,
                mood: done > 0 ? PebbleMood.happy : PebbleMood.calm,
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_period.isWeek)
            _Week(tasks: _tasks, days: days, color: colors.accent)
          else
            _Month(tasks: _tasks, days: days, color: colors.accent, goal: goal),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              for (final (value, label) in [
                ('$active of $passed', 'days active'),
                ('$good', 'good ${good == 1 ? 'day' : 'days'}'),
                ('${_tasks.streak}', 'day streak'),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: context.text.titleLarge),
                      Text(
                        label,
                        style: context.text.labelMedium!.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (best != null) ...[
            const SizedBox(height: 14),
            Text(
              '${count(_tasks.totalDone, 'todo')} done in all. '
              '${DateFormat.EEEE().format(DateTime(2024, 1, best))} is your '
              'best day.',
              style: context.text.bodyMedium!.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }

  String _compare(int done, int before) {
    final length = _period.isWeek ? 'week' : 'month';
    final when = switch (_period) {
      _Period.thisWeek || _Period.thisMonth => 'at this point last $length',
      _ => 'the $length before',
    };
    if (done == 0 && before == 0) return 'Your first stone goes here.';
    if (done > before) return '${done - before} more than $when';
    if (done == before) return 'The same as $when';
    return '${before - done} fewer than $when';
  }

  Widget _categories(BuildContext context, DateTime first, DateTime last) {
    final totals = _tasks.categoriesBetween(first, last);
    final most = totals.values.reduce(max);
    final sorted = totals.entries.toList()
      ..sort((a, b) {
        // What has no category always goes last.
        if ((a.key == null) != (b.key == null)) return a.key == null ? 1 : -1;
        return b.value.compareTo(a.value);
      });
    return Column(
      children: [
        for (final (i, MapEntry(:key, :value)) in sorted.indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          _Bar(
            icon: iconFor(key?.icon ?? 0),
            label: key?.label ?? 'Everything else',
            value: '$value',
            share: value / most,
            color: key == null
                ? context.colors.muted
                : _colorOf(key, context.colors.accent),
          ),
        ],
      ],
    );
  }

  /// A category takes the colour of its first task.
  Color _colorOf(TaskCategory category, Color fallback) {
    final task = _tasks.tasks.firstWhereOrNull(
      (task) => task.category == category,
    );
    return task == null ? fallback : Color(task.color);
  }
}

/// A line that fills up, with a label and a number above it.
class _Bar extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final double share;
  final Color color;

  const _Bar({
    required this.icon,
    required this.label,
    required this.value,
    required this.share,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyLarge,
              ),
            ),
            const SizedBox(width: 8),
            Text(value, style: context.text.titleMedium),
          ],
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: share,
            minHeight: 12,
            color: color,
            backgroundColor: context.colors.line,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      ],
    ),
  );
}

/// A repeating todo and which of the last seven days it was done on.
class _Habit extends StatelessWidget {
  final TodoItem item;
  final DateTime today;
  const _Habit({required this.item, required this.today});

  @override
  Widget build(BuildContext context) {
    final (:task, :todo) = item;
    final days = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    final done = days.where(todo.wasDoneOn).length;
    return Semantics(
      label:
          '${todo.title}, ${todo.repeat!.label}. '
          'Done on $done of the last 7 days',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(todo.title, style: context.text.bodyLarge),
          Text(
            '${todo.repeat!.label} · done ${count(todo.doneDays.length, 'time')}',
            style: context.text.labelMedium!.copyWith(
              color: context.colors.muted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            spacing: 6,
            children: [
              for (final day in days)
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 26,
                        width: 34,
                        child: CustomPaint(
                          painter: _DayStone(
                            size: todo.wasDoneOn(day) ? 1 : 0,
                            color: Color(task.color),
                            outline: context.colors.line,
                            seed: day.day,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat.E().format(day).substring(0, 1),
                        style: context.text.labelMedium!.copyWith(
                          fontSize: 12,
                          color: day == today
                              ? context.colors.ink
                              : context.colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TaskProgress extends StatelessWidget {
  final Task task;
  final DateTime today;
  const _TaskProgress({required this.task, required this.today});

  @override
  Widget build(BuildContext context) {
    final done = task.doneCountOn(today);
    return InkWell(
      onTap: () => Get.to(() => TaskPage(taskId: task.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: _Bar(
          icon: iconFor(task.icon),
          label: task.title,
          value: '$done of ${task.todos.length}',
          share: done / task.todos.length,
          color: Color(task.color),
        ),
      ),
    );
  }
}

/// A calendar where each day is a stone, bigger the more was done.
class _Month extends StatelessWidget {
  final TaskController tasks;
  final List<DateTime> days;
  final Color color;
  final int goal;

  const _Month({
    required this.tasks,
    required this.days,
    required this.color,
    required this.goal,
  });

  @override
  Widget build(BuildContext context) {
    final lead = days.first.weekday - 1;
    final cells = [
      for (var i = 0; i < lead; i++) null,
      ...days,
      for (var i = (lead + days.length) % 7; i % 7 != 0; i++) null,
    ];
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (var weekday = 1; weekday <= 7; weekday++)
                Expanded(
                  child: Text(
                    DateFormat.E()
                        .format(DateTime(2024, 1, weekday))
                        .substring(0, 1),
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium!.copyWith(
                      color: context.colors.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < cells.length; row += 7)
          Row(
            children: [
              for (final day in cells.sublist(row, row + 7))
                Expanded(
                  child: day == null
                      ? const SizedBox(height: 38)
                      : _cell(context, day),
                ),
            ],
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime day) {
    final done = tasks.doneOn(day);
    return Semantics(
      label: '${DateFormat.MMMMd().format(day)}: ${count(done, 'todo')} done',
      child: SizedBox(
        height: 38,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: CustomPaint(
            painter: _DayStone(
              size: done == 0 ? 0 : 0.6 + 0.4 * min(1, done / goal),
              color: color,
              outline: day.isAfter(tasks.today)
                  ? Colors.transparent
                  : context.colors.line,
              seed: day.day,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

/// A stone for a day, or its outline if nothing was done.
class _DayStone extends CustomPainter {
  final double size;
  final Color color, outline;
  final int seed;

  _DayStone({
    required this.size,
    required this.color,
    required this.outline,
    required this.seed,
  });

  @override
  void paint(Canvas canvas, Size area) {
    final rect = Offset.zero & area;
    if (size == 0) {
      canvas.drawPath(
        stonePath(rect.deflate(2), seed),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      return;
    }
    paintStone(
      canvas,
      Rect.fromCenter(
        center: rect.center,
        width: area.width * size,
        height: area.height * size,
      ),
      color,
      seed,
    );
  }

  @override
  bool shouldRepaint(_DayStone old) =>
      old.size != size || old.color != color || old.outline != outline;
}

/// Seven days, each a pile of the todos done.
class _Week extends StatelessWidget {
  final TaskController tasks;
  final List<DateTime> days;
  final Color color;
  const _Week({required this.tasks, required this.days, required this.color});

  @override
  Widget build(BuildContext context) {
    final counts = [for (final day in days) tasks.doneOn(day)];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, day) in days.indexed)
          Expanded(
            child: Semantics(
              label:
                  '${DateFormat.EEEE().format(day)}: '
                  '${count(counts[i], 'todo')} done',
              excludeSemantics: true,
              child: Column(
                children: [
                  Text(
                    counts[i] == 0 ? '' : '${counts[i]}',
                    style: context.text.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: _PilePainter.stoneHeight * _PilePainter.maxStones,
                    width: 34,
                    child: CustomPaint(
                      painter: _PilePainter(
                        counts[i],
                        color,
                        context.colors.line,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    day == tasks.today ? 'Today' : DateFormat.E().format(day),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: context.text.labelMedium!.copyWith(
                      fontSize: 12,
                      color: day == tasks.today
                          ? context.colors.ink
                          : context.colors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _PilePainter extends CustomPainter {
  static const maxStones = 6;
  static const stoneHeight = 15.0;

  final int done;
  final Color color, empty;
  _PilePainter(this.done, this.color, this.empty);

  @override
  void paint(Canvas canvas, Size size) {
    Rect stone(int i) => Rect.fromLTWH(
      (i.isOdd ? 1.5 : -1.5) + 2,
      size.height - stoneHeight * (i + 1),
      size.width - 4,
      stoneHeight,
    );
    if (done == 0) {
      canvas.drawPath(stonePath(stone(0), 1), Paint()..color = empty);
    }
    for (var i = 0; i < done && i < maxStones; i++) {
      paintStone(
        canvas,
        stone(i),
        i.isEven ? color : Color.lerp(color, Colors.white, 0.22)!,
        i + 1,
      );
    }
  }

  @override
  bool shouldRepaint(_PilePainter old) =>
      old.done != done || old.color != color || old.empty != empty;
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12, left: 6),
    child: Text(text, style: context.text.titleLarge),
  );
}

class _Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const _Panel({required this.child, this.padding = const EdgeInsets.all(18)});

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}
