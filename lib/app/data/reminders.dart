import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'task.dart';
import 'todo.dart';

/// What someone did with a reminder.
enum ReminderAction { open, done, snooze }

typedef ReminderEvent = ({int todoId, ReminderAction action});

/// Reminds people of todos with a sound, a vibration and the person's own
/// pebble: on top of other apps, or on the whole screen if the phone is locked.
/// The Kotlin code next to MainActivity does the work, because reminders have
/// to arrive while the app is closed.
class ReminderService extends GetxService {
  /// Stands in for a todo's id in the reminder people can try out.
  static const testId = 1;

  static const _phone = MethodChannel('pebbly/reminders');

  /// The latest reminder to be answered or to open the app.
  final events = Rxn<ReminderEvent>();

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<ReminderService> init() async {
    if (!supported) return this;
    _phone.setMethodCallHandler((call) async {
      if (call.method == 'chosen') await _takeChoice();
    });
    await _takeChoice();
    return this;
  }

  Future<void> _takeChoice() async {
    final choice = await _phone.invokeMapMethod<String, Object?>('takeChoice');
    if (choice == null) return;
    events.value = (
      todoId: choice['id']! as int,
      action:
          ReminderAction.values.asNameMap()[choice['action']] ??
          ReminderAction.open,
    );
  }

  // Permissions

  Future<bool> _allows(String question) async =>
      !supported || (await _phone.invokeMethod<bool>(question) ?? false);

  Future<void> _tell(String method, [Object? arguments]) async {
    if (supported) await _phone.invokeMethod<void>(method, arguments);
  }

  /// Asks to send notifications. Returns false if the person says no.
  Future<bool> requestPermission() => _allows('requestPermission');

  /// Whether reminders can arrive to the minute.
  Future<bool> canBeExact() => _allows('canBeExact');

  Future<void> requestExact() => _tell('requestExact');

  /// Whether reminders can fill the lock screen.
  Future<bool> canFillScreen() => _allows('canFillScreen');

  Future<void> requestFillScreen() => _tell('requestFillScreen');

  /// Whether the pebble can pop up on top of other apps. If not, reminders use
  /// the phone's standard pop-up, which can't be redesigned.
  Future<bool> canPopUp() => _allows('canPopUp');

  Future<void> requestPopUp() => _tell('requestPopUp');

  /// Puts the lock screen back on top once a reminder has been answered.
  Future<void> leaveLockScreen() => _tell('leaveLockScreen');

  // Scheduling

  /// Makes the reminder for [todo] match its current state. It rings for half
  /// a minute if [ring] is set, and chimes once if not.
  Future<void> update(Todo todo, Task task, {required bool ring}) async {
    final time = todo.reminderTime;
    if (todo.done || time == null || !time.isAfter(DateTime.now())) {
      return cancel(todo.id);
    }
    await _schedule(
      id: todo.id,
      title: todo.title,
      body: 'A step towards ${task.title}',
      time: time,
      color: Color(task.color),
      ring: ring,
    );
  }

  /// Sends a pretend reminder in ten seconds.
  Future<void> test({required bool ring, required Color color}) => _schedule(
    id: testId,
    title: 'This is a test reminder',
    body: 'Your todos will look like this',
    time: DateTime.now().add(const Duration(seconds: 10)),
    color: color,
    ring: ring,
  );

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    required Color color,
    required bool ring,
  }) => _tell('schedule', {
    'id': id,
    'title': title,
    'body': body,
    'time': time.millisecondsSinceEpoch,
    'color': color.toARGB32(),
    'ring': ring,
  });

  /// Cancels a reminder, and silences it if it has already arrived.
  Future<void> cancel(int id) => _tell('cancel', id);

  Future<void> cancelAll() => _tell('cancelAll');

  /// Saves pictures of the person's pebble for reminders to use.
  Future<void> savePebble({
    required Uint8List awake,
    required Uint8List blinking,
  }) => _tell('savePebble', {'awake': awake, 'blinking': blinking});
}
