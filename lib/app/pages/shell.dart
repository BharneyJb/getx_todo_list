import 'dart:async';

import 'package:get/get.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/device.dart';
import '../data/profile.dart';
import '../data/reminders.dart';
import '../widgets/catch_up_sheet.dart';
import '../widgets/complete.dart';
import '../widgets/import_sheet.dart';
import '../widgets/pebble.dart';
import '../widgets/record_sheet.dart';
import '../widgets/task_sheet.dart';
import '../widgets/todo_sheet.dart';
import 'progress_page.dart';
import 'reminder_page.dart';
import 'task_page.dart';
import 'tasks_page.dart';
import 'today_page.dart';
import 'you_page.dart';

/// The three main screens and the bar that moves between them.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _tasks = Get.find<TaskController>();
  final _reminders = Get.find<ReminderService>();
  final _profile = Get.find<ProfileController>();
  final _device = Get.find<DeviceService>();
  late final List<Worker> _workers;
  late final AppLifecycleListener _lifecycle;
  Timer? _nextReminder;

  /// The reminder on screen, so that it isn't opened twice.
  int? _showing;

  /// The stone and face last drawn for reminders.
  (int, PebbleFace)? _drawn;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _workers = [
      ever(_reminders.events, _answer),
      ever(_device.shared, _import),
      ever(_tasks.tasks, (_) => _waitForNext()),
      ever(_profile.profile, (_) => _drawPebble()),
    ];
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // Someone may have just changed what the app is allowed to do.
        _tasks.syncReminders();
        _waitForNext();
        Get.find<CalendarController>().updateAll();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _answer(_reminders.events.value);
      _import(_device.shared.value);
      _waitForNext();
    });
    _drawPebble();
  }

  @override
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
    _lifecycle.dispose();
    _nextReminder?.cancel();
    super.dispose();
  }

  /// Keeps the pebble on reminders the same as the one in the app.
  Future<void> _drawPebble() async {
    final (stone, face) = (_profile.value.stone, _profile.value.face);
    if (!_reminders.supported || _drawn == (stone, face)) return;
    _drawn = (stone, face);
    final color = stoneColors[stone];
    await _reminders.savePebble(
      awake: await pebbleImage(color, face),
      blinking: await pebbleImage(color, face, blink: 1),
    );
  }

  /// Opens the reminder screen on time if the app is in use, when the phone
  /// would only show a small notification.
  void _waitForNext() {
    _nextReminder?.cancel();
    final next = _reminders.supported ? _tasks.nextReminder : null;
    if (next == null) return;
    final (:item, :time) = next;
    final wait = time.difference(_tasks.now());
    // Timers can't run for months, and coming back to the app resets this.
    if (wait > const Duration(days: 1)) return;
    _nextReminder = Timer(wait, () {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == AppLifecycleState.resumed && _tasks.rings(item.task)) {
        _show(item.todo.id);
      }
      _waitForNext();
    });
  }

  /// Offers to add what's in a file that another app opened with this one.
  void _import(PickedFile? file) {
    if (file == null || !mounted) return;
    _device.shared.value = null;
    Navigator.of(context).popUntil((route) => route.isFirst);
    importFile(context, file);
  }

  void _answer(ReminderEvent? event) {
    if (event == null || !mounted) return;
    _reminders.events.value = null;
    if (event.todoId == ReminderService.testId) {
      if (event.action == ReminderAction.open) _show(event.todoId);
      return;
    }
    if (event.todoId <= ReminderService.reportId) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    switch (event.todoId) {
      case ReminderService.cheerId:
        return _open(0);
      case ReminderService.reviewId:
        _open(0);
        if (_tasks.unfinished.isNotEmpty) showCatchUpSheet(context);
        return;
      case ReminderService.reportId:
        return _open(2);
    }
    final item = _tasks.itemById(event.todoId);
    if (item == null || item.todo.settledOn(_tasks.today)) return;
    // Answered from the notification while the reminder was also on screen.
    if (_showing == event.todoId && event.action != ReminderAction.open) {
      Get.back<void>();
    }
    final navigator = Navigator.of(context);
    switch (event.action) {
      case ReminderAction.open:
        _show(event.todoId);
      case ReminderAction.done:
        completeTodo(navigator, item.task.id, item.todo);
      case ReminderAction.snooze:
        snoozeTodo(navigator, item);
      case ReminderAction.later:
        snoozeTodo(navigator, item, minutes: 60);
      case ReminderAction.tomorrow:
        moveToTomorrow(navigator, item);
    }
  }

  Future<void> _show(int todoId) async {
    if (_showing == todoId) return;
    _showing = todoId;
    await Get.to<void>(
      () => ReminderPage(todoId: todoId),
      transition: Transition.fadeIn,
      preventDuplicates: false,
    );
    if (_showing == todoId) _showing = null;
  }

  void _open(int tab) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _tab = tab);
  }

  void _addTodo() => showTodoSheet(context, due: _tasks.today);

  Future<void> _addTask() async {
    final id = await showTaskSheet(context);
    if (id != null) Get.to(() => TaskPage(taskId: id));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      // Back goes to Today first, then out of the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _open(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            TodayPage(onNewTask: _addTask),
            TasksPage(onNewTask: _addTask),
            const ProgressPage(),
            const YouPage(),
          ],
        ),
        floatingActionButton: _tab > 1
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  if (_tab == 0 && _device.supported)
                    FloatingActionButton(
                      heroTag: 'voice',
                      onPressed: () => recordVoiceNote(context),
                      tooltip: 'Record a voice note',
                      backgroundColor: colors.surface,
                      foregroundColor: colors.ink,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(Icons.mic_rounded),
                    ),
                  FloatingActionButton.extended(
                    onPressed: _tab == 0 ? _addTodo : _addTask,
                    backgroundColor: colors.ink,
                    foregroundColor: colors.ground,
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(
                      _tab == 0 ? 'Todo' : 'Task',
                      style: context.text.labelLarge!.copyWith(
                        color: colors.ground,
                      ),
                    ),
                  ),
                ],
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _open,
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: colors.accent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => context.text.labelMedium!.copyWith(
              color: states.contains(WidgetState.selected)
                  ? colors.ink
                  : colors.muted,
            ),
          ),
          destinations: [
            for (final (icon, label) in const [
              (Icons.wb_sunny_rounded, 'Today'),
              (Icons.layers_rounded, 'Tasks'),
              (Icons.bar_chart_rounded, 'Progress'),
              (Icons.face_rounded, 'You'),
            ])
              NavigationDestination(
                icon: Icon(icon, color: colors.muted),
                selectedIcon: Icon(icon, color: colors.onAccent),
                label: label,
              ),
          ],
        ),
      ),
    );
  }
}
