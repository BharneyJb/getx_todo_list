import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';
import 'stone_stack.dart';

/// Celebrates the last todo of a task.
Future<void> showFinishedDialog(BuildContext context, Task task) {
  final color = Color(task.color);
  final ink = onColor(color);
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: color,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(36)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 190,
              width: 180,
              child: StoneStack(
                done: task.todos.length,
                total: task.todos.length,
                color: paler(color),
                outline: ink,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              '${task.title} is done',
              textAlign: TextAlign.center,
              style: context.text.headlineMedium!.copyWith(color: ink),
            ),
            const SizedBox(height: 8),
            Text(
              task.todos.length == 1
                  ? 'One todo was all it took.'
                  : 'All ${count(task.todos.length, 'todo')}, one stone at a time.',
              textAlign: TextAlign.center,
              style: context.text.bodyLarge!.copyWith(color: ink),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ink,
                  foregroundColor: onColor(ink),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Nice'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
