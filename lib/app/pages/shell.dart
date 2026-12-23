import 'package:get/get.dart';

import '../controllers/task_controller.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../widgets/task_sheet.dart';
import '../widgets/todo_sheet.dart';
import 'task_page.dart';
import 'tasks_page.dart';
import 'today_page.dart';
import 'you_page.dart';

/// The three main screens and the bar that moves between them.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  void _open(int tab) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _tab = tab);
  }

  void _addTodo() =>
      showTodoSheet(context, due: Get.find<TaskController>().today);

  Future<void> _addTask() async {
    final id = await showTaskSheet(context);
    if (id != null) Get.to(() => TaskPage(taskId: id));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      // Back goes to Today first, then out of the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _open(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            TodayPage(onNewTask: _addTask),
            TasksPage(onNewTask: _addTask),
            const YouPage(),
          ],
        ),
        floatingActionButton: _tab == 2
            ? null
            : FloatingActionButton.extended(
                onPressed: _tab == 0 ? _addTodo : _addTask,
                backgroundColor: colors.ink,
                foregroundColor: colors.ground,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  _tab == 0 ? 'Todo' : 'Task',
                  style: context.text.labelLarge!.copyWith(
                    color: colors.ground,
                  ),
                ),
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _open,
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: colors.accent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => context.text.labelMedium!.copyWith(
              color: states.contains(WidgetState.selected)
                  ? colors.ink
                  : colors.muted,
            ),
          ),
          destinations: [
            for (final (icon, label) in const [
              (Icons.wb_sunny_rounded, 'Today'),
              (Icons.layers_rounded, 'Tasks'),
              (Icons.face_rounded, 'You'),
            ])
              NavigationDestination(
                icon: Icon(icon, color: colors.muted),
                selectedIcon: Icon(icon, color: colors.onAccent),
                label: label,
              ),
          ],
        ),
      ),
    );
  }
}
