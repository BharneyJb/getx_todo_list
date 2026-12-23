import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:timezone/timezone.dart' as tz;

import 'task.dart';
import 'todo.dart';

/// Sends a notification when a todo's reminder time comes.
class ReminderService extends GetxService {
  final _plugin = FlutterLocalNotificationsPlugin();

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<ReminderService> init() async {
    if (_supported) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
      );
    }
    return this;
  }

  /// Asks to send notifications. Returns false if the person says no.
  Future<bool> requestPermission() async {
    if (!_supported) return true;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? true;
  }

  /// Makes the reminder for [todo] match its current state.
  Future<void> update(Todo todo, Task task) async {
    if (!_supported) return;
    await _plugin.cancel(id: todo.id);
    final time = todo.reminderTime;
    if (todo.done || time == null || !time.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      id: todo.id,
      title: todo.title,
      body: 'A step towards ${task.title}',
      scheduledDate: tz.TZDateTime.from(time, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Todo reminders',
          channelDescription: 'Reminders you set on your todos',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      // Exact alarms need a special permission that Google Play limits to
      // clocks and calendars. This can arrive a few minutes late.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancel(Todo todo) async {
    if (_supported) await _plugin.cancel(id: todo.id);
  }

  Future<void> cancelAll() async {
    if (_supported) await _plugin.cancelAll();
  }
}
