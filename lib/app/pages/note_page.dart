import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/reader.dart';
import '../controllers/task_controller.dart';
import '../controllers/voice_controller.dart';
import '../core/dates.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/device.dart';
import '../data/note_text.dart';
import '../data/todo.dart';
import '../data/voice_note.dart';
import '../widgets/complete.dart';
import '../widgets/messages.dart';
import '../widgets/record_sheet.dart';
import '../widgets/todo_sheet.dart';
import '../widgets/voice_note_tile.dart';

/// A todo's notes and voice notes, to read or to listen to.
class NotePage extends StatefulWidget {
  final int todoId;

  /// Whether to start on a new voice note straight away.
  final bool record;
  const NotePage({super.key, required this.todoId, this.record = false});

  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  static const _speeds = [1.0, 1.25, 1.5, 0.75];

  final _tasks = Get.find<TaskController>();
  final _profile = Get.find<ProfileController>();
  final _reader = Get.find<Reader>();
  final _voice = Get.find<VoiceController>();
  final _links = <TapGestureRecognizer>[];

  /// One for each part that can be read aloud, to scroll along with it.
  final _parts = <int, GlobalKey>{};
  late final Worker _follow;

  /// The page closes when its todo is deleted.
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    if (widget.record) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _record());
    }
    _follow = ever(_reader.part, (part) {
      final place = _parts[part]?.currentContext;
      if (place == null || !mounted) return;
      Scrollable.ensureVisible(
        place,
        alignment: 0.3,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
      );
    });
  }

  @override
  void dispose() {
    _follow.dispose();
    _reader.stop();
    _voice.stopPlaying();
    _forgetLinks();
    super.dispose();
  }

  void _forgetLinks() {
    for (final link in _links) {
      link.dispose();
    }
    _links.clear();
  }

  /// The title, and then every line that has something to say.
  static List<String> _spoken(Todo todo) => [
    todo.title,
    for (final line in todo.notes.split('\n'))
      if (spokenLine(line) case final words when words.isNotEmpty) words,
  ];

  Future<void> _listen(Todo todo) async {
    if (_reader.part.value != null) return _reader.pause();
    await _voice.stopPlaying();
    final reading = await _reader.play(
      _spoken(todo),
      speed: _profile.value.readingSpeed,
    );
    if (!reading && mounted) {
      showMessage(
        context,
        'Your phone has no voice for this. Look for text-to-speech in its '
        'settings.',
      );
    }
  }

  void _changeSpeed(Todo todo) {
    final speed = _profile.value.readingSpeed;
    final next = _speeds[(_speeds.indexOf(speed) + 1) % _speeds.length];
    _profile.save(_profile.value.copyWith(readingSpeed: next));
    // The part being read starts again at the new speed.
    if (_reader.part.value != null) _reader.play(_spoken(todo), speed: next);
  }

  Future<void> _record() async {
    if (mounted) await recordVoiceNote(context, todoId: widget.todoId);
  }

  void _done(TodoItem item) {
    HapticFeedback.mediumImpact();
    final navigator = Navigator.of(context)..pop();
    completeTodo(navigator, item.task.id, item.todo);
  }

  /// Its words stay in the notes.
  void _deleteVoice(int todoId, VoiceNote note) {
    _voice.remove(todoId, note);
    showMessage(
      context,
      'Voice note deleted',
      undo: () => _voice.restore(todoId, note),
    );
  }

  Future<void> _edit(TodoItem item) {
    _reader.stop();
    return showTodoSheet(context, taskId: item.task.id, todo: item.todo);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final item = _tasks.itemById(widget.todoId);
    if (item == null) {
      if (!_closing) {
        _closing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pop();
        });
      }
      return const Scaffold();
    }
    final (:task, :todo) = item;
    final color = Color(task.color);
    final part = _reader.part.value;
    final speed = _profile.value.readingSpeed;
    final settled = todo.settledOn(_tasks.today);
    final muted = context.text.labelMedium!.copyWith(
      color: context.colors.muted,
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.colors.ground,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_voice.supported)
            IconButton(
              onPressed: _record,
              tooltip: 'Record a voice note',
              icon: const Icon(Icons.mic_rounded),
            ),
          IconButton(
            onPressed: () => _edit(item),
            tooltip: 'Edit todo',
            icon: const Icon(Icons.edit_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Part(
                    key: _parts[0] ??= GlobalKey(),
                    color: part == 0 ? color : null,
                    child: Text(todo.title, style: context.text.headlineMedium),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 14),
                    child: Row(
                      children: [
                        Icon(
                          iconFor(task.icon),
                          size: 16,
                          color: context.colors.muted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            [
                              task.title,
                              if (todo.due != null)
                                describeDay(todo.due!, _tasks.today),
                              if (todo.times.isNotEmpty)
                                todo.times.map(describeTime).join(', '),
                            ].join(' · '),
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ..._notes(todo, part, color),
                  if (todo.voiceNotes.isNotEmpty) const SizedBox(height: 20),
                  for (final note in todo.voiceNotes)
                    VoiceNoteTile(
                      key: ValueKey(note.file),
                      todoId: todo.id,
                      note: note,
                      onDelete: () => _deleteVoice(todo.id, note),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: Material(
        color: context.colors.surface,
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    if (_reader.supported) ...[
                      IconButton.filled(
                        onPressed: () => _listen(todo),
                        tooltip: part == null ? 'Listen' : 'Pause',
                        style: IconButton.styleFrom(
                          fixedSize: const Size(56, 56),
                          backgroundColor: color,
                          foregroundColor: onColor(color),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        icon: Icon(
                          part == null
                              ? Icons.volume_up_rounded
                              : Icons.pause_rounded,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _changeSpeed(todo),
                        child: Text(
                          '${speed.toString().replaceFirst('.0', '')}×',
                          semanticsLabel: 'Reading speed $speed',
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: settled
                          ? Text('Done', style: muted)
                          : FilledButton(
                              onPressed: () => _done(item),
                              child: const Text('Done'),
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
  });

  List<Widget> _notes(Todo todo, int? reading, Color color) {
    _forgetLinks();
    var part = 0;
    return [
      for (final line in todo.notes.split('\n'))
        if (line.trim().isEmpty)
          const SizedBox(height: 14)
        else
          () {
            final index = spokenLine(line).isEmpty ? null : ++part;
            return _Part(
              key: index == null ? null : _parts[index] ??= GlobalKey(),
              color: index != null && index == reading ? color : null,
              child: _line(line),
            );
          }(),
    ];
  }

  Widget _line(String line) {
    final style = context.text.bodyLarge!;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final (:text, :bold, :link) in noteParts(line))
            TextSpan(
              text: text,
              style: link != null
                  ? const TextStyle(decoration: TextDecoration.underline)
                  : bold
                  ? const TextStyle(fontWeight: FontWeight.w600)
                  : null,
              recognizer: link == null ? null : _open(link),
            ),
        ],
      ),
    );
  }

  TapGestureRecognizer _open(Uri link) {
    final tap = TapGestureRecognizer()
      ..onTap = () => Get.find<DeviceService>().openLink(link);
    _links.add(tap);
    return tap;
  }
}

/// A part of the notes, marked while it's being read aloud.
class _Part extends StatelessWidget {
  final Color? color;
  final Widget child;
  const _Part({super.key, required this.color, required this.child});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color == null ? null : context.soften(color!),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}
