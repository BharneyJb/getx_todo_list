import 'package:get/get.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/task_controller.dart';
import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/device.dart';
import '../pages/task_page.dart';
import 'form_sheet.dart';
import 'reminder_setup.dart';
import 'task_picker.dart';

/// Chooses a calendar to follow, and where its events go.
Future<void> showCalendarSheet(
  BuildContext context,
  List<PhoneCalendar> calendars,
) async {
  final taskId = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CalendarSheet(calendars),
  );
  if (taskId != null) Get.to(() => TaskPage(taskId: taskId));
}

class _CalendarSheet extends StatefulWidget {
  final List<PhoneCalendar> calendars;
  const _CalendarSheet(this.calendars);

  @override
  State<_CalendarSheet> createState() => _CalendarSheetState();
}

class _CalendarSheetState extends State<_CalendarSheet> {
  final _links = Get.find<CalendarController>();
  final _words = TextEditingController();
  TaskTarget? _target;
  PhoneCalendar? _calendar;

  /// What the chosen calendar holds, once it has been read.
  List<CalendarEvent>? _events;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _words.dispose();
    _target?.dispose();
    super.dispose();
  }

  Future<void> _choose(PhoneCalendar calendar) async {
    _target?.dispose();
    setState(() {
      _calendar = calendar;
      _events = null;
      _target = TaskTarget(Get.find<TaskController>(), calendar.name);
    });
    final events = await _links.eventsOf(calendar.id);
    if (mounted && _calendar == calendar) {
      setState(() => _events = events ?? const []);
    }
  }

  CalendarLink _link(int taskId) => CalendarLink(
    calendarId: _calendar!.id,
    name: _calendar!.name,
    words: _words.text.trim(),
    taskId: taskId,
  );

  Future<void> _save() async {
    final target = _target!;
    if (_saving) return;
    if (!target.valid) {
      setState(() => _error = 'Give your task a name');
      return;
    }
    setState(() => _saving = true);
    await prepareReminders(context);
    final taskId = target.taskId ?? target.create();
    await _links.link(_link(taskId));
    if (mounted) Navigator.pop(context, taskId);
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.text.bodyMedium!.copyWith(
      color: context.colors.muted,
    );
    final events = _events;
    // One that repeats becomes a single todo.
    final found = events == null
        ? null
        : {
            for (final event in events)
              if (_link(0).wants(event)) event.id,
          }.length;
    return FormSheet(
      fields: [
        Text('Link a calendar', style: context.text.headlineMedium),
        const SizedBox(height: 14),
        RadioGroup<PhoneCalendar>(
          groupValue: _calendar,
          onChanged: (calendar) => _choose(calendar!),
          child: Column(
            children: [
              for (final calendar in widget.calendars)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: RadioListTile(
                      value: calendar,
                      contentPadding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
                      title: Text(calendar.name, style: context.text.bodyLarge),
                      subtitle:
                          calendar.account.isEmpty ||
                              calendar.account == calendar.name
                          ? null
                          : Text(calendar.account, style: muted),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_target != null) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _words,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Only with these words (optional)',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 20),
            child: Text(
              found == null
                  ? 'Looking…'
                  : '${count(found, 'event')} in the next '
                        '${CalendarController.daysAhead} days. New ones follow '
                        'by themselves.',
              style: muted,
            ),
          ),
          TaskPicker(
            target: _target!,
            error: _error,
            onChanged: () => setState(() => _error = null),
          ),
        ],
      ],
      button: FilledButton(
        onPressed: _calendar == null || events == null || _saving
            ? null
            : _save,
        child: const Text('Link it'),
      ),
    );
  }
}
