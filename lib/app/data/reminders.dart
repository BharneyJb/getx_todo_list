import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'alarms.dart';
import 'task.dart';
import 'todo.dart';

/// What someone did with a reminder.
/// [later] asks for an hour more, and [tomorrow] for another day.
enum ReminderAction { open, done, snooze, later, tomorrow }

typedef ReminderEvent = ({int todoId, ReminderAction action});

/// Reminds people of todos with a sound, a vibration and the person's own
/// pebble: on top of other apps, or on the whole screen if the phone is locked.
/// The Kotlin code next to MainActivity does the work, because reminders have
/// to arrive while the app is closed.
class ReminderService extends GetxService {
  /// Stands in for a todo's id in the reminder people can try out.
  static const testId = 1;

  /// These stand in for a todo's id in messages about everything at once.
  static const cheerId = 2, reviewId = 3, reportId = 4;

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

  /// Replaces everything still to come for a todo with [alarms]. They ring for
  /// half a minute if [ring] is set, and chime once if not.
  Future<void> update(
    Todo todo,
    Task task,
    List<Alarm> alarms, {
    required bool ring,
  }) => _schedule(todo.id, 'todo', alarms, Color(task.color), ring: ring);

  /// Replaces one kind of message, by its id, with [alarms].
  Future<void> updateMessages(int id, List<Alarm> alarms, Color color) =>
      alarms.isEmpty
      ? cancel(id)
      : _schedule(id, 'message', alarms, color, ring: false);

  /// Sends a pretend reminder in ten seconds.
  Future<void> test({required bool ring, required Color color}) => _schedule(
    testId,
    'todo',
    [
      (
        time: DateTime.now().add(const Duration(seconds: 10)),
        title: 'This is a test reminder',
        body: 'Your todos will look like this',
        ask: false,
      ),
    ],
    color,
    ring: ring,
  );

  Future<void> _schedule(
    int id,
    String kind,
    List<Alarm> alarms,
    Color color, {
    required bool ring,
  }) => _tell('schedule', {
    'id': id,
    'kind': kind,
    'color': color.toARGB32(),
    'ring': ring,
    'alarms': [
      for (final (:time, :title, :body, :ask) in alarms)
        {
          'time': time.millisecondsSinceEpoch,
          'title': title,
          'body': body,
          'ask': ask,
        },
    ],
  });

  /// Takes away a reminder that has arrived. Later ones still come.
  Future<void> silence(int id) => _tell('silence', id);

  /// Cancels everything still to come, and silences what has arrived.
  Future<void> cancel(int id) => _tell('cancel', id);

  Future<void> cancelAll() => _tell('cancelAll');

  /// Saves pictures of the person's pebble for reminders to use.
  Future<void> savePebble({
    required Uint8List awake,
    required Uint8List blinking,
  }) => _tell('savePebble', {'awake': awake, 'blinking': blinking});
}
