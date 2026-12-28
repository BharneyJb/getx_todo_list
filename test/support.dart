import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/controllers/calendar_controller.dart';
import 'package:getx_todo_list/app/controllers/profile_controller.dart';
import 'package:getx_todo_list/app/controllers/reader.dart';
import 'package:getx_todo_list/app/controllers/task_controller.dart';
import 'package:getx_todo_list/app/controllers/voice_controller.dart';
import 'package:getx_todo_list/app/data/alarms.dart';
import 'package:getx_todo_list/app/data/device.dart';
import 'package:getx_todo_list/app/data/reminders.dart';
import 'package:getx_todo_list/app/data/storage.dart';
import 'package:getx_todo_list/app/data/task.dart';
import 'package:getx_todo_list/app/data/todo.dart';

/// A Wednesday morning.
final testNow = DateTime(2026, 12, 23, 10);
final testToday = DateTime(2026, 12, 23);

/// Keeps everything in memory, so tests don't touch the disk.
class FakeStorage extends StorageService {
  final Map<String, dynamic> values = {};

  @override
  dynamic read(String key) => values[key];

  @override
  void write(String key, dynamic value) => values[key] = value;
}

/// Records which todos have a reminder waiting, and whether it will ring.
class FakeReminders extends ReminderService {
  final scheduled = <int, bool>{};

  /// The last alarms set for each todo or kind of message.
  final alarms = <int, List<Alarm>>{};
  bool allowed = true;

  /// Whether the permissions Android leaves to settings have been given.
  bool fullAccess = true;

  @override
  bool get supported => true;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<bool> canBeExact() async => fullAccess;

  @override
  Future<bool> canFillScreen() async => fullAccess;

  @override
  Future<bool> canPopUp() async => fullAccess;

  @override
  Future<bool> canStay() async => fullAccess;

  @override
  Future<void> savePebble({
    required Uint8List awake,
    required Uint8List blinking,
  }) async {}

  @override
  Future<void> leaveLockScreen() async {}

  @override
  Future<void> update(
    Todo todo,
    Task task,
    List<Alarm> alarms, {
    required bool ring,
  }) async {
    scheduled[todo.id] = ring;
    this.alarms[todo.id] = alarms;
  }

  @override
  Future<void> updateMessages(int id, List<Alarm> alarms, Color color) async =>
      this.alarms[id] = alarms;

  final silenced = <int>[], cancelled = <int>[];

  @override
  Future<void> silence(int id) async => silenced.add(id);

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
    alarms.remove(id);
  }

  @override
  Future<void> cancelAll() async => scheduled.clear();
}

/// Stands in for the phone's files, calendars and voice.
class FakeDevice extends DeviceService {
  PickedFile? file;
  bool calendarsAllowed = true;

  /// The events in each calendar, by the calendar's name.
  final inCalendar = <String, List<CalendarEvent>>{};
  final opened = <Uri>[];

  /// What was last read aloud, or null once it was stopped.
  List<String>? reading;
  int run = 0;

  @override
  bool get supported => true;

  @override
  Future<PickedFile?> pickFile() async => file;

  @override
  Future<bool> requestCalendars() async => calendarsAllowed;

  @override
  Future<List<PhoneCalendar>?> calendars() async => !calendarsAllowed
      ? null
      : [
          for (final name in inCalendar.keys)
            (id: name, name: name, account: 'Google'),
        ];

  @override
  Future<List<CalendarEvent>?> events(
    String calendar,
    DateTime from,
    DateTime to,
  ) async => !calendarsAllowed
      ? null
      : (inCalendar[calendar]!
            .where(
              (event) =>
                  !event.start.isBefore(from) && event.start.isBefore(to),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start)));

  @override
  Future<void> openLink(Uri link) async => opened.add(link);

  @override
  Future<bool> speak(
    List<String> parts, {
    required int run,
    required double speed,
  }) async {
    reading = parts;
    this.run = run;
    return true;
  }

  bool microphoneAllowed = true;
  String? recording, playing;
  double? recorded = 65;
  final kept = <String>[];

  /// What it hears in a recording, or the code of what goes wrong.
  String? words, problem;

  @override
  Future<bool> requestMicrophone() async => microphoneAllowed;

  @override
  Future<bool> startRecording(String file) async {
    recording = file;
    return true;
  }

  @override
  Future<double?> stopRecording() async {
    recording = null;
    return recorded;
  }

  @override
  Future<bool> playRecording(String file) async {
    playing = file;
    return true;
  }

  @override
  Future<void> stopPlaying() async => playing = null;

  @override
  Future<String> transcribe(String file) async =>
      problem == null ? words ?? '' : throw PlatformException(code: problem!);

  @override
  Future<void> keepRecordings(List<String> files) async => kept
    ..clear()
    ..addAll(files);

  @override
  Future<void> stopSpeaking() async => reading = null;
}

/// Starts the app's controllers as a fresh launch would, reading [storage].
TaskController launch(
  FakeStorage storage, {
  FakeReminders? reminders,
  FakeDevice? device,
  DateTime? now,
}) {
  Get.reset();
  Get.put<StorageService>(storage);
  Get.put<ReminderService>(reminders ?? FakeReminders());
  Get.put<DeviceService>(device ?? FakeDevice());
  Get.put(ProfileController());
  final tasks = Get.put(TaskController(now: () => now ?? testNow));
  Get.put(CalendarController());
  Get.put(Reader());
  Get.put(VoiceController());
  return tasks;
}

/// A saved list from the first version of the app.
final legacyTasks = jsonEncode([
  {'title': 'Empty', 'icon': 0xe491, 'color': '#ff6a1b9a', 'todos': null},
  {
    'title': 'Films',
    'icon': 0xe8f2,
    'color': '#ffffeb3b',
    'todos': [
      {'title': 'Up', 'done': true},
      {'title': 'Heat', 'done': false},
    ],
  },
]);
