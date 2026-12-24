import 'dart:convert';
import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:getx_todo_list/app/controllers/profile_controller.dart';
import 'package:getx_todo_list/app/controllers/task_controller.dart';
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
  Future<void> savePebble({
    required Uint8List awake,
    required Uint8List blinking,
  }) async {}

  @override
  Future<void> leaveLockScreen() async {}

  @override
  Future<void> update(Todo todo, Task task, {required bool ring}) async {
    scheduled.remove(todo.id);
    if (!todo.done && todo.reminderTime != null) scheduled[todo.id] = ring;
  }

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<void> cancelAll() async => scheduled.clear();
}

/// Starts the app's controllers as a fresh launch would, reading [storage].
TaskController launch(
  FakeStorage storage, {
  FakeReminders? reminders,
  DateTime? now,
}) {
  Get.reset();
  Get.put<StorageService>(storage);
  Get.put<ReminderService>(reminders ?? FakeReminders());
  Get.put(ProfileController());
  return Get.put(TaskController(now: () => now ?? testNow));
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
