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
/// An iPhone only allows a notification, with the pebble as its picture.
/// The Kotlin code next to MainActivity and the Swift code next to AppDelegate
/// do the work, because reminders have to arrive while the app is closed.
class ReminderService extends GetxService {
  /// Stands in for a todo's id in the reminder people can try out.
  static const testId = 1;

  /// These stand in for a todo's id in messages about everything at once.
  static const cheerId = 2, reviewId = 3, reportId = 4;
  // 5 is taken by ReminderPlan.refillId in Swift.

  static const _phone = MethodChannel('pebbly/reminders');

  /// The latest reminder to be answered or to open the app.
  final events = Rxn<ReminderEvent>();

  bool get supported => _onAndroid || onIPhone;

  static bool get _onAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get onIPhone =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<ReminderService> init() async {
    if (!supported) return this;
    _phone.setMethodCallHandler((call) async {
      if (call.method == 'chosen') await _takeChoice();
    });
    // The app must open even if the phone is slow to answer.
    await _takeChoice().timeout(const Duration(seconds: 2), onTimeout: () {});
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

  /// Asks the phone, or says yes if the question isn't [on] this kind of phone.
  Future<bool> _allows(String question, {required bool on}) async =>
      !on || (await _phone.invokeMethod<bool>(question) ?? false);

  Future<void> _tell(String method, [Object? arguments]) async {
    if (supported) await _phone.invokeMethod<void>(method, arguments);
  }

  /// Asks to send notifications. Returns false if the person says no.
  Future<bool> requestPermission() =>
      _allows('requestPermission', on: supported);

  /// Whether reminders can arrive to the minute.
  Future<bool> canBeExact() => _allows('canBeExact', on: _onAndroid);

  Future<void> requestExact() => _tell('requestExact');

  /// Whether reminders can fill the lock screen.
  Future<bool> canFillScreen() => _allows('canFillScreen', on: _onAndroid);

  Future<void> requestFillScreen() => _tell('requestFillScreen');

  /// Whether the pebble can pop up on top of other apps. If not, reminders use
  /// the phone's standard pop-up, which can't be redesigned.
  Future<bool> canPopUp() => _allows('canPopUp', on: _onAndroid);

  Future<void> requestPopUp() => _tell('requestPopUp');

  /// Whether an iPhone keeps a reminder on screen until it's answered.
  Future<bool> canStay() => _allows('canStay', on: onIPhone);

  Future<void> requestStay() => _tell('requestStay');

  /// Puts the lock screen back on top once a reminder has been answered.
  Future<void> leaveLockScreen() async {
    if (_onAndroid) await _tell('leaveLockScreen');
  }

  // Problems

  /// Notes why the app couldn't start, for [problemReport].
  static Future<void> startFailed(Object error, StackTrace stack) async {
    if (!_onAndroid) return;
    // Errors about saved data can quote it, so only their kind is kept.
    await _phone.invokeMethod<void>(
      'startFailed',
      '${error.runtimeType}\n${'$stack'.split('\n').take(12).join('\n')}',
    );
  }

  /// What the app was doing when it last got stuck while opening, or null.
  Future<String?> problemReport() async =>
      _onAndroid ? _phone.invokeMethod<String>('problemReport') : null;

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
