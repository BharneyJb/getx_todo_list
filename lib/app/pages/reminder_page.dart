import 'dart:math';

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/reminders.dart';
import '../widgets/complete.dart';
import '../widgets/pebble.dart';
import '../widgets/urgency_badge.dart';
import 'note_page.dart';

/// A reminder that fills the screen, with the person's pebble jumping for
/// attention. It can show on top of the lock screen, so it says nothing about
/// any other todo.
class ReminderPage extends StatefulWidget {
  /// The todo to show, or [ReminderService.testId] for a pretend one.
  final int todoId;
  const ReminderPage({super.key, required this.todoId});

  @override
  State<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends State<ReminderPage>
    with SingleTickerProviderStateMixin {
  final _tasks = Get.find<TaskController>();
  final _reminders = Get.find<ReminderService>();
  late final _item = _tasks.itemById(widget.todoId);
  bool _answered = false;
  late final _jump = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1750), // One bar of the ring.
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _jump.stop();
    } else if (!_jump.isAnimating) {
      _jump.repeat();
    }
  }

  @override
  void dispose() {
    _jump.dispose();
    super.dispose();
  }

  /// However the page was left, stop the sound and lock the phone up again.
  void _left() {
    // Completing or snoozing a todo already updates its reminder.
    if (!_answered) _reminders.silence(widget.todoId);
    _reminders.leaveLockScreen();
  }

  void _done() {
    HapticFeedback.mediumImpact();
    _answer(
      (navigator, item) => completeTodo(navigator, item.task.id, item.todo),
    );
  }

  /// Opens the notes, which stay behind the lock screen.
  void _readNotes() {
    Navigator.pop(context);
    Get.to(() => NotePage(todoId: widget.todoId));
  }

  /// Leaves the page and then does something with the todo.
  void _answer(void Function(NavigatorState, TodoItem) action) {
    final item = _item;
    _answered = item != null;
    final navigator = Navigator.of(context)..pop();
    if (item != null) action(navigator, item);
  }

  @override
  Widget build(BuildContext context) {
    final profile = Get.find<ProfileController>().value;
    final item = _item;
    final color = item == null ? context.colors.accent : Color(item.task.color);
    final ink = onColor(color);
    final now = _tasks.now();
    return Scaffold(
      backgroundColor: color,
      body: PopScope(
        onPopInvokedWithResult: (popped, _) {
          if (popped) _left();
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayFor(color),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                          child: Column(
                            children: [
                              Text(
                                describeTime(now.hour * 60 + now.minute),
                                style: context.text.titleLarge!.copyWith(
                                  color: ink,
                                ),
                              ),
                              SizedBox(
                                height: 300,
                                width: double.infinity,
                                child: AnimatedBuilder(
                                  animation: _jump,
                                  child: PebbleBuddy(
                                    color: paler(color),
                                    face: profile.face,
                                    mood: PebbleMood.happy,
                                    size: 170,
                                  ),
                                  builder: (context, pebble) => CustomPaint(
                                    painter: _Ripples(_jump.value, ink),
                                    child: Center(
                                      child: Transform(
                                        alignment: Alignment.bottomCenter,
                                        transform: _pose(_jump.value),
                                        child: pebble,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                item?.todo.title ?? 'This is a test reminder',
                                textAlign: TextAlign.center,
                                style: context.text.displaySmall!.copyWith(
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 10,
                                runSpacing: 6,
                                children: [
                                  if (item != null)
                                    Icon(
                                      iconFor(item.task.icon),
                                      color: ink,
                                      size: 20,
                                    ),
                                  Text(
                                    item?.task.title ??
                                        'Your todos will look like this',
                                    textAlign: TextAlign.center,
                                    style: context.text.bodyLarge!.copyWith(
                                      color: ink,
                                    ),
                                  ),
                                  if (item != null)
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
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: ink,
                                foregroundColor: onColor(ink),
                                minimumSize: const Size(64, 64),
                              ),
                              onPressed: _done,
                              child: const Text('Done'),
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (item != null &&
                              (item.todo.notes.isNotEmpty ||
                                  item.todo.voiceNotes.isNotEmpty))
                            TextButton.icon(
                              style: TextButton.styleFrom(foregroundColor: ink),
                              onPressed: _readNotes,
                              icon: const Icon(Icons.notes_rounded),
                              label: const Text('Read the notes'),
                            ),
                          for (final row in [
                            [
                              ('Snooze 10 min', () => _answer(snoozeTodo)),
                              (
                                'Give me an hour',
                                () => _answer(
                                  (navigator, item) =>
                                      snoozeTodo(navigator, item, minutes: 60),
                                ),
                              ),
                            ],
                            [
                              ('Tomorrow', () => _answer(moveToTomorrow)),
                              ('Not now', () => Navigator.pop(context)),
                            ],
                          ])
                            Row(
                              children: [
                                for (final (label, action) in row)
                                  Expanded(
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor: ink,
                                      ),
                                      onPressed: action,
                                      child: Text(
                                        label,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Two hops and a rest, squashing on each landing.
  Matrix4 _pose(double t) {
    double height = 0, squash = 0, lean = 0;
    for (final (start, length, size) in const [
      (0.05, 0.26, 1.0),
      (0.36, 0.2, 0.55),
    ]) {
      final hop = (t - start) / length;
      if (hop > 0 && hop < 1) {
        height = sin(hop * pi) * 74 * size;
        squash = -0.1 * sin(hop * pi) * size;
        lean = sin(hop * pi * 2) * 0.07 * size;
      }
      final landing = (t - start - length) / 0.09;
      if (landing > 0 && landing < 1) squash = sin(landing * pi) * 0.16 * size;
    }
    return Matrix4.translationValues(0, -height, 0)
      ..rotateZ(lean)
      ..multiply(Matrix4.diagonal3Values(1 + squash, 1 - squash, 1));
  }
}

/// Rings spreading out from where the pebble lands.
class _Ripples extends CustomPainter {
  final double t;
  final Color color;
  _Ripples(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.74);
    for (final start in const [0.31, 0.56]) {
      final age = (t - start) % 1.0;
      final width = 120 + 330 * age;
      canvas.drawPath(
        stonePath(
          Rect.fromCenter(center: center, width: width, height: width * 0.3),
          7,
        ),
        Paint()
          ..color = color.withValues(alpha: 0.35 * (1 - age))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_Ripples old) => old.t != t || old.color != color;
}
