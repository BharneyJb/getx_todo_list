import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:timezone/timezone.dart' as tz;

import 'task.dart';
import 'todo.dart';

/// What someone did with a reminder.
enum ReminderAction { open, done, snooze }

typedef ReminderEvent = ({int todoId, ReminderAction action});

/// Reminds people of todos with a sound, a vibration and, when the phone is
/// locked, a screen of its own.
class ReminderService extends GetxService {
  /// Stands in for a todo's id in the reminder people can try out.
  static const testId = 1;

  static const _screen = MethodChannel('pebbly/reminders');
  final _plugin = FlutterLocalNotificationsPlugin();

  /// The latest reminder to be tapped or to open the app.
  final events = Rxn<ReminderEvent>();

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<ReminderService> init() async {
    if (!supported) return this;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveNotificationResponse: _receive,
    );
    // The first version's reminders used the phone's default sound.
    await _android?.deleteNotificationChannel(channelId: 'reminders');
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && response != null) {
      _receive(response);
    }
    return this;
  }

  void _receive(NotificationResponse response) {
    final todoId = int.tryParse(response.payload ?? '');
    if (todoId == null) return;
    events.value = (
      todoId: todoId,
      action:
          ReminderAction.values.asNameMap()[response.actionId] ??
          ReminderAction.open,
    );
  }

  // Permissions

  /// Asks to send notifications. Returns false if the person says no.
  Future<bool> requestPermission() async =>
      !supported || (await _android?.requestNotificationsPermission() ?? true);

  /// Whether reminders can arrive to the minute.
  Future<bool> canBeExact() async =>
      !supported || (await _android?.canScheduleExactNotifications() ?? true);

  Future<void> requestExact() async => _android?.requestExactAlarmsPermission();

  /// Whether reminders can fill the lock screen.
  Future<bool> canFillScreen() async =>
      !supported ||
      (await _screen.invokeMethod<bool>('canFillScreen') ?? false);

  Future<void> requestFillScreen() async =>
      _android?.requestFullScreenIntentPermission();

  /// Puts the lock screen back on top once a reminder has been answered.
  Future<void> leaveLockScreen() async {
    if (supported) await _screen.invokeMethod<void>('leaveLockScreen');
  }

  // Scheduling

  /// Makes the reminder for [todo] match its current state. It rings for half
  /// a minute if [ring] is set, and chimes once if not.
  Future<void> update(Todo todo, Task task, {required bool ring}) async {
    if (!supported) return;
    await _plugin.cancel(id: todo.id);
    final time = todo.reminderTime;
    if (todo.done || time == null || !time.isAfter(DateTime.now())) return;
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
  Future<void> test({required bool ring, required Color color}) async {
    if (!supported) return;
    await _schedule(
      id: testId,
      title: 'This is a test reminder',
      body: 'This is how your todos will reach you',
      time: DateTime.now().add(const Duration(seconds: 10)),
      color: color,
      ring: ring,
    );
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    required Color color,
    required bool ring,
  }) async {
    final exact = await canBeExact();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      payload: '$id',
      scheduledDate: tz.TZDateTime.from(time, tz.UTC),
      notificationDetails: NotificationDetails(
        android: _details(ring: ring, color: color),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  AndroidNotificationDetails _details({
    required bool ring,
    required Color color,
  }) => AndroidNotificationDetails(
    ring ? 'ring_1' : 'chime_1',
    ring ? 'Ringing reminders' : 'Quiet reminders',
    channelDescription: ring ? 'Rings for half a minute' : 'Chimes once',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.reminder,
    visibility: NotificationVisibility.public,
    sound: RawResourceAndroidNotificationSound(
      ring ? 'pebble_ring' : 'pebble_chime',
    ),
    // Follows the ringer, so silent mode still means silent.
    audioAttributesUsage: ring
        ? AudioAttributesUsage.notificationRingtone
        : AudioAttributesUsage.notification,
    vibrationPattern: Int64List.fromList([
      0,
      for (var i = 0; i < (ring ? 16 : 1); i++) ...[
        120,
        90,
        120,
        90,
        260,
        if (i < 15) 1070,
      ],
    ]),
    color: color,
    largeIcon: const DrawableResourceAndroidBitmap('splash_pebble'),
    fullScreenIntent: ring,
    actions: const [
      AndroidNotificationAction('done', 'Done', showsUserInterface: true),
      AndroidNotificationAction(
        'snooze',
        'Snooze 10 min',
        showsUserInterface: true,
      ),
    ],
  );

  Future<void> cancel(int id) async {
    if (supported) await _plugin.cancel(id: id);
  }

  Future<void> cancelAll() async {
    if (supported) await _plugin.cancelAll();
  }
}
