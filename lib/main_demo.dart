import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'app/core/dates.dart';
import 'app/core/theme.dart';
import 'app/data/category.dart';
import 'app/data/profile.dart';
import 'app/data/reminders.dart';
import 'app/data/repeat.dart';
import 'app/data/storage.dart';
import 'app/data/task.dart';
import 'app/data/todo.dart';
import 'main.dart' as app;

/// The version people can try in a browser. It starts again on every visit, on
/// sample tasks, or wherever `?start=` says:
///
/// - `welcome`: the welcome screens
/// - `reminder`: a reminder, over the sample tasks
///
///     flutter build web -t lib/main_demo.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await StorageService().init();
  final start = Uri.base.queryParameters['start'];
  final welcome = start == 'welcome';
  final today = dayOf(DateTime.now());
  final tasks = welcome ? const <Task>[] : sampleTasks(today);
  storage
    ..writeJson(profileKey, Profile(onboarded: !welcome))
    ..writeJson(tasksKey, tasks)
    ..writeJson(activityKey, welcome ? const {} : sampleActivity(today));
  // The app keeps a service that is already there.
  final reminders = Get.put<ReminderService>(DemoReminders());
  if (start == 'reminder') {
    final todo = tasks.first.todos.firstWhere((todo) => !todo.done);
    reminders.events.value = (todoId: todo.id, action: ReminderAction.open);
  }
  await app.main();
}

/// Browsers can't send the app's reminders, so this opens the reminder screen
/// itself when someone asks for a test.
class DemoReminders extends ReminderService {
  @override
  Future<void> test({required bool ring, required Color color}) async {
    Future.delayed(const Duration(seconds: 10), () {
      events.value = (
        todoId: ReminderService.testId,
        action: ReminderAction.open,
      );
    });
  }
}

List<Task> sampleTasks(DateTime today) {
  DateTime day(int offset) => addDays(today, offset);
  Todo todo(String title, {int? due, int? remindAt, String notes = ''}) =>
      Todo.create(
        title,
        notes: notes,
        due: due == null ? null : day(due),
        remindAt: remindAt,
      );
  Todo done(String title, int daysAgo) =>
      Todo.create(title).completed(day(-daysAgo));
  Task task(
    String title,
    int icon,
    int stone,
    List<Todo> todos, {
    int? deadline,
    TaskCategory? category,
  }) => Task(
    id: newId(),
    title: title,
    icon: icon,
    color: stoneColors[stone].toARGB32(),
    todos: todos,
    deadline: deadline == null ? null : day(deadline),
    category: category,
  );
  Todo habit(String title, Repeat repeat, int remindAt, List<int> daysAgo) =>
      Todo(
        id: newId(),
        title: title,
        due: today,
        times: [remindAt],
        repeat: repeat,
        doneDays: [for (final n in daysAgo) day(-n)],
      );
  return [
    task(
      'Launch my portfolio',
      5,
      3,
      [
        done('Pick four projects', 5),
        done('Write the about page', 1),
        done('Choose a domain', 0),
        todo(
          'Record a demo video',
          due: 0,
          remindAt: 18 * 60,
          notes:
              '**Show three things**\n'
              '- What the app is for\n'
              '- The part I’m proudest of\n'
              '- How to try it',
        ),
        todo('Ask Tobi for feedback', due: 1),
      ],
      deadline: 2,
      category: TaskCategory.work,
    ),
    task(
      'Get fit',
      6,
      1,
      [
        done('Find my trainers', 1),
        habit('Take a 20 minute walk', const Repeat.daily(), 17 * 60, [
          6,
          5,
          3,
          2,
          1,
        ]),
        todo('Plan three workouts', due: 0),
        todo('Buy running shoes'),
        todo('Cook a proper meal'),
      ],
      deadline: 6,
      category: TaskCategory.fitness,
    ),
    task('Save for a trip', 4, 2, [
      done('Pick where to go', 6),
      done('Set a weekly limit', 0),
      todo('Cancel old subscriptions', due: -1),
      todo('Move ₦20,000 across', due: 3),
      todo('Compare flights'),
    ], deadline: 24),
    task('Ṣọlá’s birthday', 12, 6, [
      done('Order the cake', 4),
      done('Book a table', 4),
      done('Wrap the present', 3),
    ]),
  ];
}

/// How many todos were done on each of the last seven days.
Map<String, int> sampleActivity(DateTime today) => {
  for (final (daysAgo, count) in const [2, 5, 0, 2, 4, 1, 3].indexed)
    if (count > 0) dayKey(addDays(today, -daysAgo)): count,
};
