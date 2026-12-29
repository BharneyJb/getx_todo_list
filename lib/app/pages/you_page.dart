import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/reminders.dart';
import '../widgets/buddy_editor.dart';
import '../widgets/choice.dart';
import '../widgets/messages.dart';
import '../widgets/pebble.dart';
import '../widgets/reminder_setup.dart';
import 'privacy_page.dart';

/// Everything someone can make their own.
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
                const _Heading('Staying on track'),
                _Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _Message(
                        title: 'Daily encouragement',
                        body: 'A kind word to start the day',
                        on: profile.cheers,
                        time: profile.cheerAt,
                        onChanged: (on) => profile.copyWith(cheers: on),
                        onTime: (time) => profile.copyWith(cheerAt: time),
                      ),
                      _Message(
                        title: 'Check-ins',
                        body:
                            'Asks if a todo is done an hour after its '
                            'reminder, and in the evening',
                        on: profile.checkIns,
                        time: profile.reviewAt,
                        onChanged: (on) => profile.copyWith(checkIns: on),
                        onTime: (time) => profile.copyWith(reviewAt: time),
                      ),
                      _Message(
                        title: 'Weekly report',
                        body: 'How your week went, on Sunday at 6 PM',
                        on: profile.weeklyReport,
                        onChanged: (on) => profile.copyWith(weeklyReport: on),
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
                      const _ProblemReport(),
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
  Widget build(BuildContext context) => Semantics(
    // Without this, a screen reader takes the whole panel for the link.
    container: true,
    child: ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      title: Text(text, style: context.text.bodyLarge),
      trailing: Icon(Icons.chevron_right_rounded, color: context.colors.muted),
    ),
  );
}

/// Copies what the app was doing when it got stuck, if it ever did.
class _ProblemReport extends StatefulWidget {
  const _ProblemReport();

  @override
  State<_ProblemReport> createState() => _ProblemReportState();
}

class _ProblemReportState extends State<_ProblemReport> {
  late final _report = Get.find<ReminderService>().problemReport();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _report,
    builder: (context, snapshot) {
      final report = snapshot.data;
      if (report == null) return const SizedBox.shrink();
      return _Link('Copy problem report', () async {
        await Clipboard.setData(ClipboardData(text: report));
        if (context.mounted) {
          showMessage(context, 'Copied. It has no names or todos in it.');
        }
      });
    },
  );
}

/// A kind of message that can be switched off, or moved to another time.
class _Message extends StatelessWidget {
  final String title, body;
  final bool on;
  final int? time;
  final Profile Function(bool on) onChanged;
  final Profile Function(int time)? onTime;

  const _Message({
    required this.title,
    required this.body,
    required this.on,
    required this.onChanged,
    this.time,
    this.onTime,
  });

  Future<void> _switch(BuildContext context, bool on) async {
    Get.find<ProfileController>().save(onChanged(on));
    if (!on || await prepareReminders(context) || !context.mounted) return;
    showMessage(
      context,
      'Turn on notifications for this app in your phone’s settings',
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: time! ~/ 60, minute: time! % 60),
    );
    if (picked == null) return;
    Get.find<ProfileController>().save(
      onTime!(picked.hour * 60 + picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SwitchListTile(
        value: on,
        onChanged: (on) => _switch(context, on),
        activeTrackColor: context.colors.ink,
        activeThumbColor: context.colors.surface,
        contentPadding: const EdgeInsets.fromLTRB(18, 4, 12, 4),
        title: Text(title, style: context.text.bodyLarge),
        subtitle: Text(
          body,
          style: context.text.bodyMedium!.copyWith(color: context.colors.muted),
        ),
      ),
      if (on && time != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Choice(
            label: describeTime(time!),
            icon: Icons.schedule_rounded,
            selected: false,
            onPanel: true,
            onTap: () => _pickTime(context),
          ),
        ),
    ],
  );
}
