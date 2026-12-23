import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/utils/keys.dart';
import 'package:getx_todo_list/app/core/values/icons.dart';
import 'package:getx_todo_list/app/data/providers/task/provider.dart';
import 'package:getx_todo_list/app/data/services/storage/models/task.dart';
import 'package:getx_todo_list/app/data/services/storage/models/todo.dart';
import 'package:getx_todo_list/app/data/services/storage/repository.dart';
import 'package:getx_todo_list/app/data/services/storage/services.dart';
import 'package:getx_todo_list/app/modules/home/controller.dart';

import 'fakes.dart';

const work = Task(title: 'Work', icon: 0xe8f1, color: '#ff4caf50');
const shopping = Task(title: 'Shopping', icon: 0xe59c, color: '#ffe91e63');

void main() {
  late FakeStorage storage;
  late HomeController controller;

  /// Starts the controller as the app would, reading what is in [storage].
  HomeController start() {
    Get.reset();
    Get.put<StorageService>(storage);
    return Get.put(
      HomeController(
        taskRepository: TaskRepository(taskProvider: TaskProvider()),
      ),
    );
  }

  setUp(() {
    storage = FakeStorage({taskKey: []});
    controller = start();
  });

  tearDown(Get.reset);

  group('lists', () {
    test('are added, saved and deleted', () {
      expect(controller.addTask(work), isTrue);
      expect(start().tasks, [work]);

      controller = start();
      controller.deleteTask(work);
      expect(start().tasks, isEmpty);
    });

    test('cannot be added twice', () {
      controller.addTask(work);
      expect(controller.addTask(work), isFalse);
      expect(controller.tasks, hasLength(1));
    });
  });

  group('adding from the New Task screen', () {
    test('rejects a todo the list already has', () {
      controller.addTask(work);
      expect(controller.addTodoTo(work, 'Email Sam'), isTrue);
      expect(controller.addTodoTo(work, 'Email Sam'), isFalse);
      expect(controller.tasks.single.todos, [const Todo(title: 'Email Sam')]);
    });

    test('rejects a todo that is already completed', () {
      controller.addTask(
        work.copyWith(todos: const [Todo(title: 'Email Sam', done: true)]),
      );
      expect(controller.addTodoTo(work, 'Email Sam'), isFalse);
    });

    test('only changes the chosen list', () {
      controller.addTask(work);
      controller.addTask(shopping);
      controller.addTodoTo(shopping, 'Milk');
      expect(controller.tasks.first.todos, isEmpty);
      expect(controller.tasks.last.todos, [const Todo(title: 'Milk')]);
    });
  });

  group('the open list', () {
    setUp(() {
      controller.addTask(work);
      controller.openTask(controller.tasks.single);
    });

    test('saves every change straight away', () {
      controller.addTodo('Email Sam');
      expect(start().tasks.single.todos, [const Todo(title: 'Email Sam')]);

      controller = start()..openTask(work);
      controller.addTodo('Book room');
      controller.openTask(controller.tasks.single);
      controller.completeTodo(controller.doingTodos.first);
      expect(start().tasks.single.doneCount, 1);

      controller = start();
      controller.openTask(controller.tasks.single);
      controller.deleteDoneTodo(controller.doneTodos.single);
      expect(start().tasks.single.doneCount, 0);
    });

    test('rejects duplicates, completed ones included', () {
      controller.addTodo('Email Sam');
      expect(controller.addTodo('Email Sam'), isFalse);
      controller.completeTodo(controller.doingTodos.single);
      expect(controller.addTodo('Email Sam'), isFalse);
    });
  });

  test('totals count todos across all lists', () {
    controller.addTask(
      work.copyWith(
        todos: const [
          Todo(title: 'A', done: true),
          Todo(title: 'B'),
        ],
      ),
    );
    controller.addTask(shopping.copyWith(todos: const [Todo(title: 'C')]));
    expect(controller.totalTodos, 3);
    expect(controller.totalDoneTodos, 1);
  });

  test('reads lists saved by the first version of the app', () {
    storage.values[taskKey] = jsonEncode([
      {'title': 'Empty', 'icon': 0xe491, 'color': '#ff6a1b9a', 'todos': null},
      {
        'title': 'Films',
        'icon': 0xe8f2,
        'color': '#ffffeb3b',
        'todos': [
          {'title': 'Up', 'done': true},
        ],
      },
    ]);
    final tasks = start().tasks;
    expect(tasks.first.todos, isEmpty);
    expect(tasks.last.todos, [const Todo(title: 'Up', done: true)]);
    expect(iconFor(tasks.last.icon), Icons.movie);
  });

  test('an unknown saved icon falls back instead of crashing', () {
    expect(iconFor(1), Icons.list);
  });
}
