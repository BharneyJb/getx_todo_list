import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/task_controller.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/device.dart';
import '../data/reminders.dart';
import '../widgets/calendar_sheet.dart';
import '../widgets/form_sheet.dart';
import '../widgets/import_sheet.dart';
import '../widgets/messages.dart';

/// The ways to bring in todos that are already written down somewhere else.
class ImportPage extends StatelessWidget {
  const ImportPage({super.key});

  Future<void> _file(BuildContext context) async {
    final PickedFile? file;
    try {
      file = await Get.find<DeviceService>().pickFile();
    } on PlatformException {
      if (context.mounted) showMessage(context, 'I couldn’t open that file');
      return;
    }
    if (file != null && context.mounted) await importFile(context, file);
  }

  Future<void> _paste(BuildContext context) async {
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _PasteSheet(),
    );
    if (text != null && context.mounted) await importText(context, text);
  }

  Future<void> _link(BuildContext context) async {
    final device = Get.find<DeviceService>();
    if (!await device.requestCalendars()) {
      if (context.mounted) {
        showMessage(
          context,
          'Let Pebbly read your calendars in your phone’s settings first',
        );
      }
      return;
    }
    final calendars = await device.calendars() ?? const [];
    if (!context.mounted) return;
    if (calendars.isEmpty) {
      showMessage(context, 'There are no calendars on this phone yet');
      return;
    }
    await showCalendarSheet(context, calendars);
  }

  @override
  Widget build(BuildContext context) {
    final calendars = Get.find<CalendarController>();
    final tasks = Get.find<TaskController>();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.colors.ground,
        surfaceTintColor: Colors.transparent,
        title: Text('Import', style: context.text.titleLarge),
      ),
      body: Obx(
        () => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            for (final child in [
              if (calendars.supported)
                _Option(
                  icon: Icons.event_repeat_rounded,
                  title: 'Link a calendar',
                  body:
                      'Its events become todos with reminders, and stay up to '
                      'date.'
                      '${ReminderService.onIPhone ? ' For Google Calendar, '
                                'first add your account in Settings > Apps > Calendar > '
                                'Calendar Accounts.' : ''}',
                  onTap: () => _link(context),
                ),
              if (calendars.supported)
                _Option(
                  icon: Icons.upload_file_rounded,
                  title: 'Choose a file',
                  body: 'A calendar (.ics), a table (.csv) or plain text.',
                  onTap: () => _file(context),
                ),
              _Option(
                icon: Icons.content_paste_rounded,
                title: 'Paste a plan',
                body:
                    'A list of what to do, with days and times if it has any.',
                onTap: () => _paste(context),
              ),
              if (calendars.links.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 20, 6, 12),
                  child: Text(
                    'Linked calendars',
                    style: context.text.titleLarge,
                  ),
                ),
              for (final link in calendars.links)
                _Linked(
                  link: link,
                  task: tasks.taskById(link.taskId)?.title,
                  onUnlink: () {
                    calendars.unlink(link);
                    showMessage(
                      context,
                      'Unlinked. Its todos are still here.',
                      undo: () => calendars.link(link),
                    );
                  },
                ),
              if (calendars.links.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                  child: Text(
                    'I look for changes whenever you open Pebbly.',
                    style: context.text.bodyMedium!.copyWith(
                      color: context.colors.muted,
                    ),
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
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final VoidCallback onTap;
  const _Option({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 10,
        ),
        leading: Icon(icon, color: context.colors.ink),
        title: Text(title, style: context.text.titleMedium),
        subtitle: Text(
          body,
          style: context.text.bodyMedium!.copyWith(color: context.colors.muted),
        ),
      ),
    ),
  );
}

class _Linked extends StatelessWidget {
  final CalendarLink link;

  /// Null once the task has been deleted.
  final String? task;
  final VoidCallback onUnlink;
  const _Linked({
    required this.link,
    required this.task,
    required this.onUnlink,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(24),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(18, 6, 8, 6),
        title: Text(link.name, style: context.text.titleMedium),
        subtitle: Text(
          [
            task == null ? 'Its task was deleted' : 'Goes to $task',
            if (link.words.isNotEmpty) 'only “${link.words}”',
          ].join(', '),
          style: context.text.bodyMedium!.copyWith(color: context.colors.muted),
        ),
        trailing: IconButton(
          onPressed: onUnlink,
          tooltip: 'Unlink ${link.name}',
          icon: const Icon(Icons.link_off_rounded),
        ),
      ),
    ),
  );
}

class _PasteSheet extends StatefulWidget {
  const _PasteSheet();

  @override
  State<_PasteSheet> createState() => _PasteSheetState();
}

class _PasteSheetState extends State<_PasteSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final copied = await Clipboard.getData(Clipboard.kTextPlain);
    if (copied?.text != null && mounted) _text.text = copied!.text!;
  }

  @override
  Widget build(BuildContext context) => FormSheet(
    fields: [
      Text('Paste a plan', style: context.text.headlineMedium),
      const SizedBox(height: 8),
      Text(
        'Put each todo on its own line, with its day and time first. Lines '
        'under it become its notes.',
        style: context.text.bodyLarge!.copyWith(color: context.colors.muted),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _text,
        minLines: 6,
        maxLines: 10,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText:
              '5 Jan 9:00 AM Read about DNS\n'
              '  It turns names into addresses.\n'
              '6 Jan 6 PM Go to class',
        ),
      ),
      TextButton.icon(
        onPressed: _paste,
        icon: const Icon(Icons.content_paste_rounded),
        label: const Text('Paste what I copied'),
      ),
    ],
    button: ListenableBuilder(
      listenable: _text,
      builder: (context, _) => FilledButton(
        onPressed: _text.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _text.text),
        child: const Text('Find the todos'),
      ),
    ),
  );
}
