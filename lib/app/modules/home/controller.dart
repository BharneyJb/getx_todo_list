import 'package:get/get.dart';

import '../../data/services/storage/models/task.dart';
import '../../data/services/storage/models/todo.dart';
import '../../data/services/storage/repository.dart';

class HomeController extends GetxController {
  final TaskRepository taskRepository;
  HomeController({required this.taskRepository});

  final tabIndex = 0.obs;
  final deleting = false.obs;
  final tasks = <Task>[].obs;

  /// The list open on the detail page, with its todos split by status.
  Task? _openTask;
  final doingTodos = <Todo>[].obs;
  final doneTodos = <Todo>[].obs;

  @override
  void onInit() {
    super.onInit();
    tasks.assignAll(taskRepository.readTasks());
    ever(tasks, (_) => taskRepository.writeTasks(tasks));
  }

  void changeTabIndex(int index) => tabIndex.value = index;

  void changeDeleting(bool value) => deleting.value = value;

  /// Returns false if the same list already exists.
  bool addTask(Task task) {
    if (tasks.contains(task)) return false;
    tasks.add(task);
    return true;
  }

  void deleteTask(Task task) => tasks.remove(task);

  /// Adds a todo to [task] from outside its detail page. Returns false if the
  /// list already has it.
  bool addTodoTo(Task task, String title) {
    final index = tasks.indexOf(task);
    if (index == -1) return false;
    final current = tasks[index];
    if (current.hasTodo(title)) return false;
    tasks[index] = current.copyWith(
      todos: [
        ...current.todos,
        Todo(title: title),
      ],
    );
    return true;
  }

  void openTask(Task task) {
    _openTask = task;
    doingTodos.assignAll(task.todos.where((todo) => !todo.done));
    doneTodos.assignAll(task.todos.where((todo) => todo.done));
  }

  /// Adds a todo to the open list. Returns false if the list already has it.
  bool addTodo(String title) {
    if ([...doingTodos, ...doneTodos].any((todo) => todo.title == title)) {
      return false;
    }
    doingTodos.add(Todo(title: title));
    _saveOpenTask();
    return true;
  }

  void completeTodo(Todo todo) {
    if (!doingTodos.remove(todo)) return;
    doneTodos.add(todo.copyWith(done: true));
    _saveOpenTask();
  }

  void deleteDoneTodo(Todo todo) {
    if (doneTodos.remove(todo)) _saveOpenTask();
  }

  /// Runs after every change, so nothing is lost if the app is closed while
  /// the detail page is open.
  void _saveOpenTask() {
    final task = _openTask;
    if (task == null) return;
    final index = tasks.indexOf(task);
    if (index == -1) return;
    tasks[index] = tasks[index].copyWith(todos: [...doingTodos, ...doneTodos]);
  }

  int get totalTodos => tasks.fold(0, (sum, task) => sum + task.todos.length);

  int get totalDoneTodos => tasks.fold(0, (sum, task) => sum + task.doneCount);
}
