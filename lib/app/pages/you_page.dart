import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../widgets/buddy_editor.dart';
import '../widgets/choice.dart';
import '../widgets/messages.dart';
import '../widgets/pebble.dart';
import '../widgets/reminder_setup.dart';
import 'privacy_page.dart';

/// Someone's progress, and everything they can make their own.
class YouPage extends StatelessWidget {
  const YouPage({super.key});

  Future<void> _erase(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Erase everything?',
      body:
          'This deletes your tasks, todos, streak and profile from this phone. '
          'It can’t be undone.',
      action: 'Erase',
    );
    if (!sure) return;
    Get.find<TaskController>().eraseEverything();
    // Without a finished profile, the app goes back to the welcome screens.
    Get.find<ProfileController>().save(const Profile());
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProfileController>();
    final tasks = Get.find<TaskController>();
    final colors = context.colors;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayFor(colors.ground),
      child: SafeArea(
        bottom: false,
        child: Obx(() {
          final profile = controller.value;
          final streak = tasks.streak;
          final best = tasks.bestWeekday;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: [
              for (final child in [
                Row(
                  children: [
                    PebbleBuddy(
                      color: colors.accent,
                      face: profile.face,
                      size: 96,
                      mood: streak > 0 ? PebbleMood.happy : PebbleMood.calm,
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.name.isEmpty ? 'You' : profile.name,
                            style: context.text.displaySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            streak == 0
                                ? 'Do one todo to start a streak'
                                : '${count(streak, 'day')} in a row',
                            style: context.text.bodyLarge!.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Last 7 days', style: context.text.titleMedium),
                      const SizedBox(height: 16),
                      _Week(tasks: tasks, color: colors.accent),
                      const SizedBox(height: 16),
                      Text(
                        [
                          '${count(tasks.totalDone, 'todo')} done so far.',
                          if (best != null)
                            '${DateFormat.EEEE().format(DateTime(2024, 1, best))} '
                                'is your best day.',
                        ].join(' '),
                        style: context.text.bodyMedium!.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const _Heading('Make it yours'),
                _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _NameField(
                        name: profile.name,
                        onChanged: (name) => controller.save(
                          controller.value.copyWith(name: name),
                        ),
                      ),
                      const SizedBox(height: 18),
                      BuddyEditor(
                        profile: profile,
                        onChanged: controller.save,
                        onPanel: true,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Todos for a good day',
                              style: context.text.bodyLarge,
                            ),
                          ),
                          GoalStepper(
                            goal: profile.dailyGoal,
                            onChanged: (goal) => controller.save(
                              profile.copyWith(dailyGoal: goal),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const _Heading('Reminders'),
                _Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      const ReminderStylePicker(),
                      _Link(
                        'Make them hard to miss',
                        () => showReminderSetup(context),
                      ),
                    ],
                  ),
                ),
                const _Heading('Appearance'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (mode, label, icon) in const [
                      (
                        ThemeMode.system,
                        'Match phone',
                        Icons.phone_android_rounded,
                      ),
                      (ThemeMode.light, 'Light', Icons.light_mode_rounded),
                      (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded),
                    ])
                      Choice(
                        label: label,
                        icon: icon,
                        selected: profile.themeMode == mode,
                        onTap: () =>
                            controller.save(profile.copyWith(themeMode: mode)),
                      ),
                  ],
                ),
                const _Heading('About'),
                _Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _Link(
                        'Privacy policy',
                        () => Get.to(() => const PrivacyPage()),
                      ),
                      _Link(
                        'Open source licences',
                        () => showLicensePage(context: context),
                      ),
                      _Link('Erase everything', () => _erase(context)),
                    ],
                  ),
                ),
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
}

class _NameField extends StatefulWidget {
  final String name;
  final ValueChanged<String> onChanged;
  const _NameField({required this.name, required this.onChanged});

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void didUpdateWidget(_NameField old) {
    super.didUpdateWidget(old);
    if (widget.name != _controller.text.trim()) _controller.text = widget.name;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    maxLength: 24,
    textCapitalization: TextCapitalization.words,
    onChanged: (text) => widget.onChanged(text.trim()),
    decoration: InputDecoration(
      labelText: 'Your name',
      counterText: '',
      fillColor: context.colors.ground,
    ),
  );
}

/// The last seven days, each a pile of the todos done.
class _Week extends StatelessWidget {
  final TaskController tasks;
  final Color color;
  const _Week({required this.tasks, required this.color});

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 6; i >= 0; i--) addDays(tasks.today, -i)];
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
                    i == 6 ? 'Today' : DateFormat.E().format(day),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: context.text.labelMedium!.copyWith(
                      fontSize: 12,
                      color: i == 6 ? context.colors.ink : context.colors.muted,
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
    padding: const EdgeInsets.only(top: 28, bottom: 12, left: 2),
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

class _Link extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const _Link(this.text, this.onTap);

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
    title: Text(text, style: context.text.bodyLarge),
    trailing: Icon(Icons.chevron_right_rounded, color: context.colors.muted),
  );
}
