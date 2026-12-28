import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/controllers/calendar_controller.dart';
import 'package:getx_todo_list/app/controllers/task_controller.dart';
import 'package:getx_todo_list/app/data/device.dart';
import 'package:getx_todo_list/app/data/task.dart';

import 'support.dart';

void main() {
  late FakeStorage storage;
  late FakeDevice device;
  late FakeReminders reminders;
  late TaskController tasks;
  late Task task;

  CalendarController calendars() => Get.find();
  List<CalendarEvent> events() => device.inCalendar['Class']!;
  Task fresh() => tasks.taskById(task.id)!;

  CalendarEvent event(
    String id,
    DateTime start, {
    String title = 'Class',
    String notes = '',
    bool wholeDay = false,
  }) => (id: id, title: title, notes: notes, start: start, wholeDay: wholeDay);

  Future<void> link({String words = ''}) => calendars().link(
    CalendarLink(
      calendarId: 'Class',
      name: 'Class',
      words: words,
      taskId: task.id,
    ),
  );

  setUp(() {
    storage = FakeStorage();
    device = FakeDevice()..inCalendar['Class'] = [];
    reminders = FakeReminders();
    tasks = launch(storage, device: device, reminders: reminders);
    task = tasks.addTask(title: 'Learn', icon: 7, color: 0xFF3056F5);
  });

  tearDown(Get.reset);

  test('Events become todos with notes and reminders', () async {
    events().addAll([
      event('1', DateTime(2026, 12, 24, 9), notes: '<b>Hi</b>'),
      event('2', DateTime(2026, 12, 25), title: 'Holiday', wholeDay: true),
      event('3', DateTime(2026, 12, 23, 9), title: 'Passed'),
      event('4', DateTime(2027, 6), title: 'Far away'),
    ]);
    await link();
    expect(
      [for (final todo in fresh().todos) (todo.title, todo.notes, todo.due)],
      [
        ('Class', '**Hi**', DateTime(2026, 12, 24)),
        ('Holiday', '', DateTime(2026, 12, 25)),
      ],
    );
    expect(
      [for (final todo in fresh().todos) todo.times],
      [
        [540],
        [540],
      ],
    );
    expect(reminders.scheduled, hasLength(2));
  });

  test('Only events with the chosen words come across', () async {
    events().addAll([
      event('1', DateTime(2026, 12, 24, 9), title: 'Cyber memo 1'),
      event('2', DateTime(2026, 12, 24, 9), title: 'Dentist'),
    ]);
    await link(words: 'cyber MEMO');
    expect(fresh().todos.single.title, 'Cyber memo 1');
  });

  test('Changes follow, but not over what was changed here', () async {
    events().add(event('1', DateTime(2026, 12, 24, 9)));
    await link();
    final id = fresh().todos.single.id;
    final item = tasks.itemById(id)!;
    tasks.moveTo(item, DateTime(2026, 12, 26));
    await calendars().updateAll();
    expect(fresh().todos.single.due, DateTime(2026, 12, 26));

    device.inCalendar['Class'] = [
      event('1', DateTime(2026, 12, 28, 14), title: 'Later class'),
    ];
    await calendars().updateAll();
    final todo = fresh().todos.single;
    expect((todo.id, todo.title), (id, 'Later class'));
    expect(todo.due, DateTime(2026, 12, 28));
    expect(todo.times, [840]);

    device.inCalendar['Class'] = [];
    await calendars().updateAll();
    expect(fresh().todos, isEmpty);
    expect(reminders.scheduled, isEmpty);
  });

  test('A deleted or finished todo doesn’t come back', () async {
    events().addAll([
      event('1', DateTime(2026, 12, 24, 9)),
      event('2', DateTime(2026, 12, 25, 9), title: 'Run'),
    ]);
    await link();
    tasks.deleteTodo(task.id, fresh().todos.first);
    tasks.toggleTodo(task.id, fresh().todos.single);
    await calendars().updateAll();
    expect(fresh().todos.single.done, isTrue);

    // Finished todos stay, whatever happens to the event.
    device.inCalendar['Class'] = [];
    await calendars().updateAll();
    expect(fresh().todos, hasLength(1));
  });

  test('One that repeats has a single todo, for its next day', () async {
    events().addAll([
      for (final day in [22, 23, 24, 25])
        event('1', DateTime(2026, 12, day, 18)),
    ]);
    await link();
    expect(fresh().todos.single.due, testToday);

    tasks.toggleTodo(task.id, fresh().todos.single);
    await calendars().updateAll();
    expect(
      [for (final todo in fresh().todos) (todo.due!.day, todo.done)],
      [(23, true), (24, false)],
    );

    // Two days later, the one that was missed moves on.
    tasks = launch(storage, device: device, now: DateTime(2026, 12, 25, 8));
    await pumpEventQueue();
    expect(
      [for (final todo in fresh().todos) (todo.due!.day, todo.done)],
      [(23, true), (25, false)],
    );
  });

  test('Nothing is lost when calendars can’t be read', () async {
    events().add(event('1', DateTime(2026, 12, 24, 9)));
    await link();
    device.calendarsAllowed = false;
    await calendars().updateAll();
    expect(fresh().todos, hasLength(1));
    device
      ..calendarsAllowed = true
      ..inCalendar.clear();
    await calendars().updateAll();
    expect(fresh().todos, hasLength(1));

    calendars().unlink(calendars().links.single);
    expect(fresh().todos, hasLength(1));
    expect(storage.readJson(calendarsKey), isEmpty);
  });
}
