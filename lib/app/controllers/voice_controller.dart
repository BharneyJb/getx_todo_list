import 'dart:async';

import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../data/device.dart';
import '../data/todo.dart';
import '../data/voice_note.dart';
import 'reader.dart';
import 'task_controller.dart';

/// Records voice notes, plays them and has the phone write them down.
class VoiceController extends GetxController {
  /// Where voice notes go that aren't about a todo yet.
  static const taskTitle = 'Voice notes';
  static const _taskIcon = 15;
  static const _untitled = 'Voice note, ';
  static const longest = Duration(minutes: 30);

  final _device = Get.find<DeviceService>();
  final _tasks = Get.find<TaskController>();
  late final StreamSubscription<void> _listener;

  bool get supported => _device.supported;

  /// The file being recorded, if any.
  String? _recording;
  DateTime? _startedAt;

  /// How loud it is right now, from 0 to 1.
  final level = 0.0.obs;

  /// Goes up when the phone ends a recording itself, such as for a call.
  final cutOff = 0.obs;

  /// The file being played.
  final playing = RxnString();

  /// The files whose words are being written down.
  final writing = <String>{}.obs;

  /// Why a file's words couldn't be written down.
  final problems = <String, String>{}.obs;

  @override
  void onInit() {
    super.onInit();
    _listener = _device.voice.stream.listen((update) {
      switch (update.news) {
        case VoiceNews.level:
          level.value = update.level;
        case VoiceNews.cutOff:
          if (_recording != null) cutOff.value++;
        case VoiceNews.played:
          playing.value = null;
      }
    });
    tidy();
  }

  @override
  void onClose() {
    _listener.cancel();
    super.onClose();
  }

  /// Deletes recordings that no todo has any more. This waits for the next
  /// start of the app, because deleting a todo can be undone.
  Future<void> tidy() => _device.keepRecordings([
    for (final task in _tasks.tasks)
      for (final todo in task.todos)
        for (final note in todo.voiceNotes) note.file,
  ]);

  // Recording

  Future<bool> requestMicrophone() => _device.requestMicrophone();

  /// Starts recording. Returns false if the microphone is busy or missing.
  Future<bool> start() async {
    Get.find<Reader>().stop();
    await stopPlaying();
    level.value = 0;
    final now = _tasks.now();
    final file = 'voice-${now.microsecondsSinceEpoch}';
    if (!await _device.startRecording(file)) return false;
    _recording = file;
    _startedAt = now;
    return true;
  }

  Future<void> discard() async {
    _recording = null;
    await _device.stopRecording();
    await tidy();
  }

  /// Ends the recording and adds it to a todo, or to a new one. Returns the
  /// todo's id, or null if there is nothing in it.
  Future<int?> finish({int? todoId}) async {
    final file = _recording;
    if (file == null) return null;
    _recording = null;
    final seconds = await _device.stopRecording();
    if (seconds == null) return null;
    final note = VoiceNote(
      file: file,
      recordedAt: _startedAt!,
      seconds: seconds.round(),
    );
    final item = todoId == null ? null : _tasks.itemById(todoId);
    final Todo todo;
    if (item != null) {
      todo = item.todo.withVoice(voiceNotes: [...item.todo.voiceNotes, note]);
      _tasks.changeTodos(item.task.id, change: [todo]);
    } else {
      todo = Todo.create(
        '$_untitled${DateFormat('d MMM').add_jm().format(_startedAt!)}',
      ).withVoice(voiceNotes: [note]);
      final task =
          _tasks.tasks.firstWhereOrNull((task) => task.title == taskTitle) ??
          _tasks.addTask(
            title: taskTitle,
            icon: _taskIcon,
            color: _tasks.nextColor,
          );
      _tasks.changeTodos(task.id, add: [todo]);
    }
    unawaited(write(todo.id, note));
    return todo.id;
  }

  void remove(int todoId, VoiceNote note) {
    if (playing.value == note.file) stopPlaying();
    _change(todoId, (todo) {
      return todo.withVoice(
        voiceNotes: [
          for (final other in todo.voiceNotes)
            if (other.file != note.file) other,
        ],
      );
    });
  }

  void restore(int todoId, VoiceNote note) => _change(
    todoId,
    (todo) => todo.withVoice(
      voiceNotes: [...todo.voiceNotes, note]
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt)),
    ),
  );

  void _change(int todoId, Todo Function(Todo) change) {
    final item = _tasks.itemById(todoId);
    if (item == null) return;
    _tasks.changeTodos(item.task.id, change: [change(item.todo)]);
  }

  // Playing

  Future<void> play(VoiceNote note) async {
    Get.find<Reader>().pause();
    playing.value = note.file;
    if (!await _device.playRecording(note.file)) playing.value = null;
  }

  Future<void> stopPlaying() async {
    if (playing.value == null) return;
    playing.value = null;
    await _device.stopPlaying();
  }

  // Writing down

  /// Adds what was said to the todo's notes.
  Future<void> write(int todoId, VoiceNote note) async {
    if (!writing.add(note.file)) return;
    problems.remove(note.file);
    try {
      final words = (await _device.transcribe(note.file)).trim();
      if (words.isEmpty) {
        problems[note.file] = 'I didn’t hear any words.';
        return;
      }
      _change(todoId, (todo) {
        final named = !todo.title.startsWith(_untitled);
        return todo.withVoice(
          title: named ? null : titleFrom(words),
          notes: todo.notes.isEmpty ? words : '${todo.notes}\n\n$words',
          voiceNotes: [
            for (final other in todo.voiceNotes)
              other.file == note.file ? other.asWritten : other,
          ],
        );
      });
    } on PlatformException catch (error) {
      problems[note.file] = switch (error.code) {
        'unsupported' => 'This phone can’t turn recordings into text.',
        'denied' =>
          'Allow speech recognition for Pebbly in your phone’s settings.',
        'language' =>
          'Your phone is getting ready for your language. Try again in a few '
              'minutes, on Wi-Fi.',
        'network' => 'Your phone needs the internet for this. Try again later.',
        _ => 'I couldn’t write this one down.',
      };
    } finally {
      writing.remove(note.file);
    }
  }

  /// The first sentence, or as much of it as makes a good title.
  static String titleFrom(String words) {
    const most = 60;
    final first = words.split(RegExp(r'(?<=[.?!])\s|\n')).first.trim();
    if (first.length <= most) return first.replaceFirst(RegExp(r'\.$'), '');
    final cut = first.substring(0, most).lastIndexOf(' ');
    return '${first.substring(0, cut < 20 ? most : cut)}…';
  }
}
