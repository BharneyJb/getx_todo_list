import '../core/dates.dart';
import 'category.dart';
import 'profile.dart';
import 'task.dart';

const _titles = [
  'A new day, a new stone',
  'Small steps count',
  'You’ve got this',
  'One stone at a time',
  'Keep the stack growing',
];

const _lines = [
  'You don’t have to finish today. You only have to start.',
  'Ten focused minutes beats a perfect plan.',
  'Consistency is just showing up again. Here you are.',
  'Do the smallest todo first. The rest gets lighter.',
  'Missed a day? Nothing is lost. Pick up the next stone.',
  'Progress is quiet. Look at your stacks and you’ll see it.',
  'Future you is cheering for the next five minutes.',
];

const _byCategory = {
  TaskCategory.work:
      'One good hour today moves your work further than you think.',
  TaskCategory.learning: 'Read one page. The second one usually follows.',
  TaskCategory.fitness: 'Your body keeps count of the small efforts too.',
  TaskCategory.spirit:
      'Take a quiet moment for yourself before the day gets loud.',
  TaskCategory.growth: 'You’re becoming who you practise being.',
};

String cheerTitle(Profile profile, int day) {
  if (day == 0 && profile.name.isNotEmpty) {
    return 'Here’s to today, ${profile.name}';
  }
  return _titles[day % _titles.length];
}

/// Something encouraging to read on [day], about the person's own todos when
/// there is something to say.
String cheerFor(DateTime day, List<Task> tasks, {required int streak}) {
  if (streak >= 2) {
    return '${count(streak, 'day')} in a row. One todo today keeps it going.';
  }
  final open = [
    for (final task in tasks)
      if (!task.finished) task,
  ];
  final first = [
    for (final task in open)
      for (final todo in task.todos)
        if (!todo.done && todo.due == day) todo,
  ].firstOrNull;
  // Takes turns, so that no two days in a row sound the same.
  final turn =
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  if (first != null && turn.isEven) {
    return 'Start with this one: ${first.title}';
  }
  final categories = {for (final task in open) ?task.category}.toList();
  if (categories.isNotEmpty && turn % 3 == 0) {
    return _byCategory[categories[turn % categories.length]]!;
  }
  return _lines[turn % _lines.length];
}
