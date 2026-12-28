import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../data/reminders.dart';

/// Asks to send notifications, and the first time also offers the settings
/// that make reminders harder to miss. Returns false if the person said no.
Future<bool> prepareReminders(BuildContext context) async {
  final reminders = Get.find<ReminderService>();
  if (!await reminders.requestPermission()) return false;
  final profile = Get.find<ProfileController>();
  if (profile.value.reminderSetupSeen) return true;
  final ready =
      await reminders.canBeExact() &&
      await reminders.canFillScreen() &&
      await reminders.canPopUp() &&
      await reminders.canStay();
  if (!ready && context.mounted) await showReminderSetup(context);
  profile.save(profile.value.copyWith(reminderSetupSeen: true));
  return true;
}

Future<void> showReminderSetup(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ReminderSetup(),
    );

class _ReminderSetup extends StatefulWidget {
  const _ReminderSetup();

  @override
  State<_ReminderSetup> createState() => _ReminderSetupState();
}

class _ReminderSetupState extends State<_ReminderSetup> {
  final _reminders = Get.find<ReminderService>();
  late final AppLifecycleListener _lifecycle;
  bool _exact = false, _screen = false, _popUp = false, _stay = false;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    // These are switched on in the phone's settings, so check on the way back.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final exact = await _reminders.canBeExact();
    final screen = await _reminders.canFillScreen();
    final popUp = await _reminders.canPopUp();
    final stay = await _reminders.canStay();
    if (!mounted) return;
    setState(() {
      _stay = stay;
      _exact = exact;
      _screen = screen;
      _popUp = popUp;
    });
  }

  Future<void> _test() async {
    final allowed = await _reminders.requestPermission();
    if (!mounted || !allowed) return;
    await _reminders.test(
      ring:
          Get.find<ProfileController>().value.reminderStyle !=
          ReminderStyle.chime,
      color: context.colors.accent,
    );
    if (mounted) setState(() => _testing = true);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Make reminders hard to miss',
            style: context.text.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            ReminderService.onIPhone
                ? 'Your iPhone asks you to switch this on yourself. Reminders '
                      'follow its silent switch and Focus modes.'
                : 'Android asks you to switch these on yourself. Reminders '
                      'still work without them, but more quietly.',
            style: context.text.bodyLarge!.copyWith(
              color: context.colors.muted,
            ),
          ),
          const SizedBox(height: 18),
          if (ReminderService.onIPhone)
            _Setting(
              title: 'Stay until you answer',
              body:
                  'Otherwise they slide away after a few seconds. In Settings, '
                  'set Banner Style to Persistent.',
              on: _stay,
              onAllow: _reminders.requestStay,
            )
          else ...[
            _Setting(
              title: 'Arrive on the minute',
              body: 'Otherwise they can be a few minutes late.',
              on: _exact,
              onAllow: _reminders.requestExact,
            ),
            const SizedBox(height: 10),
            _Setting(
              title: 'Fill the screen when locked',
              body: 'Your pebble stays and jumps until you answer.',
              on: _screen,
              onAllow: _reminders.requestFillScreen,
            ),
            const SizedBox(height: 10),
            _Setting(
              title: 'Hop over other apps',
              body: 'Otherwise you get your phone’s plain pop-up.',
              on: _popUp,
              onAllow: _reminders.requestPopUp,
            ),
          ],
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('All set'),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: _testing ? null : _test,
              child: Text(
                _testing
                    ? 'Coming in 10 seconds. Leave the app or lock your phone.'
                    : 'Send me a test reminder',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  final String title, body;
  final bool on;
  final VoidCallback onAllow;

  const _Setting({
    required this.title,
    required this.body,
    required this.on,
    required this.onAllow,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: context.text.bodyMedium!.copyWith(
                    color: context.colors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (on)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(
                Icons.check_circle_rounded,
                color: context.colors.ink,
                semanticLabel: 'On',
              ),
            )
          else
            TextButton(onPressed: onAllow, child: const Text('Turn on')),
        ],
      ),
    ),
  );
}

/// Picks which reminders ring.
class ReminderStylePicker extends StatelessWidget {
  const ReminderStylePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProfileController>();
    return Obx(
      () => RadioGroup<ReminderStyle>(
        groupValue: controller.value.reminderStyle,
        onChanged: (style) {
          controller.save(controller.value.copyWith(reminderStyle: style));
          Get.find<TaskController>().syncReminders();
        },
        child: Column(
          children: [
            for (final (style, title, body) in const [
              (
                ReminderStyle.ringAlways,
                'Ring for everything',
                'Half a minute of sound and vibration',
              ),
              (
                ReminderStyle.ringUrgent,
                'Ring for high priority',
                'And tasks due in two days. The rest chime once',
              ),
              (ReminderStyle.chime, 'Chime once', 'Never ring'),
            ])
              RadioListTile(
                value: style,
                activeColor: context.colors.ink,
                title: Text(title, style: context.text.bodyLarge),
                subtitle: Text(
                  body,
                  style: context.text.bodyMedium!.copyWith(
                    color: context.colors.muted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
