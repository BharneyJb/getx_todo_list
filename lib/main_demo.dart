import 'package:flutter/widgets.dart';

import 'app/core/dates.dart';
import 'app/core/theme.dart';
import 'app/data/profile.dart';
import 'app/data/storage.dart';
import 'app/data/task.dart';
import 'app/data/todo.dart';
import 'main.dart' as app;

/// The version people can try in a browser. It opens on sample tasks, or on
/// the welcome screens with `?start=welcome`, and starts again on every visit.
///
///     flutter build web -t lib/main_demo.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await StorageService().init();
  final welcome = Uri.base.queryParameters['start'] == 'welcome';
  final today = dayOf(DateTime.now());
  storage
    ..writeJson(profileKey, Profile(onboarded: !welcome))
    ..writeJson(tasksKey, welcome ? const [] : sampleTasks(today))
    ..writeJson(activityKey, welcome ? const {} : sampleActivity(today));
  await app.main();
}

List<Task> sampleTasks(DateTime today) {
  DateTime day(int offset) => addDays(today, offset);
  Todo todo(String title, {int? due, int? remindAt}) => Todo.create(
    title,
    due: due == null ? null : day(due),
    remindAt: remindAt,
  );
  Todo done(String title, int daysAgo) =>
      Todo.create(title).completed(day(-daysAgo));
  Task task(String title, int icon, int stone, List<Todo> todos) => Task(
    id: newId(),
    title: title,
    icon: icon,
    color: stoneColors[stone].toARGB32(),
    todos: todos,
  );
  return [
    task('Launch my portfolio', 5, 3, [
      done('Pick four projects', 5),
      done('Write the about page', 1),
      done('Choose a domain', 0),
      todo('Record a demo video', due: 0, remindAt: 18 * 60),
      todo('Ask Tobi for feedback', due: 2),
    ]),
    task('Get fit', 6, 1, [
      done('Find my trainers', 1),
      todo('Plan three workouts', due: 0),
      todo('Run to the park and back', due: 4),
    ]),
    task('Save for a trip', 4, 2, [
      done('Pick where to go', 6),
      done('Set a weekly limit', 0),
      todo('Cancel old subscriptions', due: -1),
      todo('Move ₦20,000 across', due: 3),
      todo('Compare flights'),
    ]),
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
